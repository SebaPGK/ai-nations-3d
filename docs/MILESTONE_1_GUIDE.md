# Milestone 1 — Guided Implementation Guide

Welcome to Milestone 1! The scaffolding (FastAPI app, Pydantic schemas, 3-planet + 2-moon world seed, Postgres `pgvector` DDL, WebSocket endpoint, and Godot 4.8 client shell) is already wired up so you can focus directly on the **3 core Applied AI & backend skills** from your CV roadmap.

Each task below has:
- Starter stubs with clear `# TODO(sebastian)` markers
- Automated `pytest` specs in `backend/tests/test_milestone1_tasks.py`
- Run your progress anytime with:
  ```powershell
  cd backend
  pytest -m guided_task -v
  ```

---

## Task 1 — Deterministic Colony Needs & Economy (`backend/app/engine/world.py`)
**CV Skill:** Clean async Python backend architecture + separating deterministic simulation state from LLM calls (`$0` core tick).

Implement `WorldEngine.tick_needs_and_economy(self, dt_hours: float)`:
1. For every **citizen** in `self.state.agents`:
   - Decay `hunger` by `4.0 * dt_hours` and `energy` by `3.5 * dt_hours` and `social` by `2.5 * dt_hours` (clamped to `[0.0, 100.0]`).
   - If `hunger < 30` and citizen has `credits >= planet.food_price` and `planet.food_stock > 0`:
     - Citizen buys 1 food unit (`credits -= planet.food_price`, `planet.food_stock -= 1`, `hunger = min(100.0, hunger + 45.0)`).
   - Pay citizen gross wage `planet.base_wage * dt_hours`:
     - Tax collected = `gross_wage * planet.tax_rate` → add to `planet.treasury`.
     - Net wage = `gross_wage - tax` → add to `citizen.credits`.
   - Update `citizen.approval` (clamped `[0.0, 100.0]`):
     - If `hunger < 20`, decrease approval by `5.0 * dt_hours`.
     - Else if `hunger >= 60` and `energy >= 50`, increase approval by `1.5 * dt_hours`.
2. Advance `self.state.hour` by `dt_hours`; when `hour >= 24.0`, wrap around (`hour %= 24.0`) and increment `self.state.day`.

**Verify:** `pytest -m guided_task -k "test_task1" -v`

---

## Task 2 — Hybrid RAG Memory Scoring (`backend/app/db/memory.py`)
**CV Skill:** RAG retrieval & reranking (combining vector cosine similarity, keyword/BM25 relevance, recency decay, and importance — the exact logic backed by PostgreSQL + `pgvector` in `backend/sql/init.sql`).

Implement two functions in `backend/app/db/memory.py`:
1. `cosine_similarity(a: list[float], b: list[float]) -> float`:
   - Return cosine similarity in `[-1.0, 1.0]`; raise `ValueError` on mismatched dimensions and return `0.0` if either vector has zero norm.
2. `rank_memories(...) -> list[ScoredMemory]`:
   - Compute a weighted hybrid score for each candidate memory:
     - `semantic = max(0.0, cosine_similarity(query_embedding, mem.embedding))`
     - `lexical = keyword_overlap_score(query_text, mem.content)` (already provided!)
     - `recency = math.exp(-max(0, current_day - mem.day) / 3.0)`
     - `importance = mem.importance / 10.0`
     - `score = 0.40 * semantic + 0.25 * lexical + 0.20 * recency + 0.15 * importance`
   - Filter to `mem.agent_id == agent_id`, sort descending by `score`, and return the top `limit` results.

**Verify:** `pytest -m guided_task -k "test_task2" -v`

---

## Task 3 — Cost-Capped `BudgetGovernor` (`backend/app/ai/governor.py`)
**CV Skill:** LLM unit economics, production guardrails, and graceful degradation under budget caps.

Implement `BudgetGovernor.current_mode()` and `BudgetGovernor.can_spend(provider, estimated_usd)`:
1. `current_mode() -> CognitiveMode`:
   - If `self.hibernating` is `True` → `CognitiveMode.HIBERNATING`.
   - Compute `ratio = self.total_daily_spend() / self.global_daily_cap_usd` (handle `cap <= 0` safely as `FROZEN_COGNITION`).
   - If `ratio >= 1.0` → `CognitiveMode.FROZEN_COGNITION`.
   - If `ratio >= 0.75` → `CognitiveMode.THROTTLED`.
   - Otherwise → `CognitiveMode.ACTIVE`.
2. `can_spend(provider: ProviderName, estimated_usd: float) -> bool`:
   - Return `False` if `hibernating` is `True` or `estimated_usd < 0`.
   - Return `False` if `total_daily_spend() + estimated_usd > global_daily_cap_usd`.
   - Return `False` if `hourly_spend() + estimated_usd > hourly_burst_cap_usd`.
   - Return `False` if `provider_daily_spend(provider) + estimated_usd > provider_caps[provider]`.
   - Otherwise return `True`.

**Verify:** `pytest -m guided_task -k "test_task3" -v`

---

## When All 3 Tasks Pass
Ask me to **review your code like a Staff Engineer PR**! We'll check edge cases, discuss 3 quick interview questions on RAG / evals / unit economics, wire up live Postgres `pgvector` via Docker, and move into **Milestone 2 (LangGraph Leader Pipeline)**.
