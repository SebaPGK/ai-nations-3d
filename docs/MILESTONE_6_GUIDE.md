# Milestone 6 Guide — Autonomous Simulation, Storyteller & Moon Expeditions

In Milestone 6 you turn **AI Nations 3D** from a button-driven simulator into an **autonomous, livestream-ready multi-agent world** (inspired by `blobwars.dev`), complete with:
- Moon-claiming expeditions (`apply_moon_expedition`)
- Dynamic sci-fi world events (`StorytellerEngine`) so broadcasts never stall
- A budget-aware round-robin `AutonomousScheduler` wired directly into FastAPI + your Milestone 7 Godot Broadcast HUD (`LIVE FEED` + `Auto-Sim` button + countdown ticker)

All 3 tasks live in **`backend/app/engine/autonomy.py`**.

---

## Task 13 — `apply_moon_expedition(world, planet_id, moon_id)`
**File:** `backend/app/engine/autonomy.py`

1. Validate `planet_id in world.planets` and `moon_id in world.moons` (raise `ValueError` if unknown).
2. Grab `planet` and `moon`.
3. If `moon.claimed_by_planet_id is not None`: raise `ValueError("Moon is already claimed")`.
4. Check launch costs (`EXPEDITION_COST_CREDITS = 120.0`, `EXPEDITION_COST_ENERGY = 20`) — raise `ValueError` if `planet.treasury` or `planet.energy_stock` is too low.
5. Deduct the launch costs and set `moon.claimed_by_planet_id = planet_id`.
6. Award the discovery bonus (`EXPEDITION_RESOURCE_BONUS = 30`):
   - `rare_ore` → `planet.ore_stock += EXPEDITION_RESOURCE_BONUS`
   - anything else (`water_ice`) → `planet.food_stock += EXPEDITION_RESOURCE_BONUS`
7. Record and return a `WorldEvent` via `record_world_event(world, tag=EventTag.MOON, planet_id=planet_id, headline=...)`.

---

## Task 14 — `StorytellerEngine.maybe_trigger_event(world, rng=None)`
**File:** `backend/app/engine/autonomy.py`

1. Cooldown check: if `world.day - self.last_event_day < self.min_day_gap`, return `None`.
2. Use `chooser = rng if rng is not None else random.Random()`.
3. Pick `planet_id = chooser.choice(sorted(world.planets.keys()))` and `event_type = chooser.choice(self.EVENT_TYPES)`.
4. Apply the chosen event's effect (clamping citizen approval/social with `clamp(...)`):
   - `"solar_flare"` (`EventTag.CRISIS`): `planet.energy_stock = max(0, planet.energy_stock - 25)`
   - `"ore_meteor"` (`EventTag.EVENT`): `planet.ore_stock += 35`, `planet.treasury += 150.0`
   - `"harvest_boom"` (`EventTag.EVENT`): `planet.food_stock += 30`, citizens on `planet_id` get `+8.0` approval
   - `"labor_unrest"` (`EventTag.CRISIS`): citizens on `planet_id` get `-12.0` approval and `-10.0` social
5. Set `self.last_event_day = world.day`.
6. Record and return the `WorldEvent` via `record_world_event(..., detail=event_type)`.

---

## Task 15 — `AutonomousScheduler.run_cycle()`
**File:** `backend/app/engine/autonomy.py`

1. Advance deterministic economy & construction (`$0` LLM cost):
   - `self.engine.tick_needs_and_economy(dt_hours=self.step_hours)`
   - `completed = self.engine.advance_construction(dt_hours=self.step_hours, catalog=self.catalog)`
   - For each `"pid:cid"` in `completed`, record a `WorldEvent(tag=EventTag.BUILD, ...)`.
2. Call `story_event = self.storyteller.maybe_trigger_event(self.engine.state)`.
3. Pick `planet_id = self.next_planet_id()` and increment `self._turn_cursor += 1`.
4. Check `self.governor.current_mode()`:
   - If `CognitiveMode.FROZEN_COGNITION` or `CognitiveMode.HIBERNATING`: skip the LLM call (`leader_skipped = True`, `provider_used = "skipped"`, `cost_usd = 0.0`).
   - Otherwise `res = await self.leader_runner.run_turn(planet_id)` and extract `leader_skipped = bool(res.get("budget_blocked", False))`, `provider_used`, and `cost_usd`.
5. Increment `self.cycles_completed += 1`, set `self._last_cycle_at = datetime.now(UTC)`, and return the summary dictionary described in the docstring.

---

## Verify Your Work
From `backend/`:
```powershell
.\.venv\Scripts\ruff.exe check app tests scripts
.\.venv\Scripts\pytest.exe -m milestone6_task -v
.\.venv\Scripts\pytest.exe -v
```
