"""Milestone 6 tests: Autonomous livestream scheduler, Storyteller events, and Moon expeditions."""

import random

import pytest

from app.ai.governor import BudgetGovernor
from app.ai.leader_graph import LeaderTurnRunner
from app.ai.prompts import build_leader_observation
from app.ai.providers import MockLeaderProvider
from app.engine.autonomy import (
    EXPEDITION_COST_CREDITS,
    EXPEDITION_COST_ENERGY,
    EXPEDITION_RESOURCE_BONUS,
    AutonomousScheduler,
    StorytellerEngine,
    apply_moon_expedition,
    sign_treaty,
    update_lab_journal,
)
from app.engine.catalog import load_catalog
from app.engine.world import WorldEngine
from app.schemas import EventTag


def test_milestone6_treaty_and_lab_journal_helpers() -> None:
    """Reference sanity test (already implemented): treaties & lab journals inject into prompts."""
    engine = WorldEngine()
    catalog = load_catalog()
    treaty = sign_treaty(engine.state, "planet_claude", "planet_gemini", kind="trade_pact")
    assert treaty.status == "active"
    assert engine.state.events[-1].tag == EventTag.TREATY

    update_lab_journal(engine.state, "planet_gemini", "Prioritize hydroponics before expanding.")
    obs = build_leader_observation(engine.state, "planet_gemini", catalog)
    assert "trade_pact" in obs
    assert "Prioritize hydroponics before expanding." in obs


@pytest.mark.milestone6_task
def test_task13_apply_moon_expedition_claims_moon_grants_bonus_and_validates() -> None:
    engine = WorldEngine()
    world = engine.state
    gemini = world.planets["planet_gemini"]
    claude = world.planets["planet_claude"]

    start_credits = gemini.credits if hasattr(gemini, "credits") else gemini.treasury
    start_energy = gemini.energy_stock
    start_ore = gemini.ore_stock

    # 1. Gemini claims Kestrel Ore Asteroid (rare_ore)
    evt = apply_moon_expedition(world, "planet_gemini", "moon_kestrel")
    assert evt.tag == EventTag.MOON
    assert evt.planet_id == "planet_gemini"
    assert world.moons["moon_kestrel"].claimed_by_planet_id == "planet_gemini"
    assert gemini.treasury == pytest.approx(start_credits - EXPEDITION_COST_CREDITS)
    assert gemini.energy_stock == start_energy - EXPEDITION_COST_ENERGY
    assert gemini.ore_stock == start_ore + EXPEDITION_RESOURCE_BONUS
    assert world.events[-1].id == evt.id

    # 2. Double-claiming the same moon must fail
    with pytest.raises(ValueError, match="claimed"):
        apply_moon_expedition(world, "planet_claude", "moon_kestrel")

    # 3. Claude claims Selene Ice Moon (water_ice -> food bonus)
    start_food = claude.food_stock
    evt2 = apply_moon_expedition(world, "planet_claude", "moon_selene")
    assert world.moons["moon_selene"].claimed_by_planet_id == "planet_claude"
    assert claude.food_stock == start_food + EXPEDITION_RESOURCE_BONUS
    assert evt2.tag == EventTag.MOON

    # 4. Invalid inputs and insufficient funds rejected
    with pytest.raises(ValueError):
        apply_moon_expedition(world, "planet_unknown", "moon_selene")
    with pytest.raises(ValueError):
        apply_moon_expedition(world, "planet_chatgpt", "moon_unknown")

    world.moons["moon_selene"].claimed_by_planet_id = None
    world.planets["planet_chatgpt"].treasury = 50.0
    with pytest.raises(ValueError):
        apply_moon_expedition(world, "planet_chatgpt", "moon_selene")


