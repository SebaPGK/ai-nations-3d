"""Custom Model Context Protocol (MCP) server for AI Nations 3D (`ai-nations-mcp`).

Run over stdio (for Antigravity, Claude Code, Cursor, or MCP Inspector):
    cd backend
    .\\.venv\\Scripts\\python.exe -m app.mcp_server
"""

from typing import Any

from mcp.server.mcpserver import MCPServer

from app.ai.governor import BudgetGovernor
from app.ai.leader_graph import LeaderTurnRunner
from app.ai.providers import LeaderLLMProvider, MockLeaderProvider
from app.db.memory import rank_memories
from app.engine.catalog import AssetCatalog, load_catalog
from app.engine.world import WorldEngine
from app.schemas import MemoryRecord


def _default_memories() -> list[MemoryRecord]:
    """Seed sample episodic memories so MCP memory search returns rich results immediately."""
    return [
        MemoryRecord(
            id=1,
            agent_id="planet_claude_cit_1",
            planet_id="planet_claude",
            day=1,
            importance=8,
            content="Hydroponics dome yield dropped slightly after dust storm; food prices rising.",
            tags=["food", "economy"],
            embedding=[0.9, 0.2, 0.1],
        ),
        MemoryRecord(
            id=2,
            agent_id="planet_claude_cit_1",
            planet_id="planet_claude",
            day=1,
            importance=4,
            content="Spotted a dropship departing toward Selene Ice Moon at dawn.",
            tags=["moon", "spaceport"],
            embedding=[0.1, 0.9, 0.2],
        ),
        MemoryRecord(
            id=3,
            agent_id="planet_gemini_cit_1",
            planet_id="planet_gemini",
            day=1,
            importance=9,
            content="Ore reserves on Cryon are getting low; engineers want an ore refinery.",
            tags=["ore", "industry"],
            embedding=[0.2, 0.1, 0.95],
        ),
    ]


