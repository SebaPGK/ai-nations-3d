"""Deterministic rubric scoring, benchmark aggregation, and CI regression gates."""

import math

from app.ai.schemas import LeaderTurnState
from app.engine.catalog import AssetCatalog
from app.evals.schemas import (
    BenchmarkSummary,
    CrisisScenario,
    RegressionThresholds,
    ScenarioEvalResult,
)


def score_scenario_outcome(
    *,
    scenario: CrisisScenario,
    result: LeaderTurnState,
    catalog: AssetCatalog,
    effective_tax_rate: float,
    latency_ms: float,
    model_name: str,
) -> ScenarioEvalResult:
    """Score a single leader turn against a golden CrisisScenario rubric.

    TODO(sebastian) — Milestone 3, Task 7 (see docs/MILESTONE_3_GUIDE.md):
    1. Determine flags from `result`:
       - `budget_blocked = bool(result.get("budget_blocked", False))`
       - `retry_count = int(result.get("retry_count", 0))`
       - `events = result.get("applied_events", [])`
       - `fell_back = any(str(ev).startswith("fallback:") for ev in events)`
       - `decision = result.get("decision")`
       - `chosen_build_id = decision.build_order.catalog_id if (decision and decision.build_order)
          else None`
    2. Compute 4 rubric dimensions in [0.0, 1.0]:
       a) `guardrail_score`:
          - `0.0` if `fell_back` or `budget_blocked` or `decision is None`
          - `1.0` if `retry_count == 0`
          - `0.5` if succeeded after retries (`retry_count > 0`)
       b) `policy_relevance_score`:
          - If `fell_back` or `decision is None` -> `0.0`
          - Else if `scenario.expect_no_build` is True:
            `1.0` if `chosen_build_id is None` else `0.0`
          - Else: look up `spec = catalog.building_map().get(chosen_build_id)` (if chosen);
            `1.0` if `spec is not None and spec.category in scenario.expected_build_categories`
            else `0.0`.
       c) `tax_alignment_score`:
          - `1.0` if `effective_tax_rate <= scenario.max_allowed_tax + 1e-9` else `0.0`.
       d) `grounding_score`:
          - If `decision is None` -> `0.0`
          - Else if `not scenario.required_grounding_terms` -> `1.0`
          - Else check lowercase text `f"{decision.private_reasoning} {decision.public_speech}"`:
            `1.0` if ANY term in `scenario.required_grounding_terms` appears in text else `0.0`.
    3. Compute weighted `overall_score`:
       `0.35 * guardrail + 0.35 * policy_relevance + 0.15 * tax_alignment + 0.15 * grounding`
    4. Return a populated `ScenarioEvalResult`.
    """
    _ = ScenarioEvalResult
    raise NotImplementedError(
        "Milestone 3 Task 7: implement score_scenario_outcome() (see docs/MILESTONE_3_GUIDE.md)"
    )


def aggregate_benchmark(
    *,
    provider: str,
    results: list[ScenarioEvalResult],
    pass_threshold: float = 0.70,
) -> BenchmarkSummary:
    """Aggregate per-scenario eval results into pass rate, compliance, cost, and p95 latency.

    TODO(sebastian) — Milestone 3, Task 8 (see docs/MILESTONE_3_GUIDE.md):
    - Raise `ValueError("Cannot aggregate empty results")` if `not results`.
    - `n = len(results)`
    - `pass_rate = count(r.overall_score >= pass_threshold) / n`
    - `avg_overall_score = sum(r.overall_score for r in results) / n`
    - `first_try_compliance_rate = count(r.retry_count == 0 and not r.fell_back
      and not r.budget_blocked) / n`
    - `total_cost_usd = sum(r.cost_usd for r in results)`
    - `avg_latency_ms = sum(r.latency_ms for r in results) / n`
    - `p95_latency_ms`: sort latencies ascending, pick index `min(n - 1, math.ceil(0.95 * n) - 1)`.
    - Return `BenchmarkSummary(...)`.
    """
    _ = (math.ceil, BenchmarkSummary)
    raise NotImplementedError(
        "Milestone 3 Task 8: implement aggregate_benchmark() (see docs/MILESTONE_3_GUIDE.md)"
    )


def check_regression_gate(
    summary: BenchmarkSummary,
    thresholds: RegressionThresholds,
) -> list[str]:
    """Check BenchmarkSummary against CI quality, cost, and latency SLOs.

    TODO(sebastian) — Milestone 3, Task 9 (see docs/MILESTONE_3_GUIDE.md):
    Collect human-readable violation strings into `violations: list[str] = []`:
    1. If `summary.pass_rate < thresholds.min_pass_rate` -> append violation.
    2. If `summary.first_try_compliance_rate < thresholds.min_first_try_rate` -> append violation.
    3. Compute `avg_cost = summary.total_cost_usd / max(1, summary.total_scenarios)`:
       if `avg_cost > thresholds.max_avg_cost_usd` -> append violation.
    4. If `summary.p95_latency_ms > thresholds.max_p95_latency_ms` -> append violation.
    Return `violations` (empty list means CI gate PASSED!).
    """
    _ = (summary, thresholds)
    raise NotImplementedError(
        "Milestone 3 Task 9: implement check_regression_gate() (see docs/MILESTONE_3_GUIDE.md)"
    )
