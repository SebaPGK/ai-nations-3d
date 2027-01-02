# Deploying AI Nations 3D to GCP Always-Free (`e2-micro` + Godot 4 WebGL)

This guide takes you from a local Godot 4.8 + FastAPI workspace to a **public HTTPS/WSS 3D browser URL** running on Google Cloud's Always-Free `e2-micro` tier (`$0/mo` compute + `$10/mo` Google AI Pro credits for Gemini).

---

## Architecture on the VM

```
Browser (Godot 4.8 Single-Threaded WebGL)
   │  HTTPS + WSS (auto-detected via JavaScriptBridge)
   ▼
Caddy (:80 / :443, automatic Let's Encrypt TLS + zstd/gzip)
   ├── /             ──▶ /srv/web (exported Godot .html / .wasm / .pck)
   └── /api/* /ws/*  ──▶ FastAPI + LangGraph + BudgetGovernor (:8000)
                             └── PostgreSQL 16 + pgvector (:5432, private)
```

> **Licensing note:** Paid Synty POLYGON assets stay out of Git (`.gitignore`), while your compiled WebGL `.pck` bundle can be hosted at your live demo URL. Public clones of the repo automatically use clean procedural fallback meshes.

---

## Step 1 — Export Godot 4.8 Single-Threaded WebGL

1. Open `client/project.godot` in **Godot 4.8 Standard**.
2. Go to **Editor → Manage Export Templates…** and click **Download and Install** (one-time ~900 MB download).
3. Go to **Project → Export… → Add… → Web (Runnable)**.
4. Configure these three critical settings:
   - **Variant → Thread Support:** `OFF` (Single-Threaded WebGL requires no COOP/COEP `SharedArrayBuffer` headers and works in every browser).
   - **Resources → Export Mode:** `Export all resources in the project` (ensures dynamically loaded prefabs referenced by `building_catalog.json` are bundled).
   - **Resources → Filters to export non-resource files/folders:** add `*.json` (ensures `res://data/building_catalog.json` is included inside the `.pck`).
5. Click **Export Project…**, save to `client/builds/web/index.html` (gitignored), and click **Save**.

> `client/scripts/WorldClient.gd` automatically detects `OS.has_feature("web")` and points `api_base_url` + `ws_url` at `window.location.origin` (`wss://` on HTTPS, `ws://` on HTTP) — zero code edits needed between Desktop and Web!

---

## Step 2 — Provision the GCP Always-Free VM with Terraform

Prerequisites: [Google Cloud SDK (`gcloud`)](https://cloud.google.com/sdk/docs/install) and [Terraform ≥ 1.6](https://developer.hashicorp.com/terraform/install).

```powershell
# Authenticate gcloud + Terraform application default credentials
gcloud auth login
gcloud auth application-default login

cd deploy/terraform
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars and set project_id = "<your-gcp-project-id>"

terraform init
terraform plan
terraform apply
```

Terraform provisions:
- **1 × `e2-micro` VM** in `us-central1-a` (Always-Free eligible) with **30 GB `pd-standard`** Debian 12 boot disk
- **2 GB swapfile** + **Docker Engine + Compose v2** installed automatically via `startup.sh`
- **Static external IP** (`STANDARD` tier) + **Firewall** allowing only TCP `80` and `443`

Note the outputs printed by `terraform apply`:
- `instance_ip` — e.g. `34.123.45.67`
- `free_https_site_address` — e.g. `34.123.45.67.nip.io` (gives you free automatic Let's Encrypt HTTPS + WSS with zero DNS configuration!)
- `ssh_command` — ready-to-run `gcloud compute ssh ...`

---

## Step 3 — Deploy Backend + Upload Godot WebGL Build

### 3a. Clone the repo & configure `.env` on the VM

SSH into the VM using the `ssh_command` output from Terraform:

```bash
sudo mkdir -p /opt/ai-nations
sudo chown "$USER:$USER" /opt/ai-nations
git clone https://github.com/SebaPGK/ai-nations-3d.git /opt/ai-nations
cd /opt/ai-nations
cp .env.example .env
nano .env
```

Recommended production `.env` values:
```dotenv
LLM_MODE=hybrid
POSTGRES_PASSWORD=<generate-a-strong-password>
GLOBAL_DAILY_CAP_USD=0.60
HOURLY_BURST_CAP_USD=0.20
GEMINI_API_KEY=<your-gemini-api-key>
# Use your own domain or the nip.io output from Terraform for automatic HTTPS/WSS:
SITE_ADDRESS=34.123.45.67.nip.io
```

### 3b. Upload your exported Godot WebGL build from Windows

From your local PowerShell (repo root):
```powershell
gcloud compute scp --recurse client/builds/web/* ai-nations-3d:/opt/ai-nations/client/builds/web/ --zone=us-central1-a
```

### 3c. Launch the production Docker stack on the VM

```bash
cd /opt/ai-nations
sudo docker compose --env-file .env -f deploy/docker-compose.prod.yml up -d --build
sudo docker compose --env-file .env -f deploy/docker-compose.prod.yml ps
```

Open `https://<SITE_ADDRESS>` in your browser — you should see the full 3D Solar System & Colony HUD streaming live over `wss://`!

### 3d. Fast Subsequent Deploys (One Command, No Manual SSH)

After initial provisioning, use `scripts/deploy.ps1` from your local repo root:

```powershell
# Re-export & upload only index.pck (~15s — ideal for Godot UI/GDScript tweaks)
.\scripts\deploy.ps1 -FastPck

# Pull latest main & rebuild/restart Docker containers on the VM (Python/Caddy tweaks)
.\scripts\deploy.ps1 -Backend

# Full deploy (WebGL export + upload + backend rebuild + live /health verification)
.\scripts\deploy.ps1
```

---

## Step 4 — Cost Safety Checklist (Defense in Depth)

1. **Application Layer (`BudgetGovernor`):** Hard-caps daily (`$0.60`), hourly burst (`$0.20`), and per-provider spend in Python before any LLM call fires.
2. **GCP Billing Budget Alert:** In **GCP Console → Billing → Budgets & alerts**, create a monthly budget (e.g., `$5` or `$10`) with email alerts at 50% / 90% / 100%.
3. **Teardown anytime:** Run `terraform destroy` inside `deploy/terraform` to remove every GCP resource cleanly in ~60 seconds.
