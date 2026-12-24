"""Initial 3-planet + 2-moon sci-fi civilization seed."""

from app.schemas import (
    Agent,
    AgentRole,
    BuildingInstance,
    Moon,
    Planet,
    ProviderName,
    Vec3,
    WorldState,
)

CITIZEN_ARCHETYPES: list[tuple[str, str]] = [
    ("Hydroponics Farmer", "tending crops"),
    ("Hab Engineer", "maintaining domes"),
    ("Ore Miner", "refining minerals"),
    ("Cantina Keeper", "serving crew"),
    ("Med Officer", "checking vitals"),
    ("Shuttle Pilot", "inspecting thrusters"),
]


def _starter_buildings(planet_id: str) -> list[BuildingInstance]:
    layout = [
        ("command_tower", Vec3(x=0.0, y=0.0, z=-34.0), 0.0, "operational"),
        ("pod_hab_large", Vec3(x=-34.0, y=0.0, z=-12.0), 25.0, "operational"),
        ("hydro_silo", Vec3(x=32.0, y=0.0, z=-10.0), -15.0, "operational"),
        ("cantina_hub", Vec3(x=0.0, y=0.0, z=4.0), 0.0, "operational"),
        ("generator", Vec3(x=-24.0, y=0.0, z=24.0), 90.0, "operational"),
        ("landing_pad", Vec3(x=36.0, y=0.0, z=30.0), 0.0, "operational"),
        ("research_lab", Vec3(x=-24.0, y=0.0, z=-36.0), 15.0, "planned"),
    ]
    return [
        BuildingInstance(
            id=f"{planet_id}_{cat_id}_1",
            catalog_id=cat_id,
            planet_id=planet_id,
            position=pos,
            rotation_y_deg=rot,
            status=status,
        )
        for cat_id, pos, rot, status in layout
    ]


def create_initial_world() -> WorldState:
    """Create the initial 3 home planets, 2 unclaimed moons, 3 leaders, and 18 citizens."""
    planets = {
        "planet_claude": Planet(
            id="planet_claude",
            name="Aurelia (Claude)",
            leader_model=ProviderName.ANTHROPIC,
            biome="Verdant Bio-Dome",
            color_hex="#D97757",
            orbit_radius=18.0,
            orbit_angle_deg=0.0,
            treasury=1000.0,
            tax_rate=0.15,
            base_wage=10.0,
            food_stock=80,
            food_price=7.0,
            ore_stock=30,
            energy_stock=50,
            buildings=_starter_buildings("planet_claude"),
        ),
        "planet_chatgpt": Planet(
            id="planet_chatgpt",
            name="Vulcanis (ChatGPT)",
            leader_model=ProviderName.OPENAI,
            biome="Industrial Forge",
            color_hex="#10A37F",
            orbit_radius=26.0,
            orbit_angle_deg=120.0,
            treasury=1100.0,
            tax_rate=0.18,
            base_wage=12.0,
            food_stock=45,
            food_price=9.0,
            ore_stock=85,
            energy_stock=55,
            buildings=_starter_buildings("planet_chatgpt"),
        ),
        "planet_gemini": Planet(
            id="planet_gemini",
            name="Cryon (Gemini)",
            leader_model=ProviderName.GEMINI,
            biome="Crystal Research Tundra",
            color_hex="#4285F4",
            orbit_radius=34.0,
            orbit_angle_deg=240.0,
            treasury=1050.0,
            tax_rate=0.14,
            base_wage=11.0,
            food_stock=55,
            food_price=8.0,
            ore_stock=45,
            energy_stock=90,
            buildings=_starter_buildings("planet_gemini"),
        ),
    }

    moons = {
        "moon_selene": Moon(
            id="moon_selene",
            name="Selene Ice Moon",
            resource_type="water_ice",
            resource_richness=100,
            orbit_radius=22.0,
            orbit_angle_deg=60.0,
        ),
        "moon_kestrel": Moon(
            id="moon_kestrel",
            name="Kestrel Ore Asteroid",
            resource_type="rare_ore",
            resource_richness=120,
            orbit_radius=30.0,
            orbit_angle_deg=195.0,
        ),
    }

    agents: dict[str, Agent] = {}
    leader_names = {
        "planet_claude": ("leader_claude", "Governor Claude"),
        "planet_chatgpt": ("leader_chatgpt", "Chancellor ChatGPT"),
        "planet_gemini": ("leader_gemini", "Archon Gemini"),
    }

    for planet_id, (leader_id, leader_name) in leader_names.items():
        agents[leader_id] = Agent(
            id=leader_id,
            name=leader_name,
            role=AgentRole.LEADER,
            profession="Planetary Leader",
            planet_id=planet_id,
            location_body_id=planet_id,
            position=Vec3(x=0.0, y=0.0, z=0.0),
            credits=500.0,
            current_activity="reviewing colony telemetry",
        )

        for idx, (profession, activity) in enumerate(CITIZEN_ARCHETYPES, start=1):
            cid = f"{planet_id}_cit_{idx}"
            agents[cid] = Agent(
                id=cid,
                name=f"Colonist {planet_id.split('_')[1].title()}-{idx}",
                role=AgentRole.CITIZEN,
                profession=profession,
                planet_id=planet_id,
                location_body_id=planet_id,
                position=Vec3(x=float((idx - 3) * 3), y=0.0, z=float((idx % 3) * 3)),
                credits=40.0,
                current_activity=activity,
            )

    return WorldState(day=1, hour=8.0, planets=planets, moons=moons, agents=agents)
