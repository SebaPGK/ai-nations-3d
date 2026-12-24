<#
.SYNOPSIS
    Copies ONLY the curated Synty POLYGON Sci-Fi Worlds Godot prefabs (buildings,
    furniture/props, vehicles, characters, biome terrain & orbital rings) and their
    transitive res://Assets/Synty/... dependencies into client/Assets/Synty/
    (which is gitignored to respect Synty's commercial asset license).
#>
param(
    [string]$SourceProject = "C:\Users\sebas\Downloads\POLYGON_SciFi_Worlds_Godot_4_6_2_v1_0_2\polygon-sci-fi-worlds-godot-4-6-2-v-1-0-0",
    [string]$TargetClient = "C:\Users\sebas\Documents\GitHub\ai-nations-3d\client"
)

$ErrorActionPreference = "Stop"

$curatedResPaths = @(
    # --- 16 AI-Buildable Colony Structures ---
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Corp_Control_Tower_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Corp_Comms_Tower_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Pod_Hab_Small_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Pod_Hab_Large_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Corp_Barracks_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Pod_Silo_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Watertank_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Corp_Generator_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_WindMill_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Scav_Refinery_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Pod_Research_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Vendor_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Pod_Hub_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Corp_LandingPad_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_LaunchPad_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Vehicles/SM_Veh_Turret_Large_01.tscn",

    # --- 32 Furniture, Tech, Utility & Dressing Props for Furnished Blueprints ---
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Bed_Single_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Bed_Double_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Sofa_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Locker_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Bench_Seat_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Chair_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Table_Small_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Table_Medium_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Table_Large_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_TrashBin_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Projection_Table_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Monitor_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Monitor_04.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Scanner_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Antenna_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Satellite_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Drone_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_BatteryPack_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_PowerCellCharger_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Hydroponic_Planter_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Hydroponic_Plant_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Vending_Machine_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Canopy_Preset_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_SolarPanel_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_PowerGenerator_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Container_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Crate_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Crate_04.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Drill_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/SM_Prop_Scav_Barrel_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Signs/SM_Prop_Banner_01_A.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Signs/SM_Prop_Billboard_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Signs/SM_Prop_Sign_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Light_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Buildings/SM_Bld_Platform_Barrier_Long_01.tscn",

    # --- 4 Spaceships & Rovers ---
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Vehicles/SM_Veh_DropShip_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Vehicles/SM_Veh_Rocket_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Vehicles/SM_Veh_Buggy_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Props/Vehicles/SM_Veh_Vendor_Tug_Preset_01.tscn",

    # --- 3 Embodied Leaders + 6 Citizen Archetypes ---
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_SpaceSuit_Female_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_Soldier_Male_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_AlienArmor_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_Female_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_Male_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_Scavenger_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_AlienChef_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_SpaceSuit_Male_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Characters/SM_Chr_ScifiWorlds_Strider_Male_01.tscn",

    # --- 18 Planetary, Moon, Orbital Ring & Biome Terrain Assets ---
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Ground_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Cliff_Curved_Large_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Rock_Large_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Rock_Large_02.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Rock_Spike_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Rock_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_CloudRing_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_CloudRing_02.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Floating_Rocks_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Floating_Rocks_02.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Asteroid_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Asteroid_02.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Floating_Crystal_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Detail_Crater_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Plant_Bulb_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Plant_Fern_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Plant_Cactus_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Plant_Coral_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Prefabs/Environments/SM_Env_Artifact_AlienRuin_01.tscn",
    "res://Assets/Synty/PolygonSciFiWorlds/Materials/Plants/Plants_Basic_Blue_01_mat.tres"
)

$visited = New-Object System.Collections.Generic.HashSet[string]
$queue = New-Object System.Collections.Generic.Queue[string]
foreach ($p in $curatedResPaths) { $queue.Enqueue($p) }

$resRegex = [regex]'(?i)res://assets/synty/[a-z0-9_/\.\-]+'
$textExts = @(".tscn", ".tres", ".gdshader", ".gd")
$binaryScanExts = @(".res", ".mesh", ".material")
$copied = 0
$missing = @()

while ($queue.Count -gt 0) {
    $rawPath = $queue.Dequeue()
    # Normalize lowercase res://assets/Synty/ -> canonical res://Assets/Synty/ (crucial for WebGL/Linux!)
    $resPath = $rawPath -replace '(?i)^res://assets/synty/', 'res://Assets/Synty/'
    if (-not $visited.Add($resPath)) { continue }

    $rel = $resPath.Substring("res://".Length).Replace("/", "\")
    $srcFile = Join-Path $SourceProject $rel
    $dstFile = Join-Path $TargetClient $rel

    if (-not (Test-Path $srcFile)) {
        $missing += $resPath
        continue
    }

    $dstDir = Split-Path -Parent $dstFile
    if (-not (Test-Path $dstDir)) {
        New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
    }

    $ext = [System.IO.Path]::GetExtension($srcFile).ToLowerInvariant()
    if ($textExts -contains $ext) {
        $content = Get-Content -Path $srcFile -Raw -ErrorAction SilentlyContinue
        if ($content) {
            foreach ($m in $resRegex.Matches($content)) {
                $dep = $m.Value -replace '(?i)^res://assets/synty/', 'res://Assets/Synty/'
                if (-not $visited.Contains($dep)) {
                    $queue.Enqueue($dep)
                }
            }
            $normalized = $content -replace '(?i)res://assets/synty/', 'res://Assets/Synty/'
            [System.IO.File]::WriteAllText($dstFile, $normalized, (New-Object System.Text.UTF8Encoding($false)))
        } else {
            Copy-Item -Path $srcFile -Destination $dstFile -Force
        }
    } else {
        Copy-Item -Path $srcFile -Destination $dstFile -Force
        if ($binaryScanExts -contains $ext) {
            $bytes = [System.IO.File]::ReadAllBytes($srcFile)
            $ascii = [System.Text.Encoding]::ASCII.GetString($bytes)
            foreach ($m in $resRegex.Matches($ascii)) {
                $dep = $m.Value -replace '(?i)^res://assets/synty/', 'res://Assets/Synty/'
                if (-not $visited.Contains($dep)) {
                    $queue.Enqueue($dep)
                }
            }
        }
    }

    # Preserve Godot 4 .uid and .import sidecars so all uid:// references & 3D texture settings stay valid
    foreach ($sidecar in @(".uid", ".import")) {
        $srcSide = $srcFile + $sidecar
        if (Test-Path $srcSide) {
            $dstSide = $dstFile + $sidecar
            $sideText = Get-Content -Path $srcSide -Raw -ErrorAction SilentlyContinue
            if ($sideText) {
                $sideNorm = $sideText -replace '(?i)res://assets/synty/', 'res://Assets/Synty/'
                [System.IO.File]::WriteAllText($dstSide, $sideNorm, (New-Object System.Text.UTF8Encoding($false)))
            } else {
                Copy-Item -Path $srcSide -Destination $dstSide -Force
            }
        }
    }
    $copied++
}

$totalBytes = (Get-ChildItem -Path (Join-Path $TargetClient "Assets\Synty") -File -Recurse | Measure-Object -Property Length -Sum).Sum
$totalMB = [math]::Round($totalBytes / 1MB, 2)

Write-Output "SYNTY_IMPORT_DONE: copied=$copied files, total_size=${totalMB} MB, missing=$($missing.Count)"
if ($missing.Count -gt 0) {
    Write-Output "MISSING:"
    $missing | ForEach-Object { Write-Output "  $_" }
}
