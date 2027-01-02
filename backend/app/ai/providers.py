"""LLM provider abstraction: $0 MockLeaderProvider + LiveProviderRouter (Gemini/Claude/OpenAI)."""

import asyncio
from abc import ABC, abstractmethod
from typing import Any

from app.ai.schemas import BuildOrder, LeaderDecision, ProviderResponse
from app.config import Settings
from app.schemas import ProviderName

# Approximate USD per 1M tokens (input, output) for BudgetGovernor ledger tracking.
# Conservative defaults ensure spend caps trigger safely rather than under-counting.
MODEL_PRICING_PER_1M: dict[str, tuple[float, float]] = {
    "gemini-4-neon": (2.50, 15.00),
    "gemini-4-carbon": (3.50, 18.00),
    "gemini-helium": (0.50, 3.00),
    "gemini-3.5-flash-lite": (0.10, 0.40),
    "claude-opus-5-6": (5.00, 25.00),
    "claude-sonnet-5-6": (3.00, 15.00),
    "claude-haiku-5-5": (0.80, 4.00),
    "gpt-6.3-astra": (5.00, 20.00),
    "gpt-6.2-sol": (2.50, 10.00),
    "gpt-6-luna": (0.25, 1.00),
}
DEFAULT_PRICING_PER_1M = (3.00, 15.00)


def estimate_cost_usd(model: str, input_tokens: int, output_tokens: int) -> float:
    in_rate, out_rate = MODEL_PRICING_PER_1M.get(model, DEFAULT_PRICING_PER_1M)
    return (input_tokens * in_rate + output_tokens * out_rate) / 1_000_000.0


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


