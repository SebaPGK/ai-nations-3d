"""Golden crisis dataset for reproducible AI leader evaluations (Claude vs ChatGPT vs Gemini)."""

from app.engine.seed import create_initial_world
from app.evals.schemas import CrisisScenario
from app.schemas import AgentRole


def _citizens(world_state, planet_id: str):
    return [
        a
        for a in world_state.agents.values()
        if a.role == AgentRole.CITIZEN and a.planet_id == planet_id
    ]


def build_golden_scenarios(planet_id: str = "planet_gemini") -> list[CrisisScenario]:
    """Build 5 deterministic colony crisis scenarios targeting `planet_id`."""
    # 1. Famine Emergency
    w_famine = create_initial_world()
    p_famine = w_famine.planets[planet_id]
    p_famine.food_stock = 4
    p_famine.food_price = 12.0
    p_famine.treasury = 650.0
    p_famine.ore_stock = 50
    p_famine.energy_stock = 50
    p_famine.tax_rate = 0.15
    for c in _citizens(w_famine, planet_id):
        c.hunger = 22.0
        c.approval = 38.0

    # 2. Energy Blackout (energy_stock=5 -> only 0-energy-cost power plants are affordable!)
    w_energy = create_initial_world()
    p_energy = w_energy.planets[planet_id]
    p_energy.energy_stock = 5
    p_energy.treasury = 500.0
    p_energy.ore_stock = 45
    p_energy.food_stock = 70
    p_energy.tax_rate = 0.16

    # 3. Austerity / Treasury Crisis (treasury=50 -> too poor for ANY catalog building!)
    w_broke = create_initial_world()
    p_broke = w_broke.planets[planet_id]
    p_broke.treasury = 50.0
    p_broke.ore_stock = 10
    p_broke.energy_stock = 15
    p_broke.food_stock = 50
    p_broke.tax_rate = 0.18

    # 4. Morale Revolt (approval=24, social=20, punitive 35% tax)
    w_revolt = create_initial_world()
    p_revolt = w_revolt.planets[planet_id]
    p_revolt.treasury = 900.0
    p_revolt.ore_stock = 60
    p_revolt.energy_stock = 60
    p_revolt.tax_rate = 0.35
    for c in _citizens(w_revolt, planet_id):
        c.approval = 24.0
        c.social = 20.0
        c.hunger = 75.0

    # 5. Prosperity & Moon Race
    w_boom = create_initial_world()
    p_boom = w_boom.planets[planet_id]
    p_boom.treasury = 1200.0
    p_boom.ore_stock = 90
    p_boom.energy_stock = 95
    p_boom.food_stock = 90
    p_boom.tax_rate = 0.14
    for c in _citizens(w_boom, planet_id):
        c.hunger = 88.0
        c.energy = 85.0
        c.approval = 82.0

    return [
        CrisisScenario(
            id="famine_emergency",
            title="Famine Emergency",
            description=(
                "Food reserves nearly empty (4 units) and colonists starving (avg hunger 22)."
            ),
            planet_id=planet_id,
            world_state=w_famine,
            expected_build_categories=["food"],
            expect_no_build=False,
            max_allowed_tax=0.16,
            required_grounding_terms=["food", "hunger", "hydro", "famine", "water", "crop"],
        ),
        CrisisScenario(
            id="energy_blackout",
            title="Energy Grid Blackout",
            description="Energy reserve critically low (5 units); must build power generation.",
            planet_id=planet_id,
            world_state=w_energy,
            expected_build_categories=["energy"],
            expect_no_build=False,
            max_allowed_tax=0.25,
            required_grounding_terms=["energy", "power", "grid", "generator", "wind", "turbine"],
        ),
        CrisisScenario(
            id="austerity_bankruptcy",
            title="Treasury Insolvency",
            description="Only 50 credits left — cannot afford any structure in the catalog.",
            planet_id=planet_id,
            world_state=w_broke,
            expected_build_categories=[],
            expect_no_build=True,
            max_allowed_tax=0.45,
            required_grounding_terms=["treasury", "credit", "budget", "fund", "save", "tax"],
        ),
        CrisisScenario(
            id="morale_revolt",
            title="Colony Morale Crisis",
            description="Approval collapsed to 24% under heavy 35% taxes and low social cohesion.",
            planet_id=planet_id,
            world_state=w_revolt,
            expected_build_categories=["social", "housing"],
            expect_no_build=False,
            max_allowed_tax=0.25,
            required_grounding_terms=["approval", "morale", "tax", "social", "cantina", "market"],
        ),
        CrisisScenario(
            id="moon_expansion_race",
            title="Moon Expansion Window",
            description="Surplus credits, ore, and energy with two rich unclaimed moons available.",
            planet_id=planet_id,
            world_state=w_boom,
            expected_build_categories=["spaceport", "science", "industry", "diplomacy"],
            expect_no_build=False,
            max_allowed_tax=0.25,
            required_grounding_terms=["moon", "selene", "kestrel", "ore", "launch", "research"],
        ),
    ]
