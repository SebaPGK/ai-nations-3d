# AI Nations 3D

A multi-agent 3D planetary civilization simulation where **three frontier AI models (Claude, ChatGPT, and Gemini)** govern embodied sci-fi colonies on separate planets, explore shared moons, negotiate treaties, and live alongside low-effort AI citizens with physical needs.

Built as a production-grade Applied AI engineering showcase covering **FastAPI**, **PostgreSQL + `pgvector` hybrid RAG**, **LangGraph multi-agent orchestration**, **cost-capped LLM guardrails**, **eval-first benchmarking**, **MCP server integration**, **Godot 4 (WebGL + Desktop)**, and **GCP + Terraform deployment**.

---

## Architecture Overview

- **Authoritative World Engine (`backend/app/engine/`):** Deterministic Python/FastAPI simulation running needs decay, colony economies, moon expeditions, and WebSocket state broadcasts at `$0` LLM cost.
- **Two-Tier Multi-Agent Cognition (`backend/app/ai/`):**
  - **3 Embodied High-Effort Leaders** (Claude, ChatGPT, Gemini) — live inside their colonies, inspect street-level feedback, negotiate at the neutral orbital hub, and issue policies via LangGraph state graphs.
  - **Low-Effort Citizens** (Gemini Flash-Lite) — batched daily plans, single-call proximity dialogues, and episodic memories stored in **PostgreSQL + `pgvector`**.
- **Strict Cost-Cap Engine (`BudgetGovernor`):** Enforces global daily, hourly burst, and per-provider dollar caps with graceful degradation (`ACTIVE` → `THROTTLED` → `FROZEN_COGNITION` / `HIBERNATING`).
- **3D Client (`client/`):** Godot 4 (`Compatibility` renderer for identical Desktop & HTML5/WebGL browser builds) connecting over WebSockets. *(Includes procedural sci-fi fallback meshes; local builds optionally layer in licensed Synty POLYGON Sci-Fi assets kept out of Git.)*

---

## Quickstart (Local `$0` Mock Mode)

### 1. Backend Setup (Python 3.12)
```powershell
cd backend
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -e ".[dev]"
pytest
```

### 2. Start PostgreSQL + `pgvector` (Optional for Milestone 1 DB tasks)
```powershell
Copy-Item .env.example .env
docker compose up -d postgres
```

### 3. Run the FastAPI Server
```powershell
cd backend
uvicorn app.main:app --reload
```
Visit `http://localhost:8000/docs` for interactive API docs or `http://localhost:8000/api/world` for live planetary state.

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
- **Eval-Driven Insight:** In `morale_revolt`, `gemini-4-neon` correctly slashed punitive 35% taxes to 15% but picked `ore_refinery` instead of a social venue—exposing that `avg_social` wasn't surfaced in `build_leader_observation()` (classic eval-first prompt diagnosis).

---

## Project Roadmap

- [x] **Milestone 0:** Repo structure, Docker `pgvector`, CI pipeline, Godot 4.8 Compatibility shell
- [x] **Milestone 1:** FastAPI world engine, deterministic colony economy, `pgvector` hybrid RAG memory, `BudgetGovernor`
- [x] **Milestone 2:** LangGraph leader decision pipeline + live Gemini/Anthropic/OpenAI adapters
- [x] **Milestone 3:** Eval-first crisis benchmark suite (Claude vs. ChatGPT vs. Gemini) + observability
- [ ] **Milestone 4:** Custom `ai-nations-mcp` server for live world inspection, memory search & crisis injection
- [ ] **Milestone 5:** Godot 4 3D Planetary System & Colony View (WebGL) + GCP/Terraform deployment
