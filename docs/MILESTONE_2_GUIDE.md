# Milestone 2 — LangGraph Embodied Leader Pipeline

In Milestone 2 you build a **cyclic LangGraph agent workflow** where Claude, ChatGPT, and Gemini observe their colony, retrieve hybrid RAG memories, propose structured `LeaderDecision` orders, self-correct via validation retries, and place live `"planned"` blueprints that stream over WebSockets into Godot 4!

```text
START ──► observe ──► retrieve_memory ──► deliberate ──► validate_policy
                                              ▲                 │
                                              │  (retry < 2)    ├──► "apply"    ──► apply_order ──► END
                                              └─────────────────┤
                                                                └──► "fallback" ──► fallback    ──► END
```

All 3 tasks live in `backend/app/ai/leader_graph.py`. Run your tests anytime with:
```powershell
cd backend
.\.venv\Scripts\pytest.exe -m milestone2_task -v
```

---

## Task 4 — Policy & Catalog Guardrails (`LeaderTurnRunner.validate_policy_node`)
**CV Skill:** Structured output verification & hard business-rule guardrails against LLM hallucinations.

Implement `validate_policy_node(self, state: LeaderTurnState)`:
1. If `state.get("budget_blocked")` is `True` or `state.get("decision")` is `None`:
   return `{"validation_errors": state.get("validation_errors", ["No decision"])}`.
2. Collect `errors: list[str] = []`:
   - **Tax rate:** if `decision.new_tax_rate is not None` and not `(0.0 <= decision.new_tax_rate <= 0.60)`, append an error.
   - **Build order:** if `decision.build_order is not None`:
     - Look up `spec = self.catalog.building_map().get(decision.build_order.catalog_id)`.
     - If `spec is None`, append an unknown-structure error.
     - Else verify `planet.treasury >= spec.cost_credits`, `planet.ore_stock >= spec.cost_ore`, and `planet.energy_stock >= spec.cost_energy` (append an error for any shortfall).
   - **Target moon:** if `decision.target_moon_id is not None` and `decision.target_moon_id not in self.world.moons`, append an error.
3. If `errors` is non-empty → return `{"validation_errors": errors, "retry_count": state.get("retry_count", 0) + 1}`.
4. If `errors` is empty → return `{"validation_errors": []}`.

**Verify:** `pytest -m milestone2_task -k "test_task4" -v`

---

## Task 5 — Cyclic Retry Router & LangGraph Compilation (`route_after_validation` + `build_graph`)
**CV Skill:** Stateful multi-step agent orchestration with **LangGraph** (`StateGraph`, conditional edges, bounded retry loops).

1. Implement **`route_after_validation(state: LeaderTurnState) -> str`**:
   - Return `"fallback"` if `state.get("budget_blocked")` is `True`.
   - Return `"apply"` if `not state.get("validation_errors")`.
   - Return `"retry"` if `state.get("retry_count", 0) < MAX_LEADER_RETRIES`.
   - Otherwise return `"fallback"`.
2. Implement **`LeaderTurnRunner.build_graph(self)`**:
   - Build `graph = StateGraph(LeaderTurnState)`.
   - Register all 6 nodes: `"observe"`, `"retrieve_memory"`, `"deliberate"`, `"validate_policy"`, `"apply_order"`, `"fallback"`.
   - Wire fixed edges: `START -> observe -> retrieve_memory -> deliberate -> validate_policy`, `apply_order -> END`, `fallback -> END`.
   - Wire conditional edges from `"validate_policy"` with `route_after_validation` mapping `{"apply": "apply_order", "retry": "deliberate", "fallback": "fallback"}`.
   - Return `graph.compile()`.

---

## Task 6 — Apply Validated Order & Spawn Blueprint (`LeaderTurnRunner.apply_order_node`)
**CV Skill:** Atomic tool-call execution bridging LLM outputs to deterministic simulation state & real-time 3D clients.

Implement `apply_order_node(self, state: LeaderTurnState)`:
1. Grab `decision = state["decision"]`, `planet = self.world.planets[state["planet_id"]]`, `leader = self.world.agents[state["leader_id"]]`, and start `events: list[str] = []`.
2. If `decision.new_tax_rate is not None`: update `planet.tax_rate` and log an event.
3. Update `leader.last_speech = decision.public_speech` and log an event.
4. If `decision.build_order is not None`:
   - Look up `spec = self.catalog.building_map()[decision.build_order.catalog_id]`.
   - Deduct `spec.cost_credits` from `planet.treasury`, `spec.cost_ore` from `planet.ore_stock`, and `spec.cost_energy` from `planet.energy_stock`.
   - Pick an open coordinate via `pos = find_open_build_slot(planet)`.
   - Append a new `BuildingInstance(id=f"{planet.id}_{spec.id}_{len(planet.buildings) + 1}", catalog_id=spec.id, planet_id=planet.id, position=pos, status="planned")` to `planet.buildings` and log an event.
5. Return `{"applied_events": events}`.

---

## Live 3D Demo Moment!
Once all 5 Milestone 2 tests pass:
1. Start FastAPI: `uvicorn app.main:app --reload`
2. Open `client/scenes/Main.tscn` in Godot 4.8 (`F5`) and press `1` to view **Planet Claude**.
3. Call `POST /api/leader-turn/planet_claude` in `http://localhost:8000/docs` — watch Governor Claude's newly planned **Hydroponics Bio-Silo cyan hologram blueprint** pop straight into your live 3D colony over WebSockets!
