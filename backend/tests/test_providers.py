"""Unit tests for LiveProviderRouter routing, hybrid fallback, and cost estimation."""

import pytest

from app.ai.providers import LiveProviderRouter, estimate_cost_usd
from app.config import Settings
from app.schemas import ProviderName


def test_estimate_cost_usd_matches_pricing_table() -> None:
    # gemini-4-neon: $2.50/1M in, $15.00/1M out -> 1000 in + 500 out = $0.0025 + $0.0075 = $0.01
    assert estimate_cost_usd("gemini-4-neon", 1000, 500) == pytest.approx(0.01)


async def test_hybrid_mode_falls_back_to_mock_when_key_missing() -> None:
    cfg = Settings(llm_mode="hybrid", gemini_api_key="", anthropic_api_key="", openai_api_key="")
    router = LiveProviderRouter(cfg)
    assert router.configured_providers() == {
        "gemini": "mock_fallback",
        "anthropic": "mock_fallback",
        "openai": "mock_fallback",
    }
    resp = await router.decide(
        provider=ProviderName.GEMINI,
        planet_id="planet_gemini",
        prompt="Test prompt",
    )
    assert resp.provider == ProviderName.MOCK
    assert resp.cost_usd == 0.0


async def test_strict_live_mode_raises_without_api_key() -> None:
    cfg = Settings(llm_mode="live", gemini_api_key="", anthropic_api_key="", openai_api_key="")
    router = LiveProviderRouter(cfg)
    with pytest.raises(RuntimeError, match="requires API key"):
        await router.decide(
            provider=ProviderName.ANTHROPIC,
            planet_id="planet_claude",
            prompt="Test prompt",
        )
