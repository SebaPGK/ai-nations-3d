"""Application configuration loaded from environment / .env."""

from typing import Literal

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file="../.env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    llm_mode: Literal["mock", "hybrid", "live"] = "mock"
    database_url: str = "postgresql+asyncpg://ainations:ainations_dev@localhost:5432/ainations"

    # Hard spend caps (USD)
    global_daily_cap_usd: float = 0.60
    hourly_burst_cap_usd: float = 0.20
    gemini_daily_cap_usd: float = 0.33
    anthropic_daily_cap_usd: float = 0.15
    openai_daily_cap_usd: float = 0.15

    # Token & idle guardrails
    leader_max_thinking_tokens: int = 1024
    leader_max_output_tokens: int = 512
    idle_hibernate_minutes: int = 5

    # Optional provider keys (unused while llm_mode == "mock")
    gemini_api_key: str = ""
    anthropic_api_key: str = ""
    openai_api_key: str = ""


settings = Settings()
