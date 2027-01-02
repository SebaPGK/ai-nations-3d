"""LangGraph cyclic workflow for embodied AI leaders.

Graph topology:
    START -> observe -> retrieve_memory -> deliberate -> validate_policy
                                               ^                |
                                               | (retry < 2)    |
                                               +----------------+
                                                                | (valid) -> apply_order -> END
                                                                | (fallback) -> fallback -> END
"""

import math
from typing import Any

from langgraph.graph import END, START, StateGraph

from app.ai.governor import BudgetGovernor
from app.ai.prompts import build_leader_observation, build_leader_prompt
from app.ai.providers import LeaderLLMProvider
from app.ai.schemas import LeaderTurnState
from app.db.memory import rank_memories
from app.engine.catalog import AssetCatalog
from app.schemas import (
    AgentRole,
    BuildingInstance,
    MemoryRecord,
    Planet,
    ProviderName,
    SpendEntry,
    Vec3,
    WorldState,
)

MAX_LEADER_RETRIES = 2
ESTIMATED_LEADER_TURN_USD = 0.04


def find_open_build_slot(planet: Planet, min_spacing: float = 26.0) -> Vec3:
    """Pick the first open colony coordinate on an expanding spiral that avoids overlap."""
    for step in range(1, 48):
        angle = step * 0.85
        radius = 24.0 + step * 2.2
        cand = Vec3(
            x=round(math.cos(angle) * radius, 1),
            y=0.0,
            z=round(math.sin(angle) * radius, 1),
        )
        if all(
            math.hypot(cand.x - b.position.x, cand.z - b.position.z) >= min_spacing
            for b in planet.buildings
        ):
            return cand
    return Vec3(x=48.0, y=0.0, z=-48.0)


def route_after_validation(state: LeaderTurnState) -> str:
    """Conditional LangGraph router executed after validate_policy_node.

    TODO(sebastian) — Milestone 2, Task 5a (see docs/MILESTONE_2_GUIDE.md):
    - If state.get("budget_blocked") is True -> return "fallback"
    - If not state.get("validation_errors") -> return "apply"
    - If state.get("retry_count", 0) < MAX_LEADER_RETRIES -> return "retry"
    - Otherwise -> return "fallback"
    """
    if state.get("budget_blocked"):
        return "fallback"
    
    if not state.get("validation_errors"):
        return "apply"
    
    if state.get("retry_count", 0) < MAX_LEADER_RETRIES:
        return "retry"
    
    return "fallback"


