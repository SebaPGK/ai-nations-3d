"""FastAPI entrypoint + WebSocket world state stream for Godot 4 clients."""

from fastapi import FastAPI, HTTPException, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware

from app.ai.governor import BudgetGovernor
from app.config import settings
from app.engine.catalog import AssetCatalog, load_catalog
from app.engine.world import WorldEngine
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
governor = BudgetGovernor.from_settings(settings)
connected_clients: set[WebSocket] = set()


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


@app.post("/api/step", response_model=WorldState)
async def step_world(dt_hours: float = 1.0) -> WorldState:
    try:
        state = engine.tick_needs_and_economy(dt_hours=dt_hours)
    except NotImplementedError as exc:
        raise HTTPException(status_code=501, detail=str(exc)) from exc

    payload = state.model_dump(mode="json")
    stale: list[WebSocket] = []
    for ws in connected_clients:
        try:
            await ws.send_json({"type": "world_state", "data": payload})
        except Exception:
            stale.append(ws)
    for ws in stale:
        connected_clients.discard(ws)

    return state


@app.websocket("/ws/world")
async def ws_world(websocket: WebSocket) -> None:
    """Streams planetary state snapshots to connected Godot 4 / web viewers."""
    await websocket.accept()
    connected_clients.add(websocket)
    governor.hibernating = False
    try:
        await websocket.send_json(
            {"type": "world_state", "data": engine.state.model_dump(mode="json")}
        )
        while True:
            msg = await websocket.receive_json()
            if msg.get("type") == "ping":
                await websocket.send_json({"type": "pong"})
    except WebSocketDisconnect:
        pass
    finally:
        connected_clients.discard(websocket)