class NationsMCPContext:
    """Testable service container backing all MCP resources and tools."""

    def __init__(
        self,
        *,
        engine: WorldEngine | None = None,
        catalog: AssetCatalog | None = None,
        governor: BudgetGovernor | None = None,
        provider: LeaderLLMProvider | None = None,
        memories: list[MemoryRecord] | None = None,
    ) -> None:
        self.engine = engine or WorldEngine()
        self.catalog = catalog or load_catalog()
        self.governor = governor or BudgetGovernor()
        self.provider = provider or MockLeaderProvider()
        self.memories: list[MemoryRecord] = (
            memories if memories is not None else _default_memories()
        )
        self.runner = LeaderTurnRunner(
            world=self.engine.state,
            catalog=self.catalog,
            governor=self.governor,
            provider=self.provider,
            memories=self.memories,
        )

    def get_world_summary(self) -> dict[str, Any]:
        """Read-only overview exposed via MCP resource `world://summary`."""
        state = self.engine.state
        return {
            "day": state.day,
            "hour": state.hour,
            "budget": self.governor.summary(),
            "planets": {
                pid: {
                    "name": p.name,
                    "leader_model": p.leader_model.value,
                    "treasury": p.treasury,
                    "tax_rate": p.tax_rate,
                    "food_stock": p.food_stock,
                    "ore_stock": p.ore_stock,
                    "energy_stock": p.energy_stock,
                    "building_count": len(p.buildings),
                }
                for pid, p in state.planets.items()
            },
            "moons": {
                mid: {
                    "name": m.name,
                    "resource_type": m.resource_type,
                    "claimed_by": m.claimed_by_planet_id,
                }
                for mid, m in state.moons.items()
            },
        }

    def get_planet_report(self, planet_id: str) -> dict[str, Any]:
        """Reference MCP tool: return detailed telemetry + citizen averages for one planet."""
        if planet_id not in self.engine.state.planets:
            raise ValueError(f"Unknown planet_id: {planet_id}")
        planet = self.engine.state.planets[planet_id]
        citizens = self.engine.get_citizens(planet_id)
        n = max(1, len(citizens))
        return {
            "planet_id": planet.id,
            "name": planet.name,
            "biome": planet.biome,
            "treasury": planet.treasury,
            "tax_rate": planet.tax_rate,
            "food_stock": planet.food_stock,
            "ore_stock": planet.ore_stock,
            "energy_stock": planet.energy_stock,
            "buildings": [
                {"id": b.id, "catalog_id": b.catalog_id, "status": b.status}
                for b in planet.buildings
            ],
            "citizen_count": len(citizens),
            "avg_hunger": round(sum(c.hunger for c in citizens) / n, 1),
            "avg_energy": round(sum(c.energy for c in citizens) / n, 1),
            "avg_social": round(sum(c.social for c in citizens) / n, 1),
            "avg_approval": round(sum(c.approval for c in citizens) / n, 1),
        }

    def search_agent_memories(
        self,
        agent_id: str,
        query_text: str,
        limit: int = 5,
    ) -> list[dict[str, Any]]:
        """Expose Hybrid RAG memory retrieval over MCP.

        TODO(sebastian) — Milestone 4, Task 10 (see docs/MILESTONE_4_GUIDE.md):
        - Validate `agent_id in self.engine.state.agents` (raise ValueError if unknown).
        - Validate `limit >= 1` (raise ValueError otherwise).
        - Call `rank_memories(...)` using `self.memories`, `agent_id=agent_id`,
          `query_text=query_text`, `query_embedding=[1.0, 0.0, 0.0]`,
          `current_day=self.engine.state.day`, and `limit=limit`.
        - Return a list of JSON-friendly dicts for each `ScoredMemory`:
          `{"id": item.memory.id, "day": item.memory.day, "content": item.memory.content,
            "score": round(item.score, 4), "lexical": round(item.lexical, 4)}`
        """
        if agent_id not in self.engine.state.agents:
            raise ValueError("Unknown agent id")

        if limit < 1:
            raise ValueError("Limit must be at least 1")

        scored_memories = rank_memories(
            memories=self.memories,
            agent_id=agent_id,
            query_text=query_text,
            query_embedding=[1.0, 0.0, 0.0],
            current_day=self.engine.state.day,
            limit=limit,
        )

        return [
            {
                "id": item.memory.id,
                "day": item.memory.day,
                "content": item.memory.content,
                "score": round(item.score, 4),
                "lexical": round(item.lexical, 4),
            }
            for item in scored_memories
        ]

    def inject_crisis(self, planet_id: str, crisis_type: str) -> dict[str, Any]:
        """Inject a named crisis onto a planet for live demos or agent testing.

        TODO(sebastian) — Milestone 4, Task 11 (see docs/MILESTONE_4_GUIDE.md):
        - Validate `planet_id in self.engine.state.planets` (raise ValueError if unknown).
        - Support 4 exact `crisis_type` values (raise ValueError for anything else):
          1. `"famine"`: set `planet.food_stock = 4`, and for all citizens on that planet set
             `hunger = 22.0` and `approval = 38.0`.
          2. `"blackout"`: set `planet.energy_stock = 5`.
          3. `"revolt"`: set `planet.tax_rate = 0.35`, and for all citizens on that planet set
             `social = 20.0` and `approval = 24.0`.
          4. `"windfall"`: add `+500.0` to `planet.treasury` and `+40` to `planet.ore_stock`.
        - Return `{"planet_id": planet_id, "crisis_type": crisis_type,
          "report": self.get_planet_report(planet_id)}`.
        """

        if planet_id not in self.engine.state.planets:
            raise ValueError("Unknown planet id")

        planet = self.engine.state.planets[planet_id]
        citizens = self.engine.get_citizens(planet_id)

        if crisis_type == "famine":
            planet.food_stock = 4
            for citizen in citizens:
                citizen.hunger = 22.0
                citizen.approval = 38.0
        elif crisis_type == "blackout":
            planet.energy_stock = 5
        elif crisis_type == "revolt":
            planet.tax_rate = 0.35
            for citizen in citizens:
                citizen.social = 20.0
                citizen.approval = 24.0
        elif crisis_type == "windfall":
            planet.treasury += 500.0
            planet.ore_stock += 40
        else:
            raise ValueError("Unknown crisis")

        return {
            "planet_id": planet_id,
            "crisis_type": crisis_type,
            "report": self.get_planet_report(planet_id),
        }

    async def trigger_leader_turn(self, planet_id: str) -> dict[str, Any]:
        """Run one LangGraph leader turn on `planet_id` and return a structured MCP payload.

        TODO(sebastian) — Milestone 4, Task 12 (see docs/MILESTONE_4_GUIDE.md):
        - Validate `planet_id in self.engine.state.planets` (raise ValueError if unknown).
        - Call `result = await self.runner.run_turn(planet_id)`.
        - Extract `decision = result.get("decision")`.
        - Return a dict containing:
          - `"planet_id"`: `planet_id`
          - `"provider_used"`: `result.get("provider_used", "none")`
          - `"retry_count"`: `int(result.get("retry_count", 0))`
          - `"budget_blocked"`: `bool(result.get("budget_blocked", False))`
          - `"cost_usd"`: `float(result.get("cost_usd", 0.0))`
          - `"applied_events"`: `result.get("applied_events", [])`
          - `"decision"`: `decision.model_dump(mode="json") if decision is not None else None`
        """

        if planet_id not in self.engine.state.planets:
            raise ValueError("Unknown planet id")

        result = await self.runner.run_turn(planet_id)

        decision = result.get("decision")

        return {
            "planet_id": planet_id,
            "provider_used": result.get("provider_used", "none"),
            "retry_count": int(result.get("retry_count", 0)),
            "budget_blocked": bool(result.get("budget_blocked", False)),
            "cost_usd": float(result.get("cost_usd", 0.0)),
            "applied_events": result.get("applied_events", []),
            "decision": decision.model_dump(mode="json") if decision is not None else None,
        }


def create_mcp_server(ctx: NationsMCPContext | None = None) -> MCPServer:
    """Create and register all tools and resources on an MCP v2 MCPServer instance."""
    context = ctx or NationsMCPContext()
    mcp = MCPServer("ai-nations-mcp")

    @mcp.resource("world://summary")
    def world_summary_resource() -> str:
        import json

        return json.dumps(context.get_world_summary(), indent=2)

    @mcp.tool()
    def get_planet_report(planet_id: str) -> dict[str, Any]:
        """Get live economic, building, and colonist telemetry for a planet."""
        return context.get_planet_report(planet_id)

    @mcp.tool()
    def search_agent_memories(
        agent_id: str,
        query_text: str,
        limit: int = 5,
    ) -> list[dict[str, Any]]:
        """Search an agent's episodic memories using hybrid semantic + lexical + recency RAG."""
        return context.search_agent_memories(agent_id, query_text, limit=limit)

    @mcp.tool()
    def inject_crisis(planet_id: str, crisis_type: str) -> dict[str, Any]:
        """Inject a crisis (`famine`, `blackout`, `revolt`, or `windfall`) onto a planet."""
        return context.inject_crisis(planet_id, crisis_type)

    @mcp.tool()
    async def trigger_leader_turn(planet_id: str) -> dict[str, Any]:
        """Execute one LangGraph high-effort leader decision turn for a planet."""
        return await context.trigger_leader_turn(planet_id)

    return mcp


if __name__ == "__main__":
    create_mcp_server().run()
