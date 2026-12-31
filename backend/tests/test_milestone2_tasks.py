"""Milestone 2 Guided Task Specs — LangGraph Embodied Leader Pipeline.

Run with:
    pytest -m milestone2_task -v
"""

import pytest

from app.ai.governor import BudgetGovernor
from app.ai.leader_graph import LeaderTurnRunner, route_after_validation
from app.ai.providers import MockLeaderProvider
from app.ai.schemas import BuildOrder, LeaderDecision
from app.engine.catalog import load_catalog
from app.engine.seed import create_initial_world


@pytest.mark.milestone2_task
async def test_task4_validate_policy_catches_illegal_tax_unknown_building_and_budget() -> None:
    world = create_initial_world()
    planet = world.planets["planet_claude"]
    planet.treasury = 50.0  # too poor for a 400cr command_tower
    runner = LeaderTurnRunner(
        world=world,
        catalog=load_catalog(),
        governor=BudgetGovernor(),
        provider=MockLeaderProvider(),
    )

    # 1. Illegal tax + unknown catalog_id + nonexistent moon
    bad_decision = LeaderDecision(
        private_reasoning="Testing guardrails.",
        new_tax_rate=0.85,
        build_order=BuildOrder(catalog_id="death_star", reason="nope"),
        public_speech="Hello.",
        target_moon_id="moon_fake",
    )
    out = await runner.validate_policy_node(
        {"planet_id": "planet_claude", "decision": bad_decision, "retry_count": 0}
    )
    assert len(out["validation_errors"]) == 3
    assert out["retry_count"] == 1

    # 2. Real building, but planet cannot afford its credits cost
    unaffordable = LeaderDecision(
        private_reasoning="Trying to overspend.",
        new_tax_rate=0.20,
        build_order=BuildOrder(catalog_id="command_tower", reason="expensive"),
        public_speech="Expanding.",
    )
    out2 = await runner.validate_policy_node(
        {"planet_id": "planet_claude", "decision": unaffordable, "retry_count": 0}
    )
    assert len(out2["validation_errors"]) >= 1
    assert out2["retry_count"] == 1


@pytest.mark.milestone2_task
def test_task5_route_after_validation_transitions() -> None:
    assert route_after_validation({"validation_errors": [], "retry_count": 0}) == "apply"
    assert route_after_validation({"validation_errors": ["bad tax"], "retry_count": 1}) == "retry"
    assert (
        route_after_validation({"validation_errors": ["bad tax"], "retry_count": 2}) == "fallback"
    )
    assert (
        route_after_validation({"budget_blocked": True, "validation_errors": [], "retry_count": 0})
        == "fallback"
    )


@pytest.mark.milestone2_task
async def test_task5_and_6_langgraph_retries_then_applies_planned_blueprint() -> None:
    world = create_initial_world()
    planet = world.planets["planet_claude"]
    start_treasury = planet.treasury
    start_ore = planet.ore_stock
    start_energy = planet.energy_stock
    start_buildings = len(planet.buildings)

    # First attempt emits illegal tax + hallucinated building; second attempt succeeds!
    provider = MockLeaderProvider(invalid_attempts=1)
    runner = LeaderTurnRunner(
        world=world,
        catalog=load_catalog(),
        governor=BudgetGovernor(),
        provider=provider,
    )

    result = await runner.run_turn("planet_claude")

    assert provider.call_count == 2
    assert result["retry_count"] == 1
    assert result["validation_errors"] == []
    assert planet.tax_rate == pytest.approx(0.14)
    assert world.agents["leader_claude"].last_speech != ""

    # hydro_silo costs 160cr, 15 ore, 8 energy
    assert planet.treasury == pytest.approx(start_treasury - 160)
    assert planet.ore_stock == start_ore - 15
    assert planet.energy_stock == start_energy - 8
    assert len(planet.buildings) == start_buildings + 1
    newest = planet.buildings[-1]
    assert newest.catalog_id == "hydro_silo"
    assert newest.status == "planned"


@pytest.mark.milestone2_task
async def test_task5_langgraph_exits_via_fallback_after_max_retries() -> None:
    world = create_initial_world()
    planet = world.planets["planet_claude"]
    start_treasury = planet.treasury
    start_buildings = len(planet.buildings)

    # Always invalid -> must retry up to MAX_LEADER_RETRIES=2 then exit via fallback safely
    provider = MockLeaderProvider(invalid_attempts=5)
    runner = LeaderTurnRunner(
        world=world,
        catalog=load_catalog(),
        governor=BudgetGovernor(),
        provider=provider,
    )

    result = await runner.run_turn("planet_claude")

    assert provider.call_count == 2
    assert result["retry_count"] == 2
    assert any("fallback:" in ev for ev in result["applied_events"])
    assert planet.treasury == pytest.approx(start_treasury)
    assert len(planet.buildings) == start_buildings


@pytest.mark.milestone2_task
async def test_task6_frozen_budget_blocks_llm_call_safely() -> None:
    world = create_initial_world()
    gov = BudgetGovernor(global_daily_cap_usd=0.0)  # completely frozen
    provider = MockLeaderProvider()
    runner = LeaderTurnRunner(
        world=world,
        catalog=load_catalog(),
        governor=gov,
        provider=provider,
    )

    result = await runner.run_turn("planet_claude")

    assert provider.call_count == 0
    assert result["budget_blocked"] is True
    assert any("budget_cap_reached" in ev for ev in result["applied_events"])
