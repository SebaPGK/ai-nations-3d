"""One-shot live smoke test for a single planet's LangGraph AI leader turn.

Usage (from backend/):
    .\\.venv\\Scripts\\python.exe scripts\\live_smoke_test.py --planet planet_gemini
    .\\.venv\\Scripts\\python.exe scripts\\live_smoke_test.py --all
"""

import argparse
import asyncio

from app.ai.governor import BudgetGovernor
from app.ai.leader_graph import LeaderTurnRunner
from app.ai.providers import LiveProviderRouter, build_provider_for_settings
from app.config import Settings
from app.engine.catalog import load_catalog
from app.engine.seed import create_initial_world


async def main() -> None:
    parser = argparse.ArgumentParser(description="Run a single cost-capped leader turn.")
    parser.add_argument(
        "--planet",
        default="planet_gemini",
        choices=["planet_claude", "planet_chatgpt", "planet_gemini"],
    )
    parser.add_argument("--all", action="store_true", help="Run 1 turn for all 3 planets")
    args = parser.parse_args()

    cfg = Settings()
    provider = build_provider_for_settings(cfg)
    world = create_initial_world()
    gov = BudgetGovernor.from_settings(cfg)
    runner = LeaderTurnRunner(
        world=world,
        catalog=load_catalog(),
        governor=gov,
        provider=provider,
    )

    print(f"LLM_MODE = {cfg.llm_mode}")
    if isinstance(provider, LiveProviderRouter):
        print("Providers:", provider.configured_providers())

    targets = ["planet_claude", "planet_chatgpt", "planet_gemini"] if args.all else [args.planet]
    for pid in targets:
        print(f"\n================ {pid} ================")
        result = await runner.run_turn(pid)
        decision = result.get("decision")
        print(f"Provider used : {result.get('provider_used')}")
        print(f"Retries       : {result.get('retry_count', 0)}")
        print(f"Budget blocked: {result.get('budget_blocked', False)}")
        print(f"Turn cost USD : ${result.get('cost_usd', 0.0):.5f}")
        print(f"Applied events: {result.get('applied_events')}")
        if decision is not None:
            print(f"Reasoning     : {decision.private_reasoning}")
            print(f"Public speech : {decision.public_speech}")
            if decision.build_order:
                print(
                    f"Build order   : {decision.build_order.catalog_id} "
                    f"({decision.build_order.reason})"
                )

    print("\n=== BudgetGovernor Summary ===")
    print(gov.summary())


if __name__ == "__main__":
    asyncio.run(main())
