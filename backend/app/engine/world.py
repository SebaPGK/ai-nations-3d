"""Authoritative deterministic simulation loop ($0 LLM cost)."""

from app.engine.seed import create_initial_world
from app.schemas import Agent, AgentRole, Planet, WorldState


def clamp(value: float, low: float = 0.0, high: float = 100.0) -> float:
    return max(low, min(high, value))


class WorldEngine:
    """Owns ground-truth planetary state, needs decay, and colony economics."""

    def __init__(self, state: WorldState | None = None) -> None:
        self.state = state or create_initial_world()

    def get_citizens(self, planet_id: str | None = None) -> list[Agent]:
        return [
            agent
            for agent in self.state.agents.values()
            if agent.role == AgentRole.CITIZEN
            and (planet_id is None or agent.planet_id == planet_id)
        ]
        
    def get_planet(self, planet_id: str) -> Planet:
        return self.state.planets[planet_id]

    def tick_needs_and_economy(self, dt_hours: float = 1.0) -> WorldState:
        """Advance deterministic citizen needs, food purchases, wages/taxes, and time.

        TODO(sebastian) — Milestone 1, Task 1 (see docs/MILESTONE_1_GUIDE.md):
        1. For every citizen in self.state.agents:
           - Decay hunger by 4.0 * dt_hours, energy by 3.5 * dt_hours, social by 2.5 * dt_hours
             (use clamp(..., 0.0, 100.0)).
           - If hunger < 30.0 and credits >= planet.food_price and planet.food_stock > 0:
             buy 1 food unit (credits -= food_price, food_stock -= 1,
             hunger = clamp(hunger + 45.0)).
           - Compute gross_wage = planet.base_wage * dt_hours:
             tax = gross_wage * planet.tax_rate -> planet.treasury += tax
             net = gross_wage - tax -> citizen.credits += net
           - Update approval (clamped 0..100):
             if hunger < 20.0 -> approval -= 5.0 * dt_hours
             elif hunger >= 60.0 and energy >= 50.0 -> approval += 1.5 * dt_hours
        2. Advance self.state.hour += dt_hours; wrap at 24.0 and increment self.state.day.
        3. Return self.state.
        """
        
        for citizen in self.get_citizens():
            citizen.hunger = clamp(citizen.hunger - (4 * dt_hours), 0.0, 100.0)
            citizen.energy = clamp(citizen.energy - (3.5 * dt_hours), 0.0, 100.0)
            citizen.social = clamp(citizen.social - (2.5 * dt_hours), 0.0, 100.0)
            
            planet = self.get_planet(citizen.planet_id)
            
            if (citizen.hunger < 30.0 
                and citizen.credits >= planet.food_price 
                and planet.food_stock > 0):
                
                # Buy food
                citizen.credits -= planet.food_price
                planet.food_stock -= 1
                citizen.hunger = clamp(citizen.hunger + 45.0)
                
            gross_wage = planet.base_wage * dt_hours
            tax = gross_wage * planet.tax_rate
            planet.treasury += tax
            net = gross_wage - tax
            citizen.credits += net
            
            if citizen.hunger < 20.0:
                citizen.approval = clamp(citizen.approval - (5.0 * dt_hours))
            elif citizen.hunger >= 60.0 and citizen.energy >= 50.0:
                citizen.approval = clamp(citizen.approval + (1.5 * dt_hours))
            
        self.state.hour += dt_hours
        if int(self.state.hour // 24.0) >= 1:
            self.state.day += int(self.state.hour // 24.0)
            self.state.hour %= 24.0
            
        return self.state
