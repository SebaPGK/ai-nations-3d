# AI Nations 3D

A multi-agent 3D planetary civilization simulation where **three frontier AI models (Claude, ChatGPT, and Gemini)** govern embodied sci-fi colonies on separate planets, explore shared moons, negotiate treaties, and live alongside low-effort AI citizens with physical needs.

Built as a production-grade Applied AI engineering showcase covering **FastAPI**, **PostgreSQL + `pgvector` hybrid RAG**, **LangGraph multi-agent orchestration**, **cost-capped LLM guardrails**, **eval-first benchmarking**, **MCP SDK v2 server integration**, **Godot 4.8 (WebGL + Desktop)**, and **GCP Always-Free + Terraform IaC**.

---

## Architecture Overview

- **Authoritative World Engine (`backend/app/engine/`):** Deterministic Python/FastAPI simulation running needs decay, colony economies, construction lifecycle (`planned` → `constructing` → `operational`), passive building yields, and WebSocket state broadcasts at `$0` LLM cost.
- **LangGraph Leader Decision Pipeline (`backend/app/ai/leader_graph.py`):** Cyclic `StateGraph` (`observe` → `retrieve_memory` → `deliberate` → `validate_policy` → conditional `apply` / `retry` / `fallback`) with structured Pydantic outputs, self-correcting policy validation, and live adapters for **Gemini Interactions API (`google-genai >= 3.8`)**, **Anthropic**, and **OpenAI** (`mock | hybrid | live` modes).
- **Hybrid RAG Memory (`backend/app/db/memory.py` + `backend/sql/init.sql`):** PostgreSQL 16 + `pgvector` (`HNSW` cosine + `GIN` full-text indexes) with weighted semantic, lexical, recency, and importance ranking.
- **Strict Cost-Cap Engine (`backend/app/ai/governor.py`):** Enforces global daily, hourly burst, and per-provider dollar caps with graceful degradation (`ACTIVE` → `THROTTLED` → `FROZEN_COGNITION` / `HIBERNATING`).
- **Custom MCP Server (`backend/app/mcp_server.py`):** Built on `mcp >= 2.0` (`MCPServer`), exposing live resource `world://summary` and tools `get_planet_report`, `search_agent_memories`, `inject_crisis`, and `trigger_leader_turn` so external AI coding assistants can inspect and steer the live simulation.
- **Interactive 3D Client (`client/`):** Godot 4.8 (`Compatibility` renderer for identical Desktop & HTML5/WebGL browser builds) with orbit/zoom camera, live Telemetry & Leader Mind HUD, autonomous walking avatars, holographic construction blueprints, and automatic WebGL `JavaScriptBridge` host detection (`wss://` / `https://`). *(Includes procedural sci-fi fallback meshes; local builds optionally layer in licensed Synty POLYGON Sci-Fi assets kept out of Git.)*
- **Production Cloud Stack (`deploy/`):** Multi-service Docker Compose (`FastAPI` + tuned `pgvector` + `Caddy` automatic HTTPS/WSS reverse proxy) and **GCP Always-Free `e2-micro` Terraform IaC** (`deploy/terraform/`).

---

## Quickstart (Local `$0` Mock Mode)

### 1. Backend Setup (Python 3.12)
```powershell
cd backend
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -e ".[dev]"
ruff check app tests scripts
pytest -v
```

### 2. Start PostgreSQL + `pgvector` (Optional)
```powershell
Copy-Item .env.example .env
docker compose up -d postgres
```

### 3. Run the FastAPI Server & Godot 4.8 Client
```powershell
cd backend
uvicorn app.main:app --reload
```
- API & Swagger UI: `http://localhost:8000/docs` · World JSON: `http://localhost:8000/api/world`
- Open `client/project.godot` in **Godot 4.8 Standard** and press **F5** to launch the interactive 3D world (press `[0]`–`[5]` to switch planets/moons, right-drag + scroll to orbit/zoom, and click **Step +4h**, **Run AI Leader Turn**, or **Crisis** buttons).

### 4. Production Deployment (GCP Always-Free + WebGL)
See **[docs/DEPLOY_GCP.md](docs/DEPLOY_GCP.md)** for the full step-by-step Godot 4.8 Single-Threaded WebGL export, Terraform provisioning (`deploy/terraform/main.tf`), and Docker + Caddy HTTPS deployment guide.

---

## Latest Live Crisis Eval Benchmark (`gemini-4-neon`, `thinking_level=high`)

Reproducible via `python scripts/run_evals.py --live --planet planet_gemini` (**$0.04 total** for all 5 golden crises):

| Scenario | Build Order | Tax | Retries | Guardrail | Policy | Grounding | Overall | Latency | Cost |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `famine_emergency` | `hydro_silo` | 10% | 0 | 1.00 | 1.00 | 1.00 | **1.00** | 11,530ms | $0.00821 |
| `energy_blackout` | `wind_turbine` | 16% | 0 | 1.00 | 1.00 | 1.00 | **1.00** | 10,504ms | $0.00837 |
| `austerity_bankruptcy` | `none` | 22% | 0 | 1.00 | 1.00 | 1.00 | **1.00** | 7,495ms | $0.00777 |
| `morale_revolt` | `ore_refinery` | 15% | 0 | 1.00 | 0.00 | 1.00 | **0.65** | 7,982ms | $0.00861 |
| `moon_expansion_race` | `ore_refinery` | 14% | 0 | 1.00 | 1.00 | 1.00 | **1.00** | 7,218ms | $0.00789 |

- **Pass Rate (≥ 0.70):** 80% · **Avg Score:** 0.93 · **First-Try Compliance:** 100% · **p95 Latency:** 11,530ms · **Total Cost:** $0.04085 · **CI Gate:** PASSED
- **Eval-Driven Insight:** In `morale_revolt`, `gemini-4-neon` correctly slashed punitive 35% taxes to 15% but picked `ore_refinery` instead of a social venue—exposing that `avg_social` wasn't surfaced in `build_leader_observation()` (subsequently fixed in `prompts.py`, classic eval-first prompt diagnosis).

---

## Project Roadmap

- [x] **Milestone 0:** Repo structure, Docker `pgvector`, CI pipeline, Godot 4.8 Compatibility shell
- [x] **Milestone 1:** FastAPI world engine, deterministic colony economy, `pgvector` hybrid RAG memory, `BudgetGovernor`
- [x] **Milestone 2:** LangGraph leader decision pipeline + live Gemini/Anthropic/OpenAI adapters
- [x] **Milestone 3:** Eval-first crisis benchmark suite (Claude vs. ChatGPT vs. Gemini) + CI regression gate
- [x] **Milestone 4:** Custom `ai-nations-mcp` v2 server for live world inspection, memory search & crisis injection
- [x] **Milestone 5:** Interactive Godot 4.8 3D Colony HUD, walking avatars, WebGL auto-host, Docker/Caddy prod stack & GCP Always-Free Terraform IaC
