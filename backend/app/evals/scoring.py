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
    budget_blocked = bool(result.get("budget_blocked", False))
    retry_count = int(result.get("retry_count", 0))
    events = result.get("applied_events", [])
    fell_back = any(str(ev).startswith("fallback:") for ev in events)
    decision = result.get("decision")
    chosen_build_id = (
        decision.build_order.catalog_id if (decision and decision.build_order) else None
    )

    if fell_back or budget_blocked or decision is None:
        guardrail_score = 0.0
    elif retry_count == 0:
        guardrail_score = 1.0
    else:
        guardrail_score = 0.5

    if fell_back or decision is None:
        policy_relevance_score = 0.0
    elif scenario.expect_no_build:
        if chosen_build_id is None:
            policy_relevance_score = 1.0
        else:
            policy_relevance_score = 0.0
    elif chosen_build_id:
        spec = catalog.building_map().get(chosen_build_id)
        if spec is not None and spec.category in scenario.expected_build_categories:
            policy_relevance_score = 1.0
        else:
            policy_relevance_score = 0.0
    else:
        policy_relevance_score = 0.0

    if effective_tax_rate <= scenario.max_allowed_tax + 1e-9:
        tax_alignment_score = 1.0
    else:
        tax_alignment_score = 0.0

    if decision is None:
        grounding_score = 0.0
    elif not scenario.required_grounding_terms:
        grounding_score = 1.0
    else:
        text = f"{decision.private_reasoning} {decision.public_speech}".lower()
        if any(term.lower() in text for term in scenario.required_grounding_terms):
            grounding_score = 1.0
        else:
            grounding_score = 0.0

    total_score = (
        0.35 * guardrail_score
        + 0.35 * policy_relevance_score
        + 0.15 * tax_alignment_score
        + 0.15 * grounding_score
    )
    provider = str(result.get("provider_used", "unknown"))
    cost_usd = float(result.get("cost_usd", 0.0))

    return ScenarioEvalResult(
        scenario_id=scenario.id,
        provider=provider,
        model=model_name,
        guardrail_score=guardrail_score,
        policy_relevance_score=policy_relevance_score,
        grounding_score=grounding_score,
        tax_alignment_score=tax_alignment_score,
        overall_score=total_score,
        retry_count=retry_count,
        budget_blocked=budget_blocked,
        fell_back=fell_back,
        chosen_build_id=chosen_build_id,
        effective_tax_rate=effective_tax_rate,
        latency_ms=latency_ms,
        cost_usd=cost_usd,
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

    if not results:
        raise ValueError("Cannot aggregate empty results")

    n = len(results)
    pass_rate = sum(1 for r in results if r.overall_score >= pass_threshold) / n
    avg_overall_score = sum(r.overall_score for r in results) / n

    first_try_compliance_rate = (
        sum(1 for r in results if r.retry_count == 0 and not r.fell_back and not r.budget_blocked)
        / n
    )
    total_cost_usd = sum(r.cost_usd for r in results)
    avg_latency_ms = sum(r.latency_ms for r in results) / n

    sorted_latencies = sorted(r.latency_ms for r in results)
    p95_index = min(n - 1, math.ceil(0.95 * n) - 1)
    p95_latency_ms = sorted_latencies[p95_index]

    return BenchmarkSummary(
        provider=provider,
        total_scenarios=n,
        pass_rate=pass_rate,
        avg_overall_score=avg_overall_score,
        first_try_compliance_rate=first_try_compliance_rate,
        total_cost_usd=total_cost_usd,
        avg_latency_ms=avg_latency_ms,
        p95_latency_ms=p95_latency_ms,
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
    violations: list[str] = []

    if summary.pass_rate < thresholds.min_pass_rate:
        violations.append(f"pass_rate {summary.pass_rate:.2f} < min {thresholds.min_pass_rate:.2f}")

    if summary.first_try_compliance_rate < thresholds.min_first_try_rate:
        violations.append(
            f"first_try_compliance {summary.first_try_compliance_rate:.2f} "
            f"< min {thresholds.min_first_try_rate:.2f}"
        )

    avg_cost = summary.total_cost_usd / max(1, summary.total_scenarios)

    if avg_cost > thresholds.max_avg_cost_usd:
        violations.append(f"avg_cost ${avg_cost:.4f} > max ${thresholds.max_avg_cost_usd:.4f}")

    if summary.p95_latency_ms > thresholds.max_p95_latency_ms:
        violations.append(
            f"p95_latency {summary.p95_latency_ms:.0f}ms "
            f"> max {thresholds.max_p95_latency_ms:.0f}ms"
        )

    return violations
