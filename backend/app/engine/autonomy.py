"""Milestone 6: Autonomous livestream scheduler, dynamic Storyteller events,
moon expeditions, treaties, and persistent Lab Memory journals.
"""

from __future__ import annotations

import asyncio
import random
from collections.abc import Awaitable, Callable
from datetime import UTC, datetime
from typing import Any

from app.ai.governor import BudgetGovernor
from app.ai.leader_graph import LeaderTurnRunner
from app.engine.catalog import AssetCatalog
from app.engine.world import WorldEngine, clamp
from app.schemas import AgentRole, CognitiveMode, EventTag, Treaty, WorldEvent, WorldState

MAX_EVENT_LOG_LEN = 30
MAX_JOURNAL_CHARS = 1500

EXPEDITION_COST_CREDITS = 120.0
EXPEDITION_COST_ENERGY = 20
EXPEDITION_RESOURCE_BONUS = 30
PAUSED_MODES = (CognitiveMode.FROZEN_COGNITION, CognitiveMode.HIBERNATING)

VALID_TREATY_KINDS = ("trade_pact", "non_aggression", "research_share")
PLANET_SHORT_NAMES = {
    "planet_claude": "Claude",
    "planet_chatgpt": "ChatGPT",
    "planet_gemini": "Gemini",
}


def short_planet_name(planet_id: str) -> str:
    return PLANET_SHORT_NAMES.get(planet_id, planet_id)


def record_world_event(
    world: WorldState,
    *,
    tag: EventTag,
    headline: str,
    planet_id: str | None = None,
    detail: str = "",
) -> WorldEvent:
    """Append a structured WorldEvent to world.events (newest last, capped ring buffer)."""
    evt = WorldEvent(
        id=f"evt_{world.day}_{int(world.hour * 10)}_{len(world.events) + 1}",
        day=world.day,
        hour=round(world.hour, 1),
        tag=tag,
        planet_id=planet_id,
        headline=headline,
        detail=detail,
    )
    world.events.append(evt)
    if len(world.events) > MAX_EVENT_LOG_LEN:
        del world.events[:-MAX_EVENT_LOG_LEN]
    return evt


def update_lab_journal(world: WorldState, planet_id: str, note: str) -> str:
    """Append a concise note to a leader's persistent Lab Memory journal (Blob-Wars style)."""
    cleaned = note.strip()
    if not cleaned:
        return world.lab_journals.get(planet_id, "")
    existing = world.lab_journals.get(planet_id, "")
    line = f"[Day {world.day}] {cleaned}"
    combined = f"{existing}\n{line}".strip() if existing else line
    if len(combined) > MAX_JOURNAL_CHARS:
        combined = combined[-MAX_JOURNAL_CHARS:]
    world.lab_journals[planet_id] = combined
    return combined


def sign_treaty(
    world: WorldState,
    proposer_planet_id: str,
    target_planet_id: str,
    kind: str = "trade_pact",
) -> Treaty:
    """Create an active diplomatic treaty between two planets and emit a TREATY event."""
    if proposer_planet_id not in world.planets:
        raise ValueError(f"Unknown proposer planet: {proposer_planet_id}")
    if target_planet_id not in world.planets:
        raise ValueError(f"Unknown target planet: {target_planet_id}")
    if proposer_planet_id == target_planet_id:
        raise ValueError("A planet cannot sign a treaty with itself")
    if kind not in VALID_TREATY_KINDS:
        raise ValueError(f"Invalid treaty kind '{kind}'. Must be one of {VALID_TREATY_KINDS}")

    treaty = Treaty(
        id=f"treaty_{len(world.treaties) + 1}",
        proposer_planet_id=proposer_planet_id,
        target_planet_id=target_planet_id,
        kind=kind,
        status="active",
        created_day=world.day,
    )
    world.treaties.append(treaty)

    # Immediate goodwill dividend for both colonies
    for pid in (proposer_planet_id, target_planet_id):
        for agent in world.agents.values():
            if agent.role == AgentRole.CITIZEN and agent.planet_id == pid:
                agent.approval = clamp(agent.approval + 4.0)

    nice_kind = kind.replace("_", " ").title()
    record_world_event(
        world,
        tag=EventTag.TREATY,
        planet_id=proposer_planet_id,
        headline=(
            f"{short_planet_name(proposer_planet_id)} & "
            f"{short_planet_name(target_planet_id)} signed {nice_kind}"
        ),
    )
    return treaty


