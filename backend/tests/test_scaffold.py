"""Baseline scaffold tests — verify world seed, FastAPI routes, and WebSocket stream."""

from fastapi.testclient import TestClient

from app.engine.seed import create_initial_world
from app.main import app


def test_initial_world_has_3_planets_2_moons_and_21_agents() -> None:
    world = create_initial_world()
    assert len(world.planets) == 3
    assert set(world.planets.keys()) == {"planet_claude", "planet_chatgpt", "planet_gemini"}
    assert len(world.moons) == 2
    assert len(world.agents) == 21  # 3 leaders + 18 citizens


def test_health_and_world_endpoints() -> None:
    client = TestClient(app)
    health_resp = client.get("/health")
    assert health_resp.status_code == 200
    body = health_resp.json()
    assert body["status"] == "ok"
    assert body["planets"] == 3
    assert body["moons"] == 2

    world_resp = client.get("/api/world")
    assert world_resp.status_code == 200
    assert world_resp.json()["day"] == 1

    cat_resp = client.get("/api/catalog")
    assert cat_resp.status_code == 200
    catalog = cat_resp.json()
    building_ids = {b["id"] for b in catalog["buildings"]}
    assert len(building_ids) == 16
    for planet in world_resp.json()["planets"].values():
        assert len(planet["buildings"]) == 5
        for bld in planet["buildings"]:
            assert bld["catalog_id"] in building_ids


def test_websocket_sends_initial_world_snapshot() -> None:
    client = TestClient(app)
    with client.websocket_connect("/ws/world") as ws:
        msg = ws.receive_json()
        assert msg["type"] == "world_state"
        assert len(msg["data"]["planets"]) == 3
        ws.send_json({"type": "ping"})
        assert ws.receive_json() == {"type": "pong"}
