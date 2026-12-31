"""Structured Pydantic outputs and LangGraph state definitions for embodied AI leaders."""

from typing import TypedDict

from pydantic import BaseModel, Field

from app.schemas import ProviderName


class BuildOrder(BaseModel):
    catalog_id: str = Field(description="Exact building `id` from building_catalog.json")
    reason: str = Field(description="Short strategic rationale for building this structure")


class LeaderDecision(BaseModel):
    """Strict structured action returned by a high-effort leader model each turn."""

    private_reasoning: str = Field(
        description="Internal high-effort strategic reasoning (shown in Leader Inner Monologue HUD)"
    )
    new_tax_rate: float | None = Field(
        default=None,
        description="Optional new tax rate in [0.0, 0.60]; None keeps current tax rate",
    )
    build_order: BuildOrder | None = Field(
        default=None,
        description="Optional structure to queue as a 'planned' blueprint from the catalog",
    )
    public_speech: str = Field(
        description="Short public broadcast delivered to colonists (1-2 sentences)"
    )
    target_moon_id: str | None = Field(
        default=None,
        description="Optional unclaimed moon id to target for next expedition",
    )


class ProviderResponse(BaseModel):
    decision: LeaderDecision
    provider: ProviderName
    model: str
    input_tokens: int = 0
    output_tokens: int = 0
    cost_usd: float = 0.0


class LeaderTurnState(TypedDict, total=False):
    """Mutable state flowing through the LangGraph leader decision workflow."""

    planet_id: str
    leader_id: str
    observation: str
    retrieved_memories: list[str]
    decision: LeaderDecision | None
    validation_errors: list[str]
    retry_count: int
    budget_blocked: bool
    provider_used: str
    cost_usd: float
    applied_events: list[str]
