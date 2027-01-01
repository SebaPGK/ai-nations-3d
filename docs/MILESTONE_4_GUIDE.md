# Milestone 4 — Custom `ai-nations-mcp` Server

Building a real **Model Context Protocol (MCP)** server with typed tools, read-only resources, and strict input validation is one of the highest-signal skills across modern AI Platform & Applied AI job postings (Supabase, Piwik PRO, Moondigo, deepsense.ai, Blackbird, Booksy).

Notice how `backend/app/mcp_server.py` separates:
- **`NationsMCPContext`**: pure testable business logic (world engine + hybrid RAG memory + LangGraph runner + `BudgetGovernor`)
- **`create_mcp_server(ctx)`**: thin MCP SDK v2 `MCPServer` protocol adapter registering `@mcp.resource("world://summary")` and `@mcp.tool()` endpoints!

All 3 tasks live in `backend/app/mcp_server.py`. Run your specs anytime with:
```powershell
cd backend
.\.venv\Scripts\pytest.exe -m milestone4_task -v
```

---

## Task 10 — Hybrid RAG Memory Tool (`NationsMCPContext.search_agent_memories`)
**CV Skill:** Exposing your `pgvector`/hybrid RAG memory retrieval as a reusable MCP tool with input validation.

1. Validate `agent_id in self.engine.state.agents` (raise `ValueError` if unknown) and `limit >= 1` (raise `ValueError` otherwise).
2. Call `rank_memories(...)` with:
   - `self.memories`
   - `agent_id=agent_id`
   - `query_text=query_text`
   - `query_embedding=[1.0, 0.0, 0.0]`
   - `current_day=self.engine.state.day`
   - `limit=limit`
3. Return a list of JSON-friendly dicts:
   ```python
   {
       "id": item.memory.id,
       "day": item.memory.day,
       "content": item.memory.content,
       "score": round(item.score, 4),
       "lexical": round(item.lexical, 4),
   }
   ```

---

## Task 11 — Validated Crisis Injection Tool (`NationsMCPContext.inject_crisis`)
**CV Skill:** Guardrailed mutating MCP tools with strict allowlist validation & structured return payloads.

1. Validate `planet_id in self.engine.state.planets` (raise `ValueError` if unknown).
2. Handle the 4 exact `crisis_type` values (and raise `ValueError` for anything else):
   - `"famine"`: `planet.food_stock = 4`, and for every citizen on `planet_id` (`self.engine.get_citizens(planet_id)`), set `hunger = 22.0` and `approval = 38.0`.
   - `"blackout"`: `planet.energy_stock = 5`.
   - `"revolt"`: `planet.tax_rate = 0.35`, and for every citizen on `planet_id`, set `social = 20.0` and `approval = 24.0`.
   - `"windfall"`: `planet.treasury += 500.0` and `planet.ore_stock += 40`.
3. Return `{"planet_id": planet_id, "crisis_type": crisis_type, "report": self.get_planet_report(planet_id)}`.

---

## Task 12 — LangGraph Leader Turn Tool (`NationsMCPContext.trigger_leader_turn`)
**CV Skill:** Composing MCP tool calls with stateful async LangGraph agents + `BudgetGovernor` caps.

1. Validate `planet_id in self.engine.state.planets` (raise `ValueError` if unknown).
2. Run `result = await self.runner.run_turn(planet_id)`.
3. Extract `decision = result.get("decision")` and return:
   ```python
   {
       "planet_id": planet_id,
       "provider_used": result.get("provider_used", "none"),
       "retry_count": int(result.get("retry_count", 0)),
       "budget_blocked": bool(result.get("budget_blocked", False)),
       "cost_usd": float(result.get("cost_usd", 0.0)),
       "applied_events": result.get("applied_events", []),
       "decision": decision.model_dump(mode="json") if decision is not None else None,
   }
   ```

---

## Connecting Your Live MCP Server
Once Tasks 10–12 pass, you can run `python -m app.mcp_server` over stdio or wire it directly into Claude Code / Antigravity's `mcp_config.json`!
