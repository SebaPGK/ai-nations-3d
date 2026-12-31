"""CLI entrypoint to run the 5-scenario crisis eval suite ($0 mock by default, --live opt-in).

Usage (from backend/):
    # $0 mock benchmark:
    .\\.venv\\Scripts\\python.exe scripts\\run_evals.py

    # Live Gemini 4 Neon benchmark (~$0.04 total for all 5 crisis scenarios):
    .\\.venv\\Scripts\\python.exe scripts\\run_evals.py --live --planet planet_gemini
"""

import argparse
import asyncio
import sys

from app.ai.governor import BudgetGovernor
from app.ai.providers import LiveProviderRouter, MockLeaderProvider
from app.config import Settings
from app.evals.runner import format_markdown_report, run_crisis_benchmark


async def main() -> int:
    parser = argparse.ArgumentParser(description="Run AI Nations 3D crisis eval benchmark.")
    parser.add_argument(
        "--live",
        action="store_true",
        help="Use live API keys from .env (strictly opt-in; defaults to $0 mock)",
    )
    parser.add_argument(
        "--planet",
        default="planet_gemini",
        choices=["planet_claude", "planet_chatgpt", "planet_gemini"],
    )
    args = parser.parse_args()

    cfg = Settings()
    if args.live:
        provider = LiveProviderRouter(cfg)
        model_map = {
            "planet_gemini": ("gemini", cfg.gemini_leader_model),
            "planet_claude": ("anthropic", cfg.anthropic_leader_model),
            "planet_chatgpt": ("openai", cfg.openai_leader_model),
        }
        provider_label, model_name = model_map[args.planet]
    else:
        provider = MockLeaderProvider()
        provider_label, model_name = "mock", "mock-leader-v1"

    results, summary, violations = await run_crisis_benchmark(
        provider=provider,
        planet_id=args.planet,
        provider_label=provider_label,
        model_name=model_name,
        governor=BudgetGovernor.from_settings(cfg),
    )
    print(format_markdown_report(results, summary, violations))
    return 0 if not violations else 1


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
