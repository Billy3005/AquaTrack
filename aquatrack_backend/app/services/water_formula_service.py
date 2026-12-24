"""Water Formula Service — delegates daily drink goal calculation to water_goal.

Keeps the /water-profile enums, dataclasses, and response shape working while
using the single evidence-based formula in app/services/water_goal.py.
"""

from dataclasses import dataclass
from enum import Enum
from typing import Dict, List, Optional

from app.services.water_goal import calculate_water_goal


class Gender(str, Enum):
    MALE = "male"
    FEMALE = "female"
    OTHER = "other"


class ActivityLevel(str, Enum):
    SEDENTARY = "sedentary"
    LIGHT = "light"
    MODERATE = "moderate"
    ACTIVE = "active"
    ATHLETE = "athlete"
    VERY_ACTIVE = "very_active"  # Legacy alias for athlete


class JobType(str, Enum):
    OFFICE = "office"
    MIXED = "mixed"
    FIELD = "field"
    OUTDOOR = "outdoor"  # Legacy alias for field
    MANUAL = "manual"
    SPORT = "sport"


class HealthCondition(str, Enum):
    NONE = "none"
    DIABETES = "diabetes"
    HYPERTENSION = "hypertension"
    KIDNEY = "kidney"
    NEUROLOGICAL = "neurological"  # Legacy alias for kidney (mistranslated "Bệnh thận")
    HEART = "heart"
    PREGNANT = "pregnant"
    LACTATING = "lactating"
    GOUT = "gout"


class VeggieIntake(str, Enum):
    LOW = "low"
    MID = "mid"
    MEDIUM = "medium"  # Legacy alias for mid
    HIGH = "high"


@dataclass
class UserWaterProfile:
    """User profile data for water calculation"""

    # B1 - Body
    gender: Gender
    age: int
    height: int  # cm
    weight: float  # kg

    # B2 - Lifestyle
    activity_level: ActivityLevel
    job_type: JobType

    # B3 - Health (can select multiple)
    health_conditions: List[HealthCondition]

    # B4 - Diet (stored for compatibility; no longer alters the drink goal)
    veggie_intake: VeggieIntake
    coffee_cups_per_day: int
    alcohol_units_per_day: int


@dataclass
class WaterCalculationResult:
    """Result of water calculation with breakdown"""

    total_ml: int
    daily_goal_l: float
    daily_goal_cups: int

    # Legacy breakdown fields preserved for /water-profile API compatibility.
    base_ml: int
    activity_add: int
    job_add: int
    health_add: int
    veggie_add: int
    coffee_add: int
    alcohol_add: int

    # Medical advice flag for kidney / heart disease
    has_warnings: bool
    warning_message: Optional[str]


MEDICAL_ADVICE_MESSAGE_VI = (
    "Con số này chỉ là mức tham khảo chung cho người khỏe mạnh, không phải "
    "giới hạn điều trị. Với bệnh thận hoặc tim mạch, hãy uống theo lượng nước "
    "bác sĩ của bạn chỉ định."
)


class WaterFormulaService:
    """Service to calculate daily drink intake using the shared water_goal formula."""

    @classmethod
    def calculate_daily_water(cls, profile: UserWaterProfile) -> WaterCalculationResult:
        """Calculate daily drink goal by delegating to water_goal.calculate_water_goal."""
        goal = calculate_water_goal(
            gender=profile.gender,
            age=profile.age,
            weight_kg=profile.weight,
            activity_level=profile.activity_level,
            job_type=profile.job_type,
            health_conditions=profile.health_conditions,
        )

        parts = {part.id: part.ml for part in goal.breakdown}
        # Fold EFSA base, weight delta, and climate into base_ml; activity_add
        # holds the combined PAL delta (activity + job). Diet and non-pregnancy
        # conditions no longer change the goal, so those legacy fields are 0.
        base_ml = (
            parts.get("base", 0) + parts.get("weight", 0) + parts.get("climate", 0)
        )
        activity_add = parts.get("activity", 0)
        health_add = parts.get("pregnant", 0) + parts.get("lactating", 0)

        daily_goal_l = round(goal.total_ml / 1000, 3)
        daily_goal_cups = round(goal.total_ml / 250)
        warning_message = (
            MEDICAL_ADVICE_MESSAGE_VI if goal.needs_medical_advice else None
        )

        return WaterCalculationResult(
            total_ml=goal.total_ml,
            daily_goal_l=daily_goal_l,
            daily_goal_cups=daily_goal_cups,
            base_ml=base_ml,
            activity_add=activity_add,
            job_add=0,
            health_add=health_add,
            veggie_add=0,
            coffee_add=0,
            alcohol_add=0,
            has_warnings=goal.needs_medical_advice,
            warning_message=warning_message,
        )

    @classmethod
    def validate_profile(cls, profile: UserWaterProfile) -> Dict[str, str]:
        """Validate user profile data, return dict of field errors"""
        errors = {}

        if not (0 < profile.age <= 120):
            errors["age"] = "Tuổi phải từ 1 đến 120"

        if not (130 <= profile.height <= 210):
            errors["height"] = "Chiều cao phải từ 130cm đến 210cm"

        if not (30 <= profile.weight <= 150):
            errors["weight"] = "Cân nặng phải từ 30kg đến 150kg"

        if not (0 <= profile.coffee_cups_per_day <= 10):
            errors["coffee_cups_per_day"] = "Số cốc cà phê phải từ 0 đến 10"

        if not (0 <= profile.alcohol_units_per_day <= 10):
            errors["alcohol_units_per_day"] = "Số đơn vị rượu bia phải từ 0 đến 10"

        return errors