class LiveProviderRouter(LeaderLLMProvider):
    """Routes leader turns to Gemini (Interactions API), Anthropic Claude, or OpenAI.

    In `hybrid` mode, any provider without an API key configured seamlessly falls back
    to `MockLeaderProvider` so you can test with just 1 key (e.g., Gemini AI Pro credit).
    """

    def __init__(self, cfg: Settings, fallback: MockLeaderProvider | None = None) -> None:
        self.cfg = cfg
        self.fallback = fallback or MockLeaderProvider()

    def configured_providers(self) -> dict[str, str]:
        def _status(has_key: bool, model: str) -> str:
            if self.cfg.llm_mode == "mock":
                return "mock"
            if has_key:
                return f"live:{model}"
            return "mock_fallback" if self.cfg.llm_mode == "hybrid" else "missing_key"

        return {
            ProviderName.GEMINI.value: _status(
                bool(self.cfg.gemini_api_key), self.cfg.gemini_leader_model
            ),
            ProviderName.ANTHROPIC.value: _status(
                bool(self.cfg.anthropic_api_key), self.cfg.anthropic_leader_model
            ),
            ProviderName.OPENAI.value: _status(
                bool(self.cfg.openai_api_key), self.cfg.openai_leader_model
            ),
        }

    async def decide(
        self,
        *,
        provider: ProviderName,
        planet_id: str,
        prompt: str,
        attempt: int = 0,
    ) -> ProviderResponse:
        if provider == ProviderName.MOCK or self.cfg.llm_mode == "mock":
            return await self.fallback.decide(
                provider=provider, planet_id=planet_id, prompt=prompt, attempt=attempt
            )

        if provider == ProviderName.GEMINI:
            if not self.cfg.gemini_api_key:
                return await self._handle_missing_key(provider, planet_id, prompt, attempt)
            return await self._call_gemini(prompt)

        if provider == ProviderName.ANTHROPIC:
            if not self.cfg.anthropic_api_key:
                return await self._handle_missing_key(provider, planet_id, prompt, attempt)
            return await self._call_anthropic(prompt)

        if provider == ProviderName.OPENAI:
            if not self.cfg.openai_api_key:
                return await self._handle_missing_key(provider, planet_id, prompt, attempt)
            return await self._call_openai(prompt)

        raise ValueError(f"Unsupported provider: {provider}")

    async def _handle_missing_key(
        self,
        provider: ProviderName,
        planet_id: str,
        prompt: str,
        attempt: int,
    ) -> ProviderResponse:
        if self.cfg.llm_mode == "hybrid":
            return await self.fallback.decide(
                provider=provider, planet_id=planet_id, prompt=prompt, attempt=attempt
            )
        raise RuntimeError(
            f"LLM_MODE=live requires API key for provider '{provider.value}' in .env"
        )

    async def _call_gemini(self, prompt: str) -> ProviderResponse:
        """Calls Gemini using current google-genai Interactions API + structured JSON schema."""
        from google import genai  # lazy import so CI stays lightweight

        model = self.cfg.gemini_leader_model

        def _invoke() -> Any:
            client = genai.Client(api_key=self.cfg.gemini_api_key)
            return client.interactions.create(
                model=model,
                input=prompt,
                store=False,
                generation_config={
                    "thinking_level": self.cfg.gemini_thinking_level,
                    "max_output_tokens": self.cfg.leader_max_output_tokens,
                },
                response_format={
                    "type": "text",
                    "mime_type": "application/json",
                    "schema": LeaderDecision.model_json_schema(),
                },
            )

        interaction = await asyncio.to_thread(_invoke)
        raw_text = interaction.output_text
        if not raw_text:
            raise RuntimeError("Gemini interaction returned empty output_text")

        decision = LeaderDecision.model_validate_json(raw_text)
        usage = getattr(interaction, "usage", None)
        in_tok = int(
            getattr(usage, "total_input_tokens", None)
            or getattr(usage, "input_tokens", None)
            or 0
        )
        out_tok = int(
            getattr(usage, "total_output_tokens", None)
            or getattr(usage, "output_tokens", None)
            or 0
        )
        return ProviderResponse(
            decision=decision,
            provider=ProviderName.GEMINI,
            model=model,
            input_tokens=in_tok,
            output_tokens=out_tok,
            cost_usd=estimate_cost_usd(model, in_tok, out_tok),
        )

    async def _call_anthropic(self, prompt: str) -> ProviderResponse:
        """Calls Anthropic Claude with forced tool use for strict LeaderDecision JSON."""
        import anthropic

        model = self.cfg.anthropic_leader_model
        client = anthropic.AsyncAnthropic(api_key=self.cfg.anthropic_api_key)
        response = await client.messages.create(
            model=model,
            max_tokens=self.cfg.leader_max_output_tokens,
            output_config={"effort": self.cfg.anthropic_effort},
            tools=[
                {
                    "name": "submit_leader_decision",
                    "description": "Submit the planet leader's structured policy and build order.",
                    "input_schema": LeaderDecision.model_json_schema(),
                }
            ],
            tool_choice={"type": "tool", "name": "submit_leader_decision"},
            messages=[{"role": "user", "content": prompt}],
        )
        tool_input: dict[str, Any] | None = None
        for block in response.content:
            if getattr(block, "type", None) == "tool_use":
                tool_input = dict(block.input)
                break
        if tool_input is None:
            raise RuntimeError("Anthropic response did not include submit_leader_decision tool_use")

        decision = LeaderDecision.model_validate(tool_input)
        in_tok = int(getattr(response.usage, "input_tokens", 0))
        out_tok = int(getattr(response.usage, "output_tokens", 0))
        return ProviderResponse(
            decision=decision,
            provider=ProviderName.ANTHROPIC,
            model=model,
            input_tokens=in_tok,
            output_tokens=out_tok,
            cost_usd=estimate_cost_usd(model, in_tok, out_tok),
        )

    async def _call_openai(self, prompt: str) -> ProviderResponse:
        """Calls OpenAI with Pydantic structured outputs (`chat.completions.parse`)."""
        import openai

        model = self.cfg.openai_leader_model
        client = openai.AsyncOpenAI(api_key=self.cfg.openai_api_key)
        completion = await client.chat.completions.parse(
            model=model,
            messages=[{"role": "user", "content": prompt}],
            response_format=LeaderDecision,
            reasoning_effort=self.cfg.openai_reasoning_effort,
            max_completion_tokens=self.cfg.leader_max_output_tokens,
        )
        parsed = completion.choices[0].message.parsed
        if parsed is None:
            raise RuntimeError("OpenAI response did not return parsed LeaderDecision")

        usage = completion.usage
        in_tok = int(getattr(usage, "prompt_tokens", 0)) if usage else 0
        out_tok = int(getattr(usage, "completion_tokens", 0)) if usage else 0
        return ProviderResponse(
            decision=parsed,
            provider=ProviderName.OPENAI,
            model=model,
            input_tokens=in_tok,
            output_tokens=out_tok,
            cost_usd=estimate_cost_usd(model, in_tok, out_tok),
        )


def build_provider_for_settings(cfg: Settings) -> LeaderLLMProvider:
    if cfg.llm_mode == "mock":
        return MockLeaderProvider()
    return LiveProviderRouter(cfg)
