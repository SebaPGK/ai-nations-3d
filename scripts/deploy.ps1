<#
.SYNOPSIS
    One-command deployment script for AI Nations 3D (Godot WebGL + FastAPI/Docker on GCP).

.DESCRIPTION
    Eliminates manual SSH sessions and copy-pasting:
      - Exports Godot 4.8 Single-Threaded WebGL headlessly (picking up local Synty assets).
      - Uploads updated WebGL files to the GCP VM via gcloud compute scp.
      - Pulls latest main & rebuilds/restarts Docker containers remotely via non-interactive SSH.
      - Verifies the live HTTPS /health endpoint returns HTTP 200.

.EXAMPLE
    .\scripts\deploy.ps1 -FastPck       # Re-export & upload only index.pck (~15s, for UI/GDScript edits)
    .\scripts\deploy.ps1 -Backend       # Remote git pull + Docker rebuild/restart (for Python/Caddy edits)
    .\scripts\deploy.ps1 -Client        # Full WebGL export & upload (index.html + .wasm + .pck)
    .\scripts\deploy.ps1                # Full deploy (Client + Backend + healthcheck)
#>
[CmdletBinding()]
param(
    [switch]$FastPck,
    [switch]$Client,
    [switch]$Backend,
    [string]$ProjectId = "ai-nations-3d",
    [string]$Zone = "us-central1-a",
    [string]$Instance = "ai-nations-3d",
    [string]$SiteUrl = "https://35.209.81.64.nip.io",
    [string]$GodotExe = "C:\Users\sebas\Documents\Godot\Godot_v4.8-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

# Default (no switches): deploy both Client and Backend
if (-not $FastPck -and -not $Client -and -not $Backend) {
    $Client = $true
    $Backend = $true
}

# Refresh PATH so winget-installed gcloud is always found
$env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" +
            [System.Environment]::GetEnvironmentVariable("Path", "User")

function Invoke-Step {
    param([string]$Title, [scriptblock]$Action)
    Write-Host "`n==> $Title" -ForegroundColor Cyan
    & $Action
    if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
        throw "Step failed (exit code $LASTEXITCODE): $Title"
    }
}

Push-Location $RepoRoot
try {
    if ($FastPck -or $Client) {
        if (-not (Test-Path $GodotExe)) {
            throw "Godot console executable not found at: $GodotExe"
        }

        Invoke-Step "Headless Godot 4.8 WebGL release export" {
            & $GodotExe --headless --path client --export-release "Web" builds/web/index.html | Out-Null
        }

        if ($FastPck -and -not $Client) {
            Invoke-Step "Uploading client/builds/web/index.pck to $Instance" {
                gcloud compute scp `
                    client\builds\web\index.pck `
                    "${Instance}:/opt/ai-nations/client/builds/web/index.pck" `
                    --zone=$Zone --project=$ProjectId
            }
        } else {
            Invoke-Step "Uploading full WebGL build to $Instance" {
                $files = Get-ChildItem "client\builds\web" -File | Where-Object { $_.Extension -ne ".import" }
                $paths = $files | ForEach-Object { $_.FullName }
                gcloud compute scp @paths `
                    "${Instance}:/opt/ai-nations/client/builds/web/" `
                    --zone=$Zone --project=$ProjectId
            }
        }
    }

    if ($Backend) {
        Invoke-Step "Pulling latest main and updating Docker containers on $Instance" {
            $remoteCmd = @(
                "cd /opt/ai-nations",
                "git pull --ff-only",
                "sudo docker compose --env-file .env -f deploy/docker-compose.prod.yml up -d --build",
                "sudo docker compose --env-file .env -f deploy/docker-compose.prod.yml restart caddy",
                "sudo docker compose --env-file .env -f deploy/docker-compose.prod.yml ps"
            ) -join " && "
            gcloud compute ssh $Instance --zone=$Zone --project=$ProjectId --command=$remoteCmd
        }
    }

    Invoke-Step "Verifying live endpoint ($SiteUrl/health)" {
        $resp = Invoke-RestMethod -Uri "$SiteUrl/health" -TimeoutSec 15
        Write-Host "Health OK: $($resp | ConvertTo-Json -Compress)" -ForegroundColor Green
    }

    Write-Host "`nDeploy complete! Open $SiteUrl" -ForegroundColor Green
}
finally {
    Pop-Location
}