class LeaderTurnRunner:
    """Wires WorldState, AssetCatalog, BudgetGovernor, and LLMProvider into a LangGraph workflow."""

    def __init__(
        self,
        *,
        world: WorldState,
        catalog: AssetCatalog,
        governor: BudgetGovernor,
        provider: LeaderLLMProvider,
        memories: list[MemoryRecord] | None = None,
    ) -> None:
        self.world = world
        self.catalog = catalog
        self.governor = governor
        self.provider = provider
        self.memories: list[MemoryRecord] = memories if memories is not None else []
        self._graph: Any | None = None

    def _get_leader(self, planet_id: str) -> str:
        for agent in self.world.agents.values():
            if agent.role == AgentRole.LEADER and agent.planet_id == planet_id:
                return agent.id
        raise KeyError(f"No leader found for planet {planet_id}")

    async def observe_node(self, state: LeaderTurnState) -> dict[str, Any]:
        planet_id = state["planet_id"]
        leader_id = state.get("leader_id") or self._get_leader(planet_id)
        obs = build_leader_observation(self.world, planet_id, self.catalog)
        return {
            "leader_id": leader_id,
            "observation": obs,
            "retry_count": state.get("retry_count", 0),
            "validation_errors": [],
            "budget_blocked": False,
            "applied_events": [],
        }

    async def retrieve_memory_node(self, state: LeaderTurnState) -> dict[str, Any]:
        leader_id = state["leader_id"]
        if not self.memories:
            return {"retrieved_memories": []}
        ranked = rank_memories(
            self.memories,
            agent_id=leader_id,
            query_text=state["observation"],
            query_embedding=[1.0, 0.0, 0.0],
            current_day=self.world.day,
            limit=5,
        )
        return {"retrieved_memories": [item.memory.content for item in ranked]}

    async def deliberate_node(self, state: LeaderTurnState) -> dict[str, Any]:
        planet = self.world.planets[state["planet_id"]]
        leader = self.world.agents[state["leader_id"]]
        attempt = state.get("retry_count", 0)
        target_provider = planet.leader_model

        # Guardrail: check BudgetGovernor before calling any LLM
        est_cost = 0.0 if target_provider == ProviderName.MOCK else ESTIMATED_LEADER_TURN_USD
        if not self.governor.can_spend(target_provider, est_cost):
            return {
                "decision": None,
                "budget_blocked": True,
                "validation_errors": ["BudgetGovernor blocked call: cap reached or hibernating."],
            }

        prompt = build_leader_prompt(
            leader=leader,
            observation=state["observation"],
            memories=state.get("retrieved_memories", []),
            validation_errors=state.get("validation_errors", []),
        )
        resp = await self.provider.decide(
            provider=target_provider,
            planet_id=planet.id,
            prompt=prompt,
            attempt=attempt,
        )
        self.governor.record_usage(
            SpendEntry(
                provider=resp.provider,
                model=resp.model,
                agent_id=leader.id,
                input_tokens=resp.input_tokens,
                output_tokens=resp.output_tokens,
                cost_usd=resp.cost_usd,
            )
        )
        return {
            "decision": resp.decision,
            "provider_used": resp.provider.value,
            "cost_usd": state.get("cost_usd", 0.0) + resp.cost_usd,
            "budget_blocked": False,
        }

    async def validate_policy_node(self, state: LeaderTurnState) -> dict[str, Any]:
        """Validate LeaderDecision against catalog & economic guardrails.

        TODO(sebastian) — Milestone 2, Task 4 (see docs/MILESTONE_2_GUIDE.md):
        - If state.get("budget_blocked") is True or state.get("decision") is None:
          return {"validation_errors": state.get("validation_errors", ["No decision"])}
        - Build a list `errors: list[str] = []` and check:
          1. Tax rate: if decision.new_tax_rate is not None and not (0.0 <= rate <= 0.60):
             append clear error message.
          2. Build order: if decision.build_order is not None:
             - Look up `spec = self.catalog.building_map().get(decision.build_order.catalog_id)`.
             - If `spec is None`: append error that catalog_id is unknown.
             - Else check planet can afford `spec.cost_credits` (<= planet.treasury),
               `spec.cost_ore` (<= planet.ore_stock), and `spec.cost_energy`
               (<= planet.energy_stock). Append an error for any shortfall.
          3. Target moon: if decision.target_moon_id is not None and not in self.world.moons:
             append error that moon id does not exist.
        - If `errors` is non-empty, return:
          `{"validation_errors": errors, "retry_count": state.get("retry_count", 0) + 1}`
        - If `errors` is empty, return:
          `{"validation_errors": []}`
        """
        
        decision = state.get("decision")
        planet = self.world.planets[state["planet_id"]]
        
        if state.get("budget_blocked") or decision is None:
            return {"validation_errors": state.get("validation_errors", ["No decision"])}
        
        errors: list[str] = []
        
        if decision.new_tax_rate is not None and not (0.0 <= decision.new_tax_rate <= 0.6):
            errors.append("Tax rate not in bounds (must be between 0.0 and 0.60")
        
        if decision.build_order is not None:
            spec = self.catalog.building_map().get(decision.build_order.catalog_id)
            if spec is None:
                errors.append("Provided unknown catalog_id")
            else:
                if spec.cost_credits > planet.treasury:
                    errors.append("Not enough money")
                if spec.cost_ore > planet.ore_stock:
                    errors.append("Not enough ore in stock")
                if spec.cost_energy > planet.energy_stock:
                    errors.append("Not enough energy")
        
        if decision.target_moon_id is not None and decision.target_moon_id not in self.world.moons:
            errors.append("Provided moon id doesn't exist")
            
        if len(errors) == 0:
            return {"validation_errors": []}
        else:
            return {"validation_errors": errors, "retry_count": state.get("retry_count", 0) + 1}

    async def apply_order_node(self, state: LeaderTurnState) -> dict[str, Any]:
        """Apply a validated LeaderDecision atomically to the planet & leader.

        TODO(sebastian) — Milestone 2, Task 6 (see docs/MILESTONE_2_GUIDE.md):
        - Grab `decision = state["decision"]`, `planet = self.world.planets[state["planet_id"]]`,
          and `leader = self.world.agents[state["leader_id"]]`.
        - Track human-readable strings in `events: list[str] = []`.
        - If `decision.new_tax_rate is not None`:
          set `planet.tax_rate = decision.new_tax_rate` and log an event.
        - Always set `leader.last_speech = decision.public_speech` and log an event.
        - If `decision.build_order is not None`:
          - Look up `spec = self.catalog.building_map()[decision.build_order.catalog_id]`.
          - Deduct `spec.cost_credits` from `planet.treasury`, `spec.cost_ore` from
            `planet.ore_stock`, and `spec.cost_energy` from `planet.energy_stock`.
          - Compute placement with `pos = find_open_build_slot(planet)`.
          - Append a new `BuildingInstance(id=..., catalog_id=spec.id, planet_id=planet.id,
            position=pos, status="planned")` to `planet.buildings` and log an event!
        - Return `{"applied_events": events}`.
        """
        decision = state["decision"]
        planet = self.world.planets[state["planet_id"]]
        leader = self.world.agents[state["leader_id"]]
        
        events: list[str] = []
        
        if decision is not None:
            if decision.new_tax_rate is not None:
                planet.tax_rate = decision.new_tax_rate
                events.append(f"tax_rate:{decision.new_tax_rate:.2f}")
        
            leader.last_speech = decision.public_speech
            leader.last_reasoning = decision.private_reasoning
            events.append(f"speech:{decision.public_speech}")
            
            if decision.build_order is not None:
                spec = self.catalog.building_map()[decision.build_order.catalog_id]
                planet.treasury -= spec.cost_credits
                planet.ore_stock -= spec.cost_ore
                planet.energy_stock -= spec.cost_energy

                pos = find_open_build_slot(planet)
                building_id = f"{planet.id}_{spec.id}_{len(planet.buildings) + 1}"
                planet.buildings.append(
                    BuildingInstance(
                        id=building_id,
                        catalog_id=spec.id,
                        planet_id=planet.id,
                        position=pos,
                        status="planned",
                    )
                )

                events.append(f"build_planned:{spec.id}@({pos.x},{pos.z})")

            # Milestone 6 hooks: structured live feed & persistent strategy journal
            from app.engine.autonomy import (
                record_world_event,
                short_planet_name,
                update_lab_journal,
            )
            from app.schemas import EventTag

            pname = short_planet_name(planet.id)
            if decision.build_order is not None:
                spec = self.catalog.building_map()[decision.build_order.catalog_id]
                record_world_event(
                    self.world,
                    tag=EventTag.BUILD,
                    planet_id=planet.id,
                    headline=f"{pname} ordered {spec.name}",
                )
            elif decision.public_speech:
                record_world_event(
                    self.world,
                    tag=EventTag.SPEECH,
                    planet_id=planet.id,
                    headline=f"{pname}: {decision.public_speech[:64]}",
                )

            journal_note = decision.private_reasoning.split(".")[0][:180]
            update_lab_journal(self.world, planet.id, journal_note)

        return {"applied_events": events}
            

    async def fallback_node(self, state: LeaderTurnState) -> dict[str, Any]:
        """Safe exit when BudgetGovernor blocks the call or retries are exhausted."""
        reason = (
            "budget_cap_reached"
            if state.get("budget_blocked")
            else f"validation_failed_after_{state.get('retry_count', 0)}_retries"
        )
        return {"applied_events": [f"fallback:{reason}"]}

    def build_graph(self) -> Any:
        """Assemble and compile the LangGraph StateGraph for a leader turn.

        TODO(sebastian) — Milestone 2, Task 5b (see docs/MILESTONE_2_GUIDE.md):
        - Create `graph = StateGraph(LeaderTurnState)`
        - Add 6 nodes:
          "observe", "retrieve_memory", "deliberate", "validate_policy", "apply_order", "fallback"
        - Add fixed edges:
          START -> observe -> retrieve_memory -> deliberate -> validate_policy
          apply_order -> END
          fallback -> END
        - Add conditional edges from "validate_policy" using `route_after_validation`:
          {"apply": "apply_order", "retry": "deliberate", "fallback": "fallback"}
        - Return `graph.compile()`
        """
        graph = StateGraph(LeaderTurnState)
        graph.add_node("observe", self.observe_node)
        graph.add_node("retrieve_memory", self.retrieve_memory_node)
        graph.add_node("deliberate", self.deliberate_node)
        graph.add_node("validate_policy", self.validate_policy_node)
        graph.add_node("apply_order", self.apply_order_node)
        graph.add_node("fallback", self.fallback_node)
        graph.add_edge(START, "observe").add_edge(
            "observe", "retrieve_memory").add_edge(
                "retrieve_memory", "deliberate").add_edge(
                    "deliberate", "validate_policy")
        graph.add_edge("apply_order", END)
        graph.add_edge("fallback", END)
        
        graph.add_conditional_edges(
            "validate_policy",
            route_after_validation,
            {
                "apply": "apply_order",
                "retry": "deliberate",
                "fallback": "fallback"
            }
        )
        
        return graph.compile()
        

    async def run_turn(self, planet_id: str) -> LeaderTurnState:
        if self._graph is None:
            self._graph = self.build_graph()
        result: LeaderTurnState = await self._graph.ainvoke({"planet_id": planet_id})
        return result