def apply_moon_expedition(world: WorldState, planet_id: str, moon_id: str) -> WorldEvent:
    """Launch a colony expedition to claim an unclaimed moon.

    TODO(sebastian) — Milestone 6, Task 13 (see docs/MILESTONE_6_GUIDE.md):
    1. Validate `planet_id in world.planets` and `moon_id in world.moons`
       (raise `ValueError` with a clear message if missing).
    2. Grab `planet = world.planets[planet_id]` and `moon = world.moons[moon_id]`.
    3. If `moon.claimed_by_planet_id is not None`: raise `ValueError` (already claimed).
    4. Check resources:
       - If `planet.treasury < EXPEDITION_COST_CREDITS`: raise `ValueError` (not enough credits).
       - If `planet.energy_stock < EXPEDITION_COST_ENERGY`: raise `ValueError` (not enough energy).
    5. Deduct `EXPEDITION_COST_CREDITS` from `planet.treasury` and
       `EXPEDITION_COST_ENERGY` from `planet.energy_stock`.
    6. Set `moon.claimed_by_planet_id = planet_id`.
    7. Grant the immediate discovery bonus:
       - If `moon.resource_type == "rare_ore"`:
         add `EXPEDITION_RESOURCE_BONUS` to `planet.ore_stock`
       - Else (e.g. `"water_ice"`):
         add `EXPEDITION_RESOURCE_BONUS` to `planet.food_stock`
    8. Call `record_world_event(...)` with `tag=EventTag.MOON`, `planet_id=planet_id`,
       and a headline like `f"{short_planet_name(planet_id)} claimed {moon.name}"`,
       and return that `WorldEvent`.
    """
    
    if planet_id not in world.planets:
        raise ValueError("Unknown planet id")
    if moon_id not in world.moons:
        raise ValueError("Unknown moon id")
    
    planet = world.planets[planet_id]
    moon = world.moons[moon_id]
    
    if moon.claimed_by_planet_id is not None:
        raise ValueError("This moon is already claimed")
    
    if planet.treasury < EXPEDITION_COST_CREDITS:
        raise ValueError("Not enough credits")
    if planet.energy_stock < EXPEDITION_COST_ENERGY:
        raise ValueError("Not enough energy")
    
    planet.treasury -= EXPEDITION_COST_CREDITS
    planet.energy_stock -= EXPEDITION_COST_ENERGY
    
    moon.claimed_by_planet_id = planet_id
    
    if moon.resource_type == "rare_ore":
        planet.ore_stock += EXPEDITION_RESOURCE_BONUS
    else:
        planet.food_stock += EXPEDITION_RESOURCE_BONUS
    
    world_event = record_world_event(
        world=world,
        tag=EventTag.MOON,
        planet_id=planet_id,
        headline=f"{short_planet_name(planet_id)} claimed {moon.name}"
    )
    
    return world_event


