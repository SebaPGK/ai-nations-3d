"""Prompt builders for embodied AI leaders (cached system catalog + live colony briefing)."""

from app.engine.catalog import AssetCatalog
from app.schemas import Agent, AgentRole, WorldState


def build_leader_observation(world: WorldState, planet_id: str, catalog: AssetCatalog) -> str:
    """Summarize ground-truth colony telemetry and available catalog structures for a leader."""
    planet = world.planets[planet_id]
    citizens = [
        a
        for a in world.agents.values()
        if a.role == AgentRole.CITIZEN and a.planet_id == planet_id
    ]
    avg_hunger = sum(c.hunger for c in citizens) / max(1, len(citizens))
    avg_energy = sum(c.energy for c in citizens) / max(1, len(citizens))
    avg_social = sum(c.social for c in citizens) / max(1, len(citizens))
    avg_approval = sum(c.approval for c in citizens) / max(1, len(citizens))
    existing_ids = [b.catalog_id for b in planet.buildings]
    unclaimed_moons = [
        f"{m.id} ({m.name}: {m.resource_type}, richness={m.resource_richness})"
        for m in world.moons.values()
        if m.claimed_by_planet_id is None
    ]
    active_treaties = [
        f"{t.kind} ({t.proposer_planet_id} <-> {t.target_planet_id})"
        for t in world.treaties
        if t.status == "active" and planet_id in (t.proposer_planet_id, t.target_planet_id)
    ]
    journal = world.lab_journals.get(planet_id, "").strip()

    lines = [
        f"=== Colony Briefing: {planet.name} (Day {world.day}, {int(world.hour):02d}:00) ===",
        f"Biome: {planet.biome}",
        (
            f"Economy: treasury={planet.treasury:.1f}cr, tax_rate={planet.tax_rate:.2f}, "
            f"base_wage={planet.base_wage:.1f}cr/h, food_stock={planet.food_stock}, "
            f"ore_stock={planet.ore_stock}, energy_stock={planet.energy_stock}"
        ),
        (
            f"Colonists ({len(citizens)}, scale 0-100 where 100=best/full, 0=critical/starving): "
            f"avg_hunger={avg_hunger:.1f}, avg_energy={avg_energy:.1f}, "
            f"avg_social={avg_social:.1f}, avg_approval={avg_approval:.1f}"
        ),
        f"Current Structures: {', '.join(existing_ids) or 'none'}",
        f"Unclaimed Moons: {', '.join(unclaimed_moons) or 'none'}",
        f"Active Treaties: {', '.join(active_treaties) or 'none'}",
    ]
    if journal:
        lines.append(f"Persistent Strategy Journal:\n{journal}")
    lines.extend(["", catalog.format_for_leader_prompt()])
    return "\n".join(lines)


def build_leader_prompt(
    leader: Agent,
    observation: str,
    memories: list[str],
    validation_errors: list[str],
) -> str:
    """Assemble final user prompt including retrieved episodic memories and retry feedback."""
    parts = [
        f"You are {leader.name}, embodied planetary leader living inside this colony.",
        observation,
    ]
    if memories:
        parts.append("\nRecent Relevant Memories:\n" + "\n".join(f"- {m}" for m in memories))
    if validation_errors:
        parts.append(
            "\nPREVIOUS PROPOSAL REJECTED — FIX THESE ERRORS:\n"
            + "\n".join(f"- {err}" for err in validation_errors)
        )
    parts.append(
        "\nReturn a valid LeaderDecision JSON choosing at most one build_order "
        "you can afford from the catalog above. Keep private_reasoning concise "
        "(2-3 sentences max) and public_speech to 1-2 sentences."
    )
    return "\n".join(parts)
