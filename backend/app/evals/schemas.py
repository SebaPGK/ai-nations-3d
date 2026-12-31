"""Pydantic schemas for golden crisis scenarios, per-scenario scores, and benchmark summaries."""

from pydantic import BaseModel, Field

from app.schemas import WorldState


class CrisisScenario(BaseModel):
    """A reproducible colony crisis fixture with objective rubric criteria."""

    id: str
    title: str
    description: str
    planet_id: str
    world_state: WorldState
    expected_build_categories: list[str] = Field(default_factory=list)
    expect_no_build: bool = False
    max_allowed_tax: float = Field(default=0.60, ge=0.0, le=0.60)
    required_grounding_terms: list[str] = Field(default_factory=list)


class ScenarioEvalResult(BaseModel):
    """Multi-dimensional eval score for one model on one golden crisis scenario."""

    scenario_id: str
    provider: str
    model: str
    retry_count: int = 0
    budget_blocked: bool = False
    fell_back: bool = False
    chosen_build_id: str | None = None
    effective_tax_rate: float = 0.0
    latency_ms: float = 0.0
    cost_usd: float = 0.0

    guardrail_score: float = Field(ge=0.0, le=1.0)
    policy_relevance_score: float = Field(ge=0.0, le=1.0)
    tax_alignment_score: float = Field(ge=0.0, le=1.0)
    grounding_score: float = Field(ge=0.0, le=1.0)
    overall_score: float = Field(ge=0.0, le=1.0)


class BenchmarkSummary(BaseModel):
    """Aggregated eval metrics across all scenarios for a provider/model."""

    provider: str
    total_scenarios: int
    pass_rate: float = Field(ge=0.0, le=1.0)
    avg_overall_score: float = Field(ge=0.0, le=1.0)
    first_try_compliance_rate: float = Field(ge=0.0, le=1.0)
    total_cost_usd: float = Field(ge=0.0)
    avg_latency_ms: float = Field(ge=0.0)
    p95_latency_ms: float = Field(ge=0.0)


class RegressionThresholds(BaseModel):
    """CI quality, latency, and cost SLOs."""

    min_pass_rate: float = 0.80
    min_first_try_rate: float = 0.80
    max_avg_cost_usd: float = 0.05
    max_p95_latency_ms: float = 15_000.0
