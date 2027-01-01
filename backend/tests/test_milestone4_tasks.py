"""Milestone 4 Guided Task Specs — Custom `ai-nations-mcp` Server.

Run with:
    pytest -m milestone4_task -v
"""

import pytest

from app.ai.governor import BudgetGovernor
from app.ai.providers import MockLeaderProvider
from app.mcp_server import NationsMCPContext, create_mcp_server


def test_mcp_server_registers_tools_and_reference_planet_report() -> None:
    ctx = NationsMCPContext()
    mcp = create_mcp_server(ctx)
    assert mcp.name == "ai-nations-mcp"

    report = ctx.get_planet_report("planet_claude")
    assert report["planet_id"] == "planet_claude"
    assert report["citizen_count"] == 6
    assert "avg_social" in report

    with pytest.raises(ValueError):
        ctx.get_planet_report("planet_does_not_exist")


@pytest.mark.milestone4_task
def test_task10_search_agent_memories_ranks_and_validates() -> None:
    ctx = NationsMCPContext()
    hits = ctx.search_agent_memories("planet_claude_cit_1", "food dust storm prices", limit=2)
    assert len(hits) == 2
    assert hits[0]["id"] == 1
    assert hits[0]["score"] >= hits[1]["score"]
    assert "content" in hits[0] and "lexical" in hits[0]

    with pytest.raises(ValueError):
        ctx.search_agent_memories("unknown_agent", "food")
    with pytest.raises(ValueError):
        ctx.search_agent_memories("planet_claude_cit_1", "food", limit=0)


@pytest.mark.milestone4_task
def test_task11_inject_crisis_mutates_planet_and_rejects_invalid_inputs() -> None:
    ctx = NationsMCPContext()

    famine = ctx.inject_crisis("planet_claude", "famine")
    assert famine["crisis_type"] == "famine"
    assert famine["report"]["food_stock"] == 4
    assert famine["report"]["avg_hunger"] == pytest.approx(22.0)
    assert famine["report"]["avg_approval"] == pytest.approx(38.0)

    blackout = ctx.inject_crisis("planet_gemini", "blackout")
    assert blackout["report"]["energy_stock"] == 5

    revolt = ctx.inject_crisis("planet_chatgpt", "revolt")
    assert revolt["report"]["tax_rate"] == pytest.approx(0.35)
    assert revolt["report"]["avg_social"] == pytest.approx(20.0)
    assert revolt["report"]["avg_approval"] == pytest.approx(24.0)

    start_treasury = ctx.engine.state.planets["planet_claude"].treasury
    start_ore = ctx.engine.state.planets["planet_claude"].ore_stock
    windfall = ctx.inject_crisis("planet_claude", "windfall")
    assert windfall["report"]["treasury"] == pytest.approx(start_treasury + 500.0)
    assert windfall["report"]["ore_stock"] == start_ore + 40

    with pytest.raises(ValueError):
        ctx.inject_crisis("planet_claude", "alien_disco")
    with pytest.raises(ValueError):
        ctx.inject_crisis("planet_fake", "famine")


@pytest.mark.milestone4_task
async def test_task12_trigger_leader_turn_runs_langgraph_and_respects_budget() -> None:
    ctx = NationsMCPContext(provider=MockLeaderProvider())
    out = await ctx.trigger_leader_turn("planet_claude")

    assert out["planet_id"] == "planet_claude"
    assert out["budget_blocked"] is False
    assert out["retry_count"] == 0
    assert out["decision"] is not None
    assert out["decision"]["build_order"]["catalog_id"] == "hydro_silo"
    assert len(out["applied_events"]) >= 2

    with pytest.raises(ValueError):
        await ctx.trigger_leader_turn("planet_unknown")

    frozen_ctx = NationsMCPContext(
        governor=BudgetGovernor(global_daily_cap_usd=0.0),
        provider=MockLeaderProvider(),
    )
    frozen_out = await frozen_ctx.trigger_leader_turn("planet_claude")
    assert frozen_out["budget_blocked"] is True
    assert frozen_out["decision"] is None
