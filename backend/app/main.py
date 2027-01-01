"""FastAPI entrypoint + WebSocket world state stream for Godot 4 clients."""

from fastapi import FastAPI, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware

from app.ai.governor import BudgetGovernor
from app.ai.leader_graph import LeaderTurnRunner
from app.ai.providers import LiveProviderRouter, build_provider_for_settings
from app.config import settings
from app.engine.catalog import AssetCatalog, load_catalog
from app.engine.world import WorldEngine
from app.mcp_server import NationsMCPContext
from app.schemas import WorldState

app = FastAPI(
    title="AI Nations 3D API",
    version="0.1.0",
    description="Cost-capped multi-agent 3D planetary civilization backend",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

engine = WorldEngine()
catalog = load_catalog()
governor = BudgetGovernor.from_settings(settings)
active_provider = build_provider_for_settings(settings)
leader_runner = LeaderTurnRunner(
    world=engine.state,
    catalog=catalog,
    governor=governor,
    provider=active_provider,
)
mcp_ctx = NationsMCPContext(
    engine=engine,
    catalog=catalog,
    governor=governor,
    provider=active_provider,
)
connected_clients: set[WebSocket] = set()


async def _broadcast_world() -> None:
    payload = engine.state.model_dump(mode="json")
    budget = governor.summary()
    stale: list[WebSocket] = []
    for ws in connected_clients:
        try:
            await ws.send_json({"type": "world_state", "data": payload, "budget": budget})
        except Exception:
            stale.append(ws)
    for ws in stale:
        connected_clients.discard(ws)


@app.get("/health")
async def health() -> dict[str, object]:
    return {
        "status": "ok",
        "llm_mode": settings.llm_mode,
        "planets": len(engine.state.planets),
        "moons": len(engine.state.moons),
        "agents": len(engine.state.agents),
    }


@app.get("/api/world", response_model=WorldState)
async def get_world() -> WorldState:
    return engine.state


@app.get("/api/catalog", response_model=AssetCatalog)
async def get_catalog() -> AssetCatalog:
    return load_catalog()


@app.get("/api/budget")
async def get_budget() -> dict[str, object]:
    return governor.summary()


@app.get("/api/providers")
async def get_providers() -> dict[str, object]:
    if isinstance(active_provider, LiveProviderRouter):
        status = active_provider.configured_providers()
    else:
        status = {"gemini": "mock", "anthropic": "mock", "openai": "mock"}
    return {"llm_mode": settings.llm_mode, "providers": status}


@app.post("/api/step", response_model=WorldState)
async def step_world(dt_hours: float = 1.0) -> WorldState:
    try:
        state = engine.tick_needs_and_economy(dt_hours=dt_hours)
        engine.advance_construction(dt_hours=dt_hours, catalog=catalog)
    except NotImplementedError as exc:
        raise HTTPException(status_code=501, detail=str(exc)) from exc

    await _broadcast_world()
    return state


@app.post("/api/crisis/{planet_id}/{crisis_type}")
async def trigger_crisis_endpoint(planet_id: str, crisis_type: str) -> dict[str, object]:
    """Inject a named crisis (`famine`, `blackout`, `revolt`, `windfall`) and broadcast."""
    try:
        out = mcp_ctx.inject_crisis(planet_id, crisis_type)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    await _broadcast_world()
    return out


@app.post("/api/leader-turn/{planet_id}")
async def trigger_leader_turn(planet_id: str) -> dict[str, object]:
    """Run one LangGraph decision cycle for a planet's embodied AI leader."""
    if planet_id not in engine.state.planets:
        raise HTTPException(status_code=404, detail=f"Unknown planet: {planet_id}")
    try:
        result = await leader_runner.run_turn(planet_id)
    except NotImplementedError as exc:
        raise HTTPException(status_code=501, detail=str(exc)) from exc

    await _broadcast_world()
    decision = result.get("decision")
    return {
        "planet_id": planet_id,
        "provider_used": result.get("provider_used", "none"),
        "retry_count": result.get("retry_count", 0),
        "budget_blocked": result.get("budget_blocked", False),
        "applied_events": result.get("applied_events", []),
        "decision": decision.model_dump(mode="json") if decision is not None else None,
    }


@app.websocket("/ws/world")
async def ws_world(websocket: WebSocket) -> None:
    """Streams planetary state snapshots to connected Godot 4 / web viewers."""
    await websocket.accept()
    connected_clients.add(websocket)
    governor.hibernating = False
    try:
        await websocket.send_json(
            {
                "type": "world_state",
                "data": engine.state.model_dump(mode="json"),
                "budget": governor.summary(),
            }
        )
        while True:
            msg = await websocket.receive_json()
            if msg.get("type") == "ping":
                await websocket.send_json({"type": "pong"})
    except WebSocketDisconnect:
        pass
    finally:
        connected_clients.discard(websocket)
