"""Milestone 1 Guided Task Specs — run with: pytest -m guided_task -v

These tests start red (NotImplementedError) by design!
Implement Tasks 1, 2, and 3 in docs/MILESTONE_1_GUIDE.md to make them all green.
"""

from datetime import UTC, datetime, timedelta

import pytest

from app.ai.governor import BudgetGovernor
from app.db.memory import cosine_similarity, rank_memories
from app.engine.world import WorldEngine
from app.schemas import CognitiveMode, MemoryRecord, ProviderName, SpendEntry


@pytest.mark.guided_task
def test_task1_needs_decay_wages_taxes_and_clock() -> None:
    engine = WorldEngine()
    planet = engine.state.planets["planet_claude"]
    start_treasury = planet.treasury
    citizen = engine.state.agents["planet_claude_cit_1"]
    start_hunger = citizen.hunger
    start_credits = citizen.credits

    engine.tick_needs_and_economy(dt_hours=2.0)

    # Needs decayed properly
    assert citizen.hunger == pytest.approx(start_hunger - 8.0)
    # Wages paid minus tax; treasury received tax from all 6 citizens on planet_claude
    expected_net = (planet.base_wage * 2.0) * (1.0 - planet.tax_rate)
    expected_tax_total = 6 * (planet.base_wage * 2.0) * planet.tax_rate
    assert citizen.credits == pytest.approx(start_credits + expected_net)
    assert planet.treasury == pytest.approx(start_treasury + expected_tax_total)
    # Clock advanced
    assert engine.state.hour == pytest.approx(10.0)
    assert engine.state.day == 1


@pytest.mark.guided_task
def test_task1_hungry_citizen_buys_food_and_day_wraps() -> None:
    engine = WorldEngine()
    planet = engine.state.planets["planet_claude"]
    start_food = planet.food_stock
    citizen = engine.state.agents["planet_claude_cit_1"]
    citizen.hunger = 25.0
    citizen.credits = 50.0
    engine.state.hour = 23.0

    engine.tick_needs_and_economy(dt_hours=2.0)

    assert planet.food_stock == start_food - 1
    assert citizen.hunger > 50.0
    assert engine.state.day == 2
    assert engine.state.hour == pytest.approx(1.0)


@pytest.mark.guided_task
def test_task2_cosine_similarity_edge_cases() -> None:
    assert cosine_similarity([1.0, 0.0], [1.0, 0.0]) == pytest.approx(1.0)
    assert cosine_similarity([1.0, -1.0], [1.0, -1.0]) == pytest.approx(1.0)
    assert cosine_similarity([2.0, 2.0], [-2.0, -2.0]) == pytest.approx(-1.0)
    assert cosine_similarity([1.0, 0.0], [0.0, 1.0]) == pytest.approx(0.0)
    assert cosine_similarity([0.0, 0.0], [1.0, 2.0]) == pytest.approx(0.0)
    with pytest.raises(ValueError):
        cosine_similarity([1.0, 0.0], [1.0, 0.0, 0.0])


@pytest.mark.guided_task
def test_task2_hybrid_memory_ranking_filters_and_orders() -> None:
    memories = [
        MemoryRecord(
            id=1,
            agent_id="planet_claude_cit_1",
            planet_id="planet_claude",
            day=1,
            importance=3,
            content="Saw a bright meteor near Selene moon.",
            embedding=[0.0, 1.0, 0.0],
        ),
        MemoryRecord(
            id=2,
            agent_id="planet_claude_cit_1",
            planet_id="planet_claude",
            day=5,
            importance=9,
            content="Food shortage at the hydroponics dome raised bread prices.",
            embedding=[0.95, 0.1, 0.0],
        ),
        MemoryRecord(
            id=3,
            agent_id="planet_gemini_cit_1",  # Different agent — must be excluded!
            planet_id="planet_gemini",
            day=5,
            importance=10,
            content="Food shortage crisis!",
            embedding=[1.0, 0.0, 0.0],
        ),
    ]

    ranked = rank_memories(
        memories,
        agent_id="planet_claude_cit_1",
        query_text="food shortage bread prices",
        query_embedding=[1.0, 0.0, 0.0],
        current_day=5,
        limit=2,
    )

    assert len(ranked) == 2
    assert ranked[0].memory.id == 2
    assert ranked[0].score > ranked[1].score
    assert all(item.memory.agent_id == "planet_claude_cit_1" for item in ranked)


@pytest.mark.guided_task
def test_task3_budget_governor_modes_and_caps() -> None:
    now = datetime(2026, 12, 24, 15, 0, tzinfo=UTC)
    gov = BudgetGovernor(
        global_daily_cap_usd=1.00,
        hourly_burst_cap_usd=0.40,
        provider_caps={
            ProviderName.GEMINI: 0.50,
            ProviderName.ANTHROPIC: 0.30,
            ProviderName.OPENAI: 0.30,
            ProviderName.MOCK: float("inf"),
        },
    )

    assert gov.current_mode(now) == CognitiveMode.ACTIVE
    assert gov.can_spend(ProviderName.ANTHROPIC, 0.20, now) is True

    # Spend $0.25 on Anthropic 2 hours ago, plus $0.55 on Gemini across earlier hours
    gov.record_usage(
        SpendEntry(
            timestamp=now - timedelta(hours=2),
            provider=ProviderName.ANTHROPIC,
            model="claude",
            cost_usd=0.25,
        )
    )
    gov.record_usage(
        SpendEntry(
            timestamp=now - timedelta(hours=2),
            provider=ProviderName.GEMINI,
            model="gemini",
            cost_usd=0.50,
        )
    )

    # Total daily spend = 0.75 -> THROTTLED
    assert gov.current_mode(now) == CognitiveMode.THROTTLED
    # Anthropic has only $0.05 left under its $0.30 provider cap
    assert gov.can_spend(ProviderName.ANTHROPIC, 0.06, now) is False
    assert gov.can_spend(ProviderName.ANTHROPIC, 0.04, now) is True

    # Hit $1.00 daily cap -> FROZEN_COGNITION
    gov.record_usage(
        SpendEntry(
            timestamp=now - timedelta(minutes=10),
            provider=ProviderName.OPENAI,
            model="gpt",
            cost_usd=0.25,
        )
    )
    assert gov.current_mode(now) == CognitiveMode.FROZEN_COGNITION
    assert gov.can_spend(ProviderName.OPENAI, 0.01, now) is False

    # Hibernation overrides everything
    gov.hibernating = True
    assert gov.current_mode(now) == CognitiveMode.HIBERNATING
    assert gov.can_spend(ProviderName.MOCK, 0.0, now) is False
