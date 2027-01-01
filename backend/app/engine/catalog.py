"""Shared building & asset catalog loader used by AI leader prompts, validation, and API."""

import json
import os
from functools import lru_cache
from pathlib import Path

from pydantic import BaseModel, Field


class FallbackVisual(BaseModel):
    size: tuple[float, float, float] = (4.0, 4.0, 4.0)
    color: str = "#88AACC"


class PropPlacement(BaseModel):
    prop_id: str
    pos: tuple[float, float, float] = (0.0, 0.0, 0.0)
    rot_y: float = 0.0
    scale: float = 1.0


class BuildingSpec(BaseModel):
    id: str
    name: str
    category: str
    footprint_radius: float = Field(default=8.0, gt=0.0)
    cost_credits: int = Field(ge=0)
    cost_ore: int = Field(ge=0)
    cost_energy: int = Field(ge=0)
    build_hours: int = Field(gt=0)
    effects: dict[str, int] = Field(default_factory=dict)
    description: str
    godot_scene: str
    fallback: FallbackVisual = Field(default_factory=FallbackVisual)
    anchors: dict[str, tuple[float, float, float]] = Field(default_factory=dict)
    props: list[PropPlacement] = Field(default_factory=list)


class AssetCatalog(BaseModel):
    version: str
    buildings: list[BuildingSpec]
    props: dict[str, str] = Field(default_factory=dict)
    vehicles: dict[str, str] = Field(default_factory=dict)
    leaders: dict[str, str] = Field(default_factory=dict)
    citizens: list[str] = Field(default_factory=list)
    environment: dict[str, str] = Field(default_factory=dict)

    def building_map(self) -> dict[str, BuildingSpec]:
        return {b.id: b for b in self.buildings}

    def format_for_leader_prompt(self) -> str:
        """Compact structured catalog table injected into high-effort AI leader prompts."""
        lines = ["Available Structures (choose exact `id` when issuing build orders):"]
        for b in self.buildings:
            effects_str = ", ".join(f"{k}={v:+d}" for k, v in b.effects.items())
            lines.append(
                f"- `{b.id}` ({b.name}, {b.category}, radius={b.footprint_radius:.0f}m): "
                f"cost={b.cost_credits}cr/{b.cost_ore}ore/{b.cost_energy}en, "
                f"time={b.build_hours}h | {effects_str} — {b.description}"
            )
        return "\n".join(lines)


def _default_catalog_path() -> Path:
    env_path = os.environ.get("CATALOG_PATH")
    if env_path:
        return Path(env_path)
    repo_root = Path(__file__).resolve().parents[3]
    return repo_root / "client" / "data" / "building_catalog.json"


@lru_cache(maxsize=1)
def load_catalog(path: Path | None = None) -> AssetCatalog:
    target = path or _default_catalog_path()
    data = json.loads(target.read_text(encoding="utf-8"))
    return AssetCatalog.model_validate(data)
