from datetime import datetime
from typing import Dict, Optional

from pydantic import BaseModel, Field, field_validator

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


def _validate_liquid_type(value: str) -> str:
    if value not in HYDRATION_FACTORS:
        raise ValueError(f'Liquid type must be one of: {", ".join(HYDRATION_FACTORS)}')
    return value


class IntakeLogCreate(BaseModel):
    """Schema for creating intake log"""

    volume_ml: int = Field(..., ge=1, le=2000)
    liquid_type: str = Field("water", max_length=20)
    temperature: Optional[str] = Field(None, pattern="^(cold|room|warm|hot)$")
    location: Optional[str] = Field(None, max_length=50)
    mood_before: Optional[str] = Field(None, max_length=20)
    source: str = Field("manual", max_length=20)

    @field_validator("liquid_type")
    @classmethod
    def validate_liquid_type(cls, v: str) -> str:
        return _validate_liquid_type(v)


class IntakeLogUpdate(BaseModel):
    """Schema for updating intake log"""

    volume_ml: Optional[int] = Field(None, ge=1, le=2000)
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


class IntakeLogResponse(BaseModel):
    """Schema for intake log response"""

    id: str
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

    class Config:
        from_attributes = True