class StorytellerEngine:
    """Periodic sci-fi world-event director so autonomous livestreams never go stale."""

    EVENT_TYPES = ("solar_flare", "ore_meteor", "harvest_boom", "labor_unrest")

    def __init__(self, min_day_gap: int = 2) -> None:
        self.min_day_gap = min_day_gap
        self.last_event_day: int = 0

    def maybe_trigger_event(
        self,
        world: WorldState,
        rng: random.Random | None = None,
    ) -> WorldEvent | None:
        """Fire a dynamic world event if the cooldown has elapsed.

        TODO(sebastian) — Milestone 6, Task 14 (see docs/MILESTONE_6_GUIDE.md):
        1. Cooldown check: if `world.day - self.last_event_day < self.min_day_gap`:
           return `None`.
        2. Use `chooser = rng if rng is not None else random.Random()`.
        3. Pick target planet deterministically from `sorted(world.planets.keys())`:
           `planet_id = chooser.choice(sorted(world.planets.keys()))`
           `planet = world.planets[planet_id]`
        4. Pick `event_type = chooser.choice(self.EVENT_TYPES)` and apply its effect:
           - `"solar_flare"`:
             `planet.energy_stock = max(0, planet.energy_stock - 25)`
             tag = `EventTag.CRISIS`, headline = `f"Solar flare drained {pname} power grid"`
           - `"ore_meteor"`:
             `planet.ore_stock += 35`, `planet.treasury += 150.0`
             tag = `EventTag.EVENT`, headline = `f"Ore meteor enriched {pname} (+35 ore)"`
           - `"harvest_boom"`:
             `planet.food_stock += 30`, and for every CITIZEN on `planet_id`:
             `citizen.approval = clamp(citizen.approval + 8.0)`
             tag = `EventTag.EVENT`, headline = `f"Bio-dome harvest boom on {pname}"`
           - `"labor_unrest"`:
             for every CITIZEN on `planet_id`:
             `citizen.approval = clamp(citizen.approval - 12.0)`
             `citizen.social = clamp(citizen.social - 10.0)`
             tag = `EventTag.CRISIS`, headline = `f"Labor unrest erupted on {pname}"`
           (where `pname = short_planet_name(planet_id)`)
        5. Set `self.last_event_day = world.day`.
        6. Record and return the event via `record_world_event(world, tag=..., planet_id=planet_id,
           headline=..., detail=event_type)`.
        """
        
        if world.day - self.last_event_day < self.min_day_gap:
            return None
        
        chooser = rng if rng is not None else random.Random()
        
        planet_id = chooser.choice(sorted(world.planets.keys()))
        planet = world.planets[planet_id]
        
        citizens = [
            agent
            for agent in world.agents.values()
            if agent.role == AgentRole.CITIZEN and agent.planet_id == planet_id
        ]
        
        event_type = chooser.choice(self.EVENT_TYPES)
        if event_type == "solar_flare":
            planet.energy_stock = max(0, planet.energy_stock - 25)
            tag = EventTag.CRISIS
            headline = f"Solar flare drained {short_planet_name(planet_id)} power grid"
        elif event_type == "ore_meteor":
            planet.ore_stock += 35
            planet.treasury += 150.0
            tag = EventTag.EVENT
            headline = f"Ore meteor enriched {short_planet_name(planet_id)} (+35 ore)"
        elif event_type == "harvest_boom":
            planet.food_stock += 30
            for citizen in citizens:
                citizen.approval = clamp(citizen.approval + 8.0)
            tag = EventTag.EVENT
            headline = f"Bio-dome harvest boom on {short_planet_name(planet_id)}"
        elif event_type == "labor_unrest":
            for citizen in citizens:
                citizen.approval = clamp(citizen.approval - 12.0)
                citizen.social = clamp(citizen.social - 10.0)
            tag = EventTag.CRISIS
            headline = f"Labor unrest erupted on {short_planet_name(planet_id)}"
        else:
            raise ValueError(f"Unknown event type: {event_type}")
        
        self.last_event_day = world.day
        
        world_event = record_world_event(
            world=world,
            tag=tag,
            planet_id=planet_id,
            headline=headline,
            detail=event_type
        )
            
        return world_event

