from datetime import datetime
from typing import Any, Dict, Optional

from app.services.water_goal import calculate_water_goal

_ONBOARDING_DEFAULTS: Dict[str, Any] = {
    "gender": "male",
    "age": 28,
    "height": 168,
    "weight": 60.0,
    "activity_level": "moderate",
    "job_type": "office",
    "veggie_intake": "mid",
    "coffee_cups_per_day": 1,
    "alcohol_units_per_day": 0,
}


class OnboardingService:
    """Service for updating user body info and computing the daily drink goal."""

    @staticmethod
    def calculate_daily_goal(
        gender: str,
        age: int,
        height: int,
        weight: float,
        activity_level: str,
        job_type: str,
        health_conditions: list,
        veggie_intake: str = "mid",
        coffee_cups_per_day: int = 0,
        alcohol_units_per_day: int = 0,
    ) -> int:
        """Compute daily drinks goal (ml) using the shared evidence-based formula."""
        del height, veggie_intake, coffee_cups_per_day, alcohol_units_per_day
        return calculate_water_goal(
            gender=gender,
            age=age,
            weight_kg=weight,
            activity_level=activity_level,
            job_type=job_type,
            health_conditions=health_conditions,
        ).total_ml

    @staticmethod
    def validate_onboarding_data(
        data: Dict[str, Any], existing_user: Optional[Any] = None
    ) -> Dict[str, Any]:
        """Clean onboarding data without overwriting saved values on partial updates.

        For each body field, precedence is: incoming value > existing_user's
        saved value > default.
        """
        cleaned = dict(data)

        incoming_health = cleaned.get("health_conditions")
        if incoming_health is not None:
            if isinstance(incoming_health, str):
                cleaned["health_conditions"] = [incoming_health]
            elif len(incoming_health) == 0:
                cleaned["health_conditions"] = ["none"]
        else:
            saved_health = (
                getattr(existing_user, "health_conditions", None)
                if existing_user is not None
                else None
            )
            if saved_health:
                cleaned["health_conditions"] = list(saved_health)
            else:
                cleaned["health_conditions"] = ["none"]

        for key, default_value in _ONBOARDING_DEFAULTS.items():
            incoming_value = cleaned.get(key)
            if incoming_value is not None:
                continue
            saved_value = (
                getattr(existing_user, key, None) if existing_user is not None else None
            )
            cleaned[key] = saved_value if saved_value is not None else default_value

        return cleaned

    @staticmethod
    def update_user_with_onboarding(user, onboarding_data: Dict[str, Any]):
        """Update user with onboarding/body info and recalculate the daily goal."""
        clean_data = OnboardingService.validate_onboarding_data(
            onboarding_data, existing_user=user
        )

        # Persist incoming values and fill defaults only where user had no value.
        for key, value in clean_data.items():
            if hasattr(user, key):
                setattr(user, key, value)

        calculated_goal = OnboardingService.calculate_daily_goal(
            gender=clean_data["gender"],
            age=clean_data["age"],
            height=clean_data["height"],
            weight=clean_data["weight"],
            activity_level=clean_data["activity_level"],
            job_type=clean_data["job_type"],
            health_conditions=clean_data["health_conditions"],
            veggie_intake=clean_data["veggie_intake"],
            coffee_cups_per_day=clean_data["coffee_cups_per_day"],
            alcohol_units_per_day=clean_data["alcohol_units_per_day"],
        )

        user.calculated_daily_goal_ml = calculated_goal
        user.daily_goal_ml = calculated_goal
        user.profile_complete = True
        user.formula_last_updated = datetime.utcnow()

        return user
