from datetime import datetime, timedelta, timezone
from typing import Dict, Optional

from pydantic import BaseModel, Field, field_validator, model_validator

from app.core.config import settings
from app.core.time_utils import now_utc, to_utc

# Single source of truth for accepted liquid types and their hydration factors.
# Regular tea, coffee, and sports drink match water (Killer et al. 2014, PLoS
# ONE; Maughan et al. 2016, AJCN). Juice (0.9), smoothie (0.85), and other
# (0.9) are approximations of each drink's water content.
HYDRATION_FACTORS: Dict[str, float] = {
    "water": 1.0,
    "tea": 1.0,
    "coffee": 1.0,
    "juice": 0.9,
    "smoothie": 0.85,
    "sports_drink": 1.0,
    "other": 0.9,
}

# As long as a sign-in lasts without a connection, so drinks logged offline are
# never too old to be accepted.
MAX_LOGGED_AT_PAST = timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)


def _validate_liquid_type(value: str) -> str:
    if value not in HYDRATION_FACTORS:
        raise ValueError(f'Liquid type must be one of: {", ".join(HYDRATION_FACTORS)}')
    return value


class IntakeLogCreate(BaseModel):
    """Schema for creating intake log"""

    volume_ml: int = Field(..., ge=1, le=5000)
    liquid_type: str = Field("water", max_length=20)
    temperature: Optional[str] = Field(None, pattern="^(cold|room|warm|hot)$")
    location: Optional[str] = Field(None, max_length=50)
    mood_before: Optional[str] = Field(None, max_length=20)
    source: str = Field("manual", max_length=20)
    client_log_id: Optional[str] = Field(
        None, min_length=8, max_length=64, pattern=r"^[A-Za-z0-9_-]+$"
    )
    logged_at: Optional[datetime] = None

    @field_validator("liquid_type")
    @classmethod
    def validate_liquid_type(cls, v: str) -> str:
        return _validate_liquid_type(v)

    @field_validator("logged_at")
    @classmethod
    def validate_logged_at(cls, v: Optional[datetime]) -> Optional[datetime]:
        if v is None:
            return None
        if v.tzinfo is None or v.utcoffset() is None:
            raise ValueError("logged_at must include a timezone offset")
        dt_utc = v.astimezone(timezone.utc)
        now = now_utc()
        if dt_utc < now - MAX_LOGGED_AT_PAST:
            raise ValueError(
                f"logged_at cannot be older than {MAX_LOGGED_AT_PAST.days} days"
            )
        # A phone clock that runs fast must not cost the user their drink.
        return min(dt_utc, now)


class IntakeLogUpdate(BaseModel):
    """Schema for updating intake log"""

    volume_ml: Optional[int] = Field(None, ge=1, le=5000)
    liquid_type: Optional[str] = Field(None, max_length=20)
    temperature: Optional[str] = Field(None, pattern="^(cold|room|warm|hot)$")
    location: Optional[str] = Field(None, max_length=50)
    mood_after: Optional[str] = Field(None, max_length=20)

    @field_validator("liquid_type")
    @classmethod
    def validate_liquid_type(cls, v: Optional[str]) -> Optional[str]:
        if v is None:
            return v
        return _validate_liquid_type(v)

    @model_validator(mode="after")
    def reject_explicit_nulls(self) -> "IntakeLogUpdate":
        if "volume_ml" in self.model_fields_set and self.volume_ml is None:
            raise ValueError("volume_ml cannot be null")
        if "liquid_type" in self.model_fields_set and self.liquid_type is None:
            raise ValueError("liquid_type cannot be null")
        return self


class IntakeLogResponse(BaseModel):
    """Schema for intake log response"""

    id: str
    client_log_id: Optional[str] = None
    user_id: str
    volume_ml: int
    liquid_type: str
    hydration_factor: float
    effective_volume_ml: int
    xp_earned: int
    bonus_xp: int
    logged_at: datetime
    created_at: datetime
    temperature: Optional[str]
    location: Optional[str]
    mood_before: Optional[str]
    mood_after: Optional[str]
    source: str
    device_info: Optional[str]
    is_validated: bool
    confidence_score: Optional[float]

    @field_validator("logged_at", "created_at", mode="after")
    @classmethod
    def ensure_utc(cls, v: datetime) -> datetime:
        return to_utc(v)

    class Config:
        from_attributes = True
