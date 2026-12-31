"""Async eval harness executing golden crisis scenarios through LeaderTurnRunner."""

import time

from app.ai.governor import BudgetGovernor
from app.ai.leader_graph import LeaderTurnRunner
from app.ai.providers import LeaderLLMProvider
from app.engine.catalog import AssetCatalog, load_catalog
from app.evals.scenarios import build_golden_scenarios
from app.evals.schemas import (
    BenchmarkSummary,
    CrisisScenario,
    RegressionThresholds,
    ScenarioEvalResult,
)
from app.evals.scoring import (
    aggregate_benchmark,
    check_regression_gate,
    score_scenario_outcome,
)


async def run_crisis_benchmark(
    *,
    provider: LeaderLLMProvider,
    planet_id: str = "planet_gemini",
    provider_label: str = "mock",
    model_name: str = "mock-leader-v1",
    scenarios: list[CrisisScenario] | None = None,
    catalog: AssetCatalog | None = None,
    governor: BudgetGovernor | None = None,
    thresholds: RegressionThresholds | None = None,
) -> tuple[list[ScenarioEvalResult], BenchmarkSummary, list[str]]:
    """Run all golden scenarios and return (per_scenario_results, summary, gate_violations)."""
    cat = catalog or load_catalog()
    gov = governor or BudgetGovernor()
    suite = scenarios or build_golden_scenarios(planet_id=planet_id)
    results: list[ScenarioEvalResult] = []

    for scenario in suite:
        # Deep-copy scenario world so runs never pollute each other
        world_copy = scenario.world_state.model_copy(deep=True)
        runner = LeaderTurnRunner(
            world=world_copy,
            catalog=cat,
            governor=gov,
            provider=provider,
        )
        t0 = time.perf_counter()
        turn_state = await runner.run_turn(scenario.planet_id)
        latency_ms = (time.perf_counter() - t0) * 1000.0

        effective_tax = world_copy.planets[scenario.planet_id].tax_rate
        scored = score_scenario_outcome(
            scenario=scenario,
            result=turn_state,
            catalog=cat,
            effective_tax_rate=effective_tax,
            latency_ms=latency_ms,
            model_name=model_name,
        )
        results.append(scored)

    summary = aggregate_benchmark(provider=provider_label, results=results)
    violations = check_regression_gate(summary, thresholds or RegressionThresholds())
    return results, summary, violations


def format_markdown_report(
    results: list[ScenarioEvalResult],
    summary: BenchmarkSummary,
    violations: list[str],
) -> str:
    """Render a clean Markdown benchmark report suitable for README or CI logs."""
    lines = [
        f"## AI Nations 3D — Crisis Eval Report (`{summary.provider}`)",
        "",
        (
            "| Scenario | Build | Tax | Retries | Guardrail | Policy | "
            "Grounding | Overall | Latency | Cost |"
        ),
        "| :--- | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for r in results:
        lines.append(
            f"| `{r.scenario_id}` | `{r.chosen_build_id or 'none'}` | "
            f"{r.effective_tax_rate:.0%} | {r.retry_count} | "
            f"{r.guardrail_score:.2f} | {r.policy_relevance_score:.2f} | "
            f"{r.grounding_score:.2f} | **{r.overall_score:.2f}** | "
            f"{r.latency_ms:.0f}ms | ${r.cost_usd:.5f} |"
        )
    lines.extend(
        [
            "",
            f"- **Pass Rate (>=0.70):** {summary.pass_rate:.0%} "
            f"({summary.total_scenarios} scenarios)",
            f"- **Avg Overall Score:** {summary.avg_overall_score:.2f}",
            f"- **First-Try Compliance:** {summary.first_try_compliance_rate:.0%}",
            f"- **Latency (avg / p95):** {summary.avg_latency_ms:.0f}ms / "
            f"{summary.p95_latency_ms:.0f}ms",
            f"- **Total Cost:** ${summary.total_cost_usd:.5f}",
            f"- **CI Regression Gate:** {'PASSED' if not violations else 'FAILED'}",
        ]
    )
    for v in violations:
        lines.append(f"  - Violation: {v}")
    return "\n".join(lines)
