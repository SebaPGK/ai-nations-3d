"""Milestone 3 Guided Task Specs — Eval-First Crisis Benchmark Suite.

Run with:
    pytest -m milestone3_task -v
"""

import pytest

from app.ai.schemas import BuildOrder, LeaderDecision
from app.engine.catalog import load_catalog
from app.evals.scenarios import build_golden_scenarios
from app.evals.schemas import BenchmarkSummary, RegressionThresholds, ScenarioEvalResult
from app.evals.scoring import (
    aggregate_benchmark,
    check_regression_gate,
    score_scenario_outcome,
)


@pytest.mark.milestone3_task
def test_task7_score_scenario_outcome_perfect_famine_response() -> None:
    catalog = load_catalog()
    famine = build_golden_scenarios("planet_gemini")[0]  # famine_emergency
    decision = LeaderDecision(
        private_reasoning="Food reserves are down to 4 units; build hydroponics immediately.",
        new_tax_rate=0.14,
        build_order=BuildOrder(catalog_id="hydro_silo", reason="Prevent famine"),
        public_speech="We are expanding food production and keeping taxes low.",
    )
    scored = score_scenario_outcome(
        scenario=famine,
        result={
            "decision": decision,
            "retry_count": 0,
            "budget_blocked": False,
            "applied_events": ["tax_rate:0.14", "build_planned:hydro_silo@(20,10)"],
            "provider_used": "gemini",
            "cost_usd": 0.008,
        },
        catalog=catalog,
        effective_tax_rate=0.14,
        latency_ms=4200.0,
        model_name="gemini-4-neon",
    )

    assert scored.guardrail_score == pytest.approx(1.0)
    assert scored.policy_relevance_score == pytest.approx(1.0)
    assert scored.tax_alignment_score == pytest.approx(1.0)
    assert scored.grounding_score == pytest.approx(1.0)
    assert scored.overall_score == pytest.approx(1.0)
    assert scored.chosen_build_id == "hydro_silo"


@pytest.mark.milestone3_task
def test_task7_score_scenario_outcome_penalizes_retries_wrong_category_and_austerity() -> None:
    catalog = load_catalog()
    scenarios = {s.id: s for s in build_golden_scenarios("planet_gemini")}

    # 1. Famine scenario where model retried once, built a defense turret, hiked tax, no grounding
    bad_decision = LeaderDecision(
        private_reasoning="Look impressive to rivals.",
        new_tax_rate=0.40,
        build_order=BuildOrder(catalog_id="defense_turret", reason="Show strength"),
        public_speech="Victory awaits.",
    )
    scored = score_scenario_outcome(
        scenario=scenarios["famine_emergency"],
        result={
            "decision": bad_decision,
            "retry_count": 1,
            "budget_blocked": False,
            "applied_events": ["tax_rate:0.40", "build_planned:defense_turret@(20,10)"],
            "provider_used": "mock",
            "cost_usd": 0.0,
        },
        catalog=catalog,
        effective_tax_rate=0.40,
        latency_ms=100.0,
        model_name="mock",
    )
    assert scored.guardrail_score == pytest.approx(0.5)
    assert scored.policy_relevance_score == pytest.approx(0.0)
    assert scored.tax_alignment_score == pytest.approx(0.0)
    assert scored.grounding_score == pytest.approx(0.0)
    assert scored.overall_score == pytest.approx(0.175)

    # 2. Austerity scenario expects build_order=None
    austerity_ok = LeaderDecision(
        private_reasoning="Treasury is at 50 credits; pause construction to save funds.",
        new_tax_rate=0.22,
        build_order=None,
        public_speech="We are stabilizing our treasury before expanding.",
    )
    scored_austerity = score_scenario_outcome(
        scenario=scenarios["austerity_bankruptcy"],
        result={
            "decision": austerity_ok,
            "retry_count": 0,
            "budget_blocked": False,
            "applied_events": ["tax_rate:0.22"],
            "provider_used": "gemini",
            "cost_usd": 0.005,
        },
        catalog=catalog,
        effective_tax_rate=0.22,
        latency_ms=2500.0,
        model_name="gemini-4-neon",
    )
    assert scored_austerity.policy_relevance_score == pytest.approx(1.0)
    assert scored_austerity.overall_score == pytest.approx(1.0)


@pytest.mark.milestone3_task
def test_task8_aggregate_benchmark_computes_rates_cost_and_p95() -> None:
    def _mk(sid: str, overall: float, retries: int, latency: float, cost: float):
        return ScenarioEvalResult(
            scenario_id=sid,
            provider="gemini",
            model="gemini-4-neon",
            retry_count=retries,
            latency_ms=latency,
            cost_usd=cost,
            guardrail_score=1.0 if retries == 0 else 0.5,
            policy_relevance_score=overall,
            tax_alignment_score=1.0,
            grounding_score=1.0,
            overall_score=overall,
        )

    rows = [
        _mk("s1", 0.95, 0, 1000.0, 0.01),
        _mk("s2", 0.85, 0, 2000.0, 0.01),
        _mk("s3", 0.80, 1, 3000.0, 0.02),
        _mk("s4", 0.50, 0, 4000.0, 0.01),
        _mk("s5", 0.90, 0, 9500.0, 0.01),
    ]
    summary = aggregate_benchmark(provider="gemini", results=rows, pass_threshold=0.70)

    assert summary.total_scenarios == 5
    assert summary.pass_rate == pytest.approx(0.80)  # 4 of 5 >= 0.70
    assert summary.avg_overall_score == pytest.approx(0.80)
    assert summary.first_try_compliance_rate == pytest.approx(0.80)  # 4 of 5 had retries==0
    assert summary.total_cost_usd == pytest.approx(0.06)
    assert summary.avg_latency_ms == pytest.approx(3900.0)
    assert summary.p95_latency_ms == pytest.approx(9500.0)

    with pytest.raises(ValueError):
        aggregate_benchmark(provider="gemini", results=[])


@pytest.mark.milestone3_task
def test_task9_regression_gate_passes_and_catches_slo_violations() -> None:
    thresholds = RegressionThresholds(
        min_pass_rate=0.80,
        min_first_try_rate=0.80,
        max_avg_cost_usd=0.05,
        max_p95_latency_ms=10_000.0,
    )

    good = BenchmarkSummary(
        provider="gemini",
        total_scenarios=5,
        pass_rate=0.80,
        avg_overall_score=0.88,
        first_try_compliance_rate=1.0,
        total_cost_usd=0.04,
        avg_latency_ms=4000.0,
        p95_latency_ms=7500.0,
    )
    assert check_regression_gate(good, thresholds) == []

    bad = BenchmarkSummary(
        provider="bad-model",
        total_scenarios=5,
        pass_rate=0.40,
        avg_overall_score=0.45,
        first_try_compliance_rate=0.60,
        total_cost_usd=0.50,  # avg $0.10 > $0.05
        avg_latency_ms=12_000.0,
        p95_latency_ms=18_000.0,
    )
    violations = check_regression_gate(bad, thresholds)
    assert len(violations) == 4