class AutonomousScheduler:
    """Runs the simulation autonomously on a timer for 24/7 or episodic livestreams."""

    def __init__(
        self,
        *,
        engine: WorldEngine,
        catalog: AssetCatalog,
        governor: BudgetGovernor,
        leader_runner: LeaderTurnRunner,
        storyteller: StorytellerEngine | None = None,
        interval_seconds: int = 45,
        step_hours: float = 4.0,
        on_cycle_complete: Callable[[], Awaitable[None]] | None = None,
    ) -> None:
        self.engine = engine
        self.catalog = catalog
        self.governor = governor
        self.leader_runner = leader_runner
        self.storyteller = storyteller or StorytellerEngine(min_day_gap=2)
        self.interval_seconds = max(5, interval_seconds)
        self.step_hours = step_hours
        self.on_cycle_complete = on_cycle_complete

        self.planet_order: list[str] = list(engine.state.planets.keys())
        self._turn_cursor: int = 0
        self.cycles_completed: int = 0
        self.running: bool = False
        self._task: asyncio.Task[None] | None = None
        self._last_cycle_at: datetime | None = None

    def next_planet_id(self) -> str:
        if not self.planet_order:
            self.planet_order = list(self.engine.state.planets.keys())
        return self.planet_order[self._turn_cursor % len(self.planet_order)]

    def status(self) -> dict[str, Any]:
        seconds_until_next: int | None = None
        if self.running and self._last_cycle_at is not None:
            elapsed = (datetime.now(UTC) - self._last_cycle_at).total_seconds()
            seconds_until_next = max(0, int(self.interval_seconds - elapsed))
        elif self.running:
            seconds_until_next = self.interval_seconds
        return {
            "running": self.running,
            "interval_seconds": self.interval_seconds,
            "step_hours": self.step_hours,
            "cycles_completed": self.cycles_completed,
            "next_planet_id": self.next_planet_id(),
            "seconds_until_next": seconds_until_next,
        }

    async def run_cycle(self) -> dict[str, Any]:
        """Execute one full autonomous simulation & AI governance cycle.

        TODO(sebastian) — Milestone 6, Task 15 (see docs/MILESTONE_6_GUIDE.md):
        1. Advance deterministic world time & construction ($0 LLM cost):
           - `self.engine.tick_needs_and_economy(dt_hours=self.step_hours)`
           - `completed = self.engine.advance_construction(`
             `dt_hours=self.step_hours, catalog=self.catalog)`
           - For each item `"planet_id:catalog_id"` in `completed`:
             record a `WorldEvent` with `tag=EventTag.BUILD`, `planet_id=pid`, and
             headline `f"{short_planet_name(pid)} completed {cid}"`.
        2. Run dynamic storyteller:
           - `story_event = self.storyteller.maybe_trigger_event(self.engine.state)`
        3. Round-robin pick the next planet:
           - `planet_id = self.next_planet_id()`
           - Increment `self._turn_cursor += 1`
        4. Respect BudgetGovernor mode before calling the AI leader:
           - `mode = self.governor.current_mode()`
           - If `mode in (CognitiveMode.FROZEN_COGNITION, CognitiveMode.HIBERNATING)`:
             set `leader_skipped = True`, `provider_used = "skipped"`, `cost_usd = 0.0`
           - Else:
             run `res = await self.leader_runner.run_turn(planet_id)`
             set `leader_skipped = bool(res.get("budget_blocked", False))`
             `provider_used = str(res.get("provider_used", "none"))`
             `cost_usd = float(res.get("cost_usd", 0.0))`
        5. Increment `self.cycles_completed += 1` and set `self._last_cycle_at = datetime.now(UTC)`.
        6. Return summary dict:
           ```python
           {
               "day": self.engine.state.day,
               "hour": self.engine.state.hour,
               "planet_id": planet_id,
               "completed_buildings": completed,
               "story_event": story_event.headline if story_event else None,
               "leader_skipped": leader_skipped,
               "provider_used": provider_used,
               "cost_usd": cost_usd,
           }
           ```
        """
        self.engine.tick_needs_and_economy(dt_hours=self.step_hours)
        completed = self.engine.advance_construction(dt_hours=self.step_hours, catalog=self.catalog)
        
        for item in completed:
            pid, cid = item.split(":", 1)
            record_world_event(
                self.engine.state,
                tag=EventTag.BUILD,
                planet_id=pid,
                headline=f"{short_planet_name(pid)} completed {cid}"
            )
        
        story_event = self.storyteller.maybe_trigger_event(self.engine.state)
        
        planet_id = self.next_planet_id()
        self._turn_cursor += 1
        
        mode = self.governor.current_mode()
        if mode in (CognitiveMode.FROZEN_COGNITION, CognitiveMode.HIBERNATING):
            leader_skipped = True
            provider_used = "skipped"
            cost_usd = 0.0
        else:
            res = await self.leader_runner.run_turn(planet_id)
            leader_skipped = bool(res.get("budget_blocked", False))
            provider_used = str(res.get("provider_used", "none"))
            cost_usd = float(res.get("cost_usd", 0.0))
            
        self.cycles_completed += 1
        self._last_cycle_at = datetime.now(UTC)
        
        return {
            "day": self.engine.state.day,
            "hour": self.engine.state.hour,
            "planet_id": planet_id,
            "completed_buildings": completed,
            "story_event": story_event.headline if story_event else None,
            "leader_skipped": leader_skipped,
            "provider_used": provider_used,
            "cost_usd": cost_usd,
        }

    async def _loop(self) -> None:
        while self.running:
            self._last_cycle_at = datetime.now(UTC)
            try:
                await asyncio.sleep(self.interval_seconds)
                if not self.running:
                    break
                await self.run_cycle()
                if self.on_cycle_complete is not None:
                    await self.on_cycle_complete()
            except asyncio.CancelledError:
                break
            except Exception:
                # Keep autonomous stream resilient even if a single cycle fails
                await asyncio.sleep(5)

    def start(self) -> bool:
        if self.running:
            return False
        self.running = True
        self._last_cycle_at = datetime.now(UTC)
        self._task = asyncio.create_task(self._loop())
        record_world_event(
            self.engine.state,
            tag=EventTag.SYSTEM,
            headline=f"Autonomous broadcast loop started ({self.interval_seconds}s cycle)",
        )
        return True

    async def stop(self) -> bool:
        if not self.running:
            return False
        self.running = False
        if self._task is not None:
            self._task.cancel()
            try:
                await self._task
            except asyncio.CancelledError:
                pass
            self._task = None
        record_world_event(
            self.engine.state,
            tag=EventTag.SYSTEM,
            headline="Autonomous broadcast loop paused",
        )
        return True
