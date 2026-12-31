"""Strict LLM cost-cap governor with graceful cognitive degradation."""

from datetime import UTC, datetime, timedelta

from app.config import Settings
from app.schemas import CognitiveMode, ProviderName, SpendEntry


class BudgetGovernor:
    """Tracks token/USD spend and enforces daily, hourly, and per-provider caps."""

    def __init__(
        self,
        *,
        global_daily_cap_usd: float = 0.60,
        hourly_burst_cap_usd: float = 0.20,
        provider_caps: dict[ProviderName, float] | None = None,
    ) -> None:
        self.global_daily_cap_usd = global_daily_cap_usd
        self.hourly_burst_cap_usd = hourly_burst_cap_usd
        self.provider_caps: dict[ProviderName, float] = provider_caps or {
            ProviderName.MOCK: float("inf"),
            ProviderName.GEMINI: 0.33,
            ProviderName.ANTHROPIC: 0.15,
            ProviderName.OPENAI: 0.15,
        }
        self.hibernating: bool = False
        self.ledger: list[SpendEntry] = []

    @classmethod
    def from_settings(cls, cfg: Settings) -> "BudgetGovernor":
        return cls(
            global_daily_cap_usd=cfg.global_daily_cap_usd,
            hourly_burst_cap_usd=cfg.hourly_burst_cap_usd,
            provider_caps={
                ProviderName.MOCK: float("inf"),
                ProviderName.GEMINI: cfg.gemini_daily_cap_usd,
                ProviderName.ANTHROPIC: cfg.anthropic_daily_cap_usd,
                ProviderName.OPENAI: cfg.openai_daily_cap_usd,
            },
        )

    def record_usage(self, entry: SpendEntry) -> None:
        self.ledger.append(entry)

    def total_daily_spend(self, now: datetime | None = None) -> float:
        ref = now or datetime.now(UTC)
        day_start = ref.replace(hour=0, minute=0, second=0, microsecond=0)
        return sum(e.cost_usd for e in self.ledger if e.timestamp >= day_start)

    def hourly_spend(self, now: datetime | None = None) -> float:
        ref = now or datetime.now(UTC)
        cutoff = ref - timedelta(hours=1)
        return sum(e.cost_usd for e in self.ledger if e.timestamp >= cutoff)

    def provider_daily_spend(self, provider: ProviderName, now: datetime | None = None) -> float:
        ref = now or datetime.now(UTC)
        day_start = ref.replace(hour=0, minute=0, second=0, microsecond=0)
        return sum(
            e.cost_usd for e in self.ledger if e.provider == provider and e.timestamp >= day_start
        )

    def summary(self) -> dict[str, object]:
        try:
            mode = self.current_mode().value
        except NotImplementedError:
            mode = "unimplemented_task3"
        return {
            "mode": mode,
            "hibernating": self.hibernating,
            "daily_spend_usd": round(self.total_daily_spend(), 6),
            "daily_cap_usd": self.global_daily_cap_usd,
            "hourly_spend_usd": round(self.hourly_spend(), 6),
            "hourly_cap_usd": self.hourly_burst_cap_usd,
            "calls_today": len(self.ledger),
        }

    def current_mode(self, now: datetime | None = None) -> CognitiveMode:
        """Compute active cognitive degradation mode from spend ratio and hibernation state.

        TODO(sebastian) — Milestone 1, Task 3a (see docs/MILESTONE_1_GUIDE.md):
        - If self.hibernating is True -> CognitiveMode.HIBERNATING
        - If self.global_daily_cap_usd <= 0 -> CognitiveMode.FROZEN_COGNITION
        - ratio = self.total_daily_spend(now) / self.global_daily_cap_usd
        - ratio >= 1.0 -> CognitiveMode.FROZEN_COGNITION
        - ratio >= 0.75 -> CognitiveMode.THROTTLED
        - else -> CognitiveMode.ACTIVE
        """
        if self.hibernating:
            return CognitiveMode.HIBERNATING
        
        if self.global_daily_cap_usd <= 0:
            return CognitiveMode.FROZEN_COGNITION
        
        ratio = self.total_daily_spend(now) / self.global_daily_cap_usd
        if ratio >= 1.0:
            return CognitiveMode.FROZEN_COGNITION
        
        if ratio >= 0.75:
            return CognitiveMode.THROTTLED
        
        return CognitiveMode.ACTIVE

    def can_spend(
        self,
        provider: ProviderName,
        estimated_usd: float,
        now: datetime | None = None,
    ) -> bool:
        """Return True iff the estimated spend fits inside all active caps.

        TODO(sebastian) — Milestone 1, Task 3b (see docs/MILESTONE_1_GUIDE.md):
        - Return False if self.hibernating is True or estimated_usd < 0.
        - Return False if total_daily_spend(now) + estimated_usd > global_daily_cap_usd.
        - Return False if hourly_spend(now) + estimated_usd > hourly_burst_cap_usd.
        - Return False if provider_daily_spend(provider, now) + estimated_usd > provider_cap.
          (If provider is missing from self.provider_caps, default its cap to 0.0.)
        - Otherwise return True.
        """
        
        if self.hibernating or estimated_usd < 0:
            return False
        
        if self.total_daily_spend(now) + estimated_usd > self.global_daily_cap_usd:
            return False
        
        if self.hourly_spend(now) + estimated_usd > self.hourly_burst_cap_usd:
            return False
        
        provider_cap = self.provider_caps.get(provider, 0.0)
        if self.provider_daily_spend(provider, now) + estimated_usd > provider_cap:
            return False
        
        return True
