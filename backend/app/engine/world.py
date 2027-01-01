"""Authoritative deterministic simulation loop ($0 LLM cost)."""

from app.engine.catalog import AssetCatalog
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
        """Advance deterministic citizen needs, food purchases, wages/taxes, and time."""
        for citizen in self.get_citizens():
            citizen.hunger = clamp(citizen.hunger - (4 * dt_hours), 0.0, 100.0)
            citizen.energy = clamp(citizen.energy - (3.5 * dt_hours), 0.0, 100.0)
            citizen.social = clamp(citizen.social - (2.5 * dt_hours), 0.0, 100.0)

            planet = self.get_planet(citizen.planet_id)

            if (
                citizen.hunger < 30.0
                and citizen.credits >= planet.food_price
                and planet.food_stock > 0
            ):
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

    def advance_construction(self, dt_hours: float, catalog: AssetCatalog) -> list[str]:
        """Advance planned/constructing blueprints and credit operational colony production."""
        completed: list[str] = []
        bmap = catalog.building_map()
        day_fraction = max(0.0, dt_hours) / 24.0

        for planet in self.state.planets.values():
            for bld in planet.buildings:
                spec = bmap.get(bld.catalog_id)
                if spec is None:
                    continue
                if bld.status in ("planned", "constructing"):
                    bld.progress_hours += dt_hours
                    if bld.progress_hours >= spec.build_hours:
                        bld.status = "operational"
                        completed.append(f"{planet.id}:{bld.catalog_id}")
                    elif bld.progress_hours > 0.0:
                        bld.status = "constructing"
                elif bld.status == "operational" and day_fraction > 0.0:
                    food_gain = round(spec.effects.get("food_per_day", 0) * day_fraction)
                    ore_gain = round(spec.effects.get("ore_per_day", 0) * day_fraction)
                    energy_gain = round(spec.effects.get("energy_per_day", 0) * day_fraction)
                    planet.food_stock += int(food_gain)
                    planet.ore_stock += int(ore_gain)
                    planet.energy_stock += int(energy_gain)
        return completed