@pytest.mark.milestone6_task
def test_task14_storyteller_triggers_world_events_and_respects_cooldown() -> None:
    engine = WorldEngine()
    world = engine.state
    storyteller = StorytellerEngine(min_day_gap=2)

    # Day 1: 1 - 0 < 2 -> cooldown prevents firing
    world.day = 1
    assert storyteller.maybe_trigger_event(world, rng=random.Random(42)) is None

    # Day 2: fires deterministically
    world.day = 2
    evt = storyteller.maybe_trigger_event(world, rng=random.Random(42))
    assert evt is not None
    assert evt.detail in StorytellerEngine.EVENT_TYPES
    assert evt.planet_id in world.planets
    assert storyteller.last_event_day == 2
    assert world.events[-1].id == evt.id

    # Day 3: 3 - 2 < 2 -> still on cooldown
    world.day = 3
    assert storyteller.maybe_trigger_event(world, rng=random.Random(99)) is None

    # Verify all 4 event types mutate planetary/citizen state cleanly
    seen_types: set[str] = set()
    for seed in range(1, 40):
        fresh = WorldEngine().state
        fresh.day = 5
        st = StorytellerEngine(min_day_gap=2)
        before_energy = {pid: p.energy_stock for pid, p in fresh.planets.items()}
        before_ore = {pid: p.ore_stock for pid, p in fresh.planets.items()}
        before_food = {pid: p.food_stock for pid, p in fresh.planets.items()}
        before_app = {
            pid: sum(c.approval for c in fresh.agents.values() if c.planet_id == pid)
            for pid in fresh.planets
        }

        ev = st.maybe_trigger_event(fresh, rng=random.Random(seed))
        assert ev is not None and ev.planet_id is not None
        pid = ev.planet_id
        seen_types.add(ev.detail)

        if ev.detail == "solar_flare":
            assert ev.tag == EventTag.CRISIS
            assert fresh.planets[pid].energy_stock == max(0, before_energy[pid] - 25)
        elif ev.detail == "ore_meteor":
            assert ev.tag == EventTag.EVENT
            assert fresh.planets[pid].ore_stock == before_ore[pid] + 35
        elif ev.detail == "harvest_boom":
            assert ev.tag == EventTag.EVENT
            assert fresh.planets[pid].food_stock == before_food[pid] + 30
        elif ev.detail == "labor_unrest":
            assert ev.tag == EventTag.CRISIS
            after_app = sum(c.approval for c in fresh.agents.values() if c.planet_id == pid)
            assert after_app < before_app[pid]

    assert seen_types == set(StorytellerEngine.EVENT_TYPES)


@pytest.mark.milestone6_task
async def test_task15_autonomous_scheduler_runs_cycle_round_robin_and_respects_budget() -> None:
    engine = WorldEngine()
    catalog = load_catalog()
    governor = BudgetGovernor(global_daily_cap_usd=1.0, hourly_burst_cap_usd=0.5)
    runner = LeaderTurnRunner(
        world=engine.state,
        catalog=catalog,
        governor=governor,
        provider=MockLeaderProvider(),
    )
    scheduler = AutonomousScheduler(
        engine=engine,
        catalog=catalog,
        governor=governor,
        leader_runner=runner,
        storyteller=StorytellerEngine(min_day_gap=2),
        step_hours=4.0,
    )

    # First 3 cycles should round-robin across all 3 planets
    first_three: list[str] = []
    for _ in range(3):
        out = await scheduler.run_cycle()
        first_three.append(str(out["planet_id"]))
        assert out["leader_skipped"] is False
    assert first_three == ["planet_claude", "planet_chatgpt", "planet_gemini"]
    assert scheduler.cycles_completed == 3
    assert engine.state.hour == pytest.approx(20.0)

    # When hibernating/frozen, deterministic world still ticks ($0) while LLM turn is skipped safely
    governor.hibernating = True
    out_hib = await scheduler.run_cycle()
    assert out_hib["leader_skipped"] is True
    assert out_hib["provider_used"] == "skipped"
    assert out_hib["cost_usd"] == pytest.approx(0.0)
    assert scheduler.cycles_completed == 4
