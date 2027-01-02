"""Core Pydantic v2 data models for the planetary simulation and AI governance."""

from datetime import UTC, datetime
from enum import StrEnum

from pydantic import BaseModel, Field


class ProviderName(StrEnum):
    MOCK = "mock"
    GEMINI = "gemini"
    ANTHROPIC = "anthropic"
    OPENAI = "openai"


class CognitiveMode(StrEnum):
    ACTIVE = "active"
    THROTTLED = "throttled"
    FROZEN_COGNITION = "frozen_cognition"
    HIBERNATING = "hibernating"


class AgentRole(StrEnum):
    LEADER = "leader"
    CITIZEN = "citizen"


class EventTag(StrEnum):
    CRISIS = "CRISIS"
    BUILD = "BUILD"
    MOON = "MOON"
    TREATY = "TREATY"
    SPEECH = "SPEECH"
    EVENT = "EVENT"
    SYSTEM = "SYSTEM"


class WorldEvent(BaseModel):
    id: str
    day: int
    hour: float
    tag: EventTag
    planet_id: str | None = None
    headline: str
    detail: str = ""


class Treaty(BaseModel):
    id: str
    proposer_planet_id: str
    target_planet_id: str
    kind: str = "trade_pact"  # trade_pact | non_aggression | research_share
    status: str = "active"  # active | broken
    created_day: int = 1


class Vec3(BaseModel):
    x: float = 0.0
    y: float = 0.0
    z: float = 0.0


class BuildingInstance(BaseModel):
    id: str
    catalog_id: str
    planet_id: str
    position: Vec3 = Field(default_factory=Vec3)
    rotation_y_deg: float = 0.0
    status: str = "operational"  # planned | constructing | operational
    progress_hours: float = 0.0


class Planet(BaseModel):
    id: str
    name: str
    leader_model: ProviderName
    biome: str
    color_hex: str
    orbit_radius: float
    orbit_angle_deg: float
    treasury: float = 1000.0
    tax_rate: float = Field(default=0.15, ge=0.0, le=0.60)
    base_wage: float = 10.0
    food_stock: int = 60
    food_price: float = 8.0
    ore_stock: int = 40
    energy_stock: int = 50
    buildings: list[BuildingInstance] = Field(default_factory=list)


class Moon(BaseModel):
    id: str
    name: str
    resource_type: str
    resource_richness: int
    claimed_by_planet_id: str | None = None
    orbit_radius: float
    orbit_angle_deg: float


class Agent(BaseModel):
    id: str
    name: str
    role: AgentRole
    profession: str
    planet_id: str
    location_body_id: str
    position: Vec3 = Field(default_factory=Vec3)
    hunger: float = Field(default=85.0, ge=0.0, le=100.0)
    energy: float = Field(default=85.0, ge=0.0, le=100.0)
    social: float = Field(default=75.0, ge=0.0, le=100.0)
    credits: float = 50.0
    approval: float = Field(default=70.0, ge=0.0, le=100.0)
    current_activity: str = "idle"
    last_speech: str = ""
    last_reasoning: str = ""


class WorldState(BaseModel):
    day: int = 1
    hour: float = 8.0
    cognitive_mode: CognitiveMode = CognitiveMode.ACTIVE
    planets: dict[str, Planet] = Field(default_factory=dict)
    moons: dict[str, Moon] = Field(default_factory=dict)
    agents: dict[str, Agent] = Field(default_factory=dict)
    events: list[WorldEvent] = Field(default_factory=list)
    treaties: list[Treaty] = Field(default_factory=list)
    lab_journals: dict[str, str] = Field(default_factory=dict)


class MemoryRecord(BaseModel):
    id: int
    agent_id: str
    planet_id: str
    day: int
    importance: int = Field(ge=1, le=10)
    content: str
    tags: list[str] = Field(default_factory=list)
    embedding: list[float] = Field(default_factory=list)


class ScoredMemory(BaseModel):
    memory: MemoryRecord
    score: float
    semantic: float
    lexical: float
    recency: float
    importance: float


class SpendEntry(BaseModel):
    timestamp: datetime = Field(default_factory=lambda: datetime.now(UTC))
    provider: ProviderName
    model: str
    agent_id: str | None = None
    input_tokens: int = 0
    output_tokens: int = 0
    cached_tokens: int = 0
    cost_usd: float = 0.0
