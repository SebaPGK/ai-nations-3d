"""Application configuration loaded from environment / .env."""

from typing import Literal

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file="../.env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # mock ($0) | hybrid (live where keys exist, mock otherwise) | live (strict)
    llm_mode: Literal["mock", "hybrid", "live"] = "mock"
    database_url: str = "postgresql+asyncpg://ainations:ainations_dev@localhost:5432/ainations"

    # Hard spend caps (USD)
    global_daily_cap_usd: float = 0.60
    hourly_burst_cap_usd: float = 0.20
    gemini_daily_cap_usd: float = 0.33
    anthropic_daily_cap_usd: float = 0.15
    openai_daily_cap_usd: float = 0.15

    # Model IDs & reasoning effort (override in .env to trade cost vs. reasoning effort)
    gemini_leader_model: str = "gemini-4-neon"
    gemini_thinking_level: Literal["minimal", "low", "medium", "high"] = "high"
    anthropic_leader_model: str = "claude-sonnet-5-6"
    anthropic_effort: Literal["low", "medium", "high", "xhigh", "max"] = "low"
    openai_leader_model: str = "gpt-6.2-sol"
    openai_reasoning_effort: Literal["none", "low", "medium", "high", "xhigh", "max"] = "low"

    # Token & idle guardrails (note: max_output_tokens covers BOTH thinking + JSON output!)
    leader_max_thinking_tokens: int = 1024
    leader_max_output_tokens: int = 4096
    idle_hibernate_minutes: int = 5

    # Autonomous livestream scheduler (disabled by default for $0 idle safety)
    autonomous_enabled: bool = False
    autonomous_interval_seconds: int = 45
    autonomous_step_hours: float = 4.0

    # Provider API keys (leave blank while llm_mode == "mock")
    gemini_api_key: str = ""
    anthropic_api_key: str = ""
    openai_api_key: str = ""


settings = Settings()
