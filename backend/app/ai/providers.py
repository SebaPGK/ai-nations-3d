"""LLM provider abstraction: $0 deterministic MockLeaderProvider + LiveProviderRouter."""

from abc import ABC, abstractmethod

from app.ai.schemas import BuildOrder, LeaderDecision, ProviderResponse
from app.schemas import ProviderName


class LeaderLLMProvider(ABC):
    """Unified interface for generating a structured LeaderDecision."""

    @abstractmethod
    async def decide(
        self,
        *,
        provider: ProviderName,
        planet_id: str,
        prompt: str,
        attempt: int = 0,
    ) -> ProviderResponse:
        raise NotImplementedError


class MockLeaderProvider(LeaderLLMProvider):
    """$0 deterministic provider for local dev, CI, and LangGraph retry-loop testing."""

    def __init__(
        self,
        *,
        invalid_attempts: int = 0,
        invalid_catalog_id: str = "death_star_9000",
    ) -> None:
        self.invalid_attempts = invalid_attempts
        self.invalid_catalog_id = invalid_catalog_id
        self.call_count = 0

    async def decide(
        self,
        *,
        provider: ProviderName,
        planet_id: str,
        prompt: str,
        attempt: int = 0,
    ) -> ProviderResponse:
        self.call_count += 1
        if attempt < self.invalid_attempts:
            return ProviderResponse(
                decision=LeaderDecision(
                    private_reasoning="Testing invalid proposal to exercise LangGraph retry edge.",
                    new_tax_rate=0.95,  # illegal > 0.60
                    build_order=BuildOrder(
                        catalog_id=self.invalid_catalog_id,
                        reason="Hallucinated structure outside catalog",
                    ),
                    public_speech="We shall construct an impossible megastructure!",
                ),
                provider=ProviderName.MOCK,
                model="mock-leader-v1",
                input_tokens=300,
                output_tokens=80,
                cost_usd=0.0,
            )

        # Distinct strategic styles per AI leader
        presets: dict[str, tuple[str, float, str, str]] = {
            "planet_claude": (
                "Prioritize long-term food resilience and colonist wellbeing.",
                0.14,
                "hydro_silo",
                "Citizens of Aurelia, we are expanding hydroponics and trimming taxes to 14%.",
            ),
            "planet_chatgpt": (
                "Scale industrial ore output while keeping colony morale stable.",
                0.16,
                "wind_turbine",
                "Vulcanis colonists, new renewable turbines are going up to power our forge.",
            ),
            "planet_gemini": (
                "Boost colony cohesion and prepare deep-space diplomacy.",
                0.13,
                "market_vendor",
                "Cryon residents, we are opening a new market hub to lower food friction.",
            ),
        }
        reasoning, tax, build_id, speech = presets.get(
            planet_id,
            ("Stabilize colony basics.", 0.15, "wind_turbine", "Building essential power."),
        )
        return ProviderResponse(
            decision=LeaderDecision(
                private_reasoning=reasoning,
                new_tax_rate=tax,
                build_order=BuildOrder(
                    catalog_id=build_id,
                    reason=f"Affordable high-priority expansion ({build_id})",
                ),
                public_speech=speech,
                target_moon_id="moon_selene",
            ),
            provider=ProviderName.MOCK,
            model="mock-leader-v1",
            input_tokens=450,
            output_tokens=110,
            cost_usd=0.0,
        )
