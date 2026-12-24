"""Pure, evidence-based daily drink goal calculation (ADR-0012).

Computes a daily DRINKS target (ml, excluding water from food) with no database
access. Both OnboardingService and WaterFormulaService delegate here so every
backend path produces the exact same number as the Flutter preview.
"""

import math
from dataclasses import dataclass
from typing import Dict, Iterable, Optional, Tuple

# EFSA fluid Adequate Intakes (drinks only, ~80% of total water AI; valid for
# moderate ambient temperature and PAL 1.6) — Gandy 2015, Table 1
# (https://pmc.ncbi.nlm.nih.gov/articles/PMC4473081/).
EFSA_ADULT_MALE_ML = 2000
EFSA_ADULT_FEMALE_ML = 1600
EFSA_CHILD_9_13_MALE_ML = 1600
EFSA_CHILD_9_13_FEMALE_ML = 1500
EFSA_CHILD_4_8_ML = 1200
EFSA_ADULT_MIN_AGE = 14
EFSA_CHILD_9_13_MIN_AGE = 9
EFSA_PREGNANCY_ADD_ML = 300
EFSA_LACTATION_ADD_ML = 700
EFSA_BASELINE_PAL = 1.6

# Weight and activity slopes from Yamada et al. 2022, Science, Eq. 1
# (https://doi.org/10.1126/science.abm8668), scaled by 0.68 = 0.85 (share of
# water turnover from food and drink, Yamada) x 0.80 (share from drinks, EFSA):
# 14.34 * 0.68 = 9.7512 -> 9.75; 1076 * 0.68 = 731.68 -> 730.
WEIGHT_SLOPE_ML_PER_KG = 9.75
ACTIVITY_SLOPE_ML_PER_PAL = 730.0

# Product judgement: reference adult weights, PAL cap, hot/humid Vietnam
# climate allowance, rounding step, and adult goal clamp.
REF_WEIGHT_MALE_KG = 70.0
REF_WEIGHT_OTHER_KG = 60.0
MAX_PAL = 2.4
CLIMATE_ALLOWANCE_ML = 300
ADULT_MIN_GOAL_ML = 1500
ADULT_MAX_GOAL_ML = 4000
ROUND_STEP_ML = 50

# Product judgement: Physical Activity Level (PAL) mapped to activity answers.
ACTIVITY_PAL: Dict[str, float] = {
    "sedentary": 1.4,
    "light": 1.5,
    "moderate": 1.6,
    "active": 1.8,
    "athlete": 2.1,
}
DEFAULT_ACTIVITY = "moderate"

# Product judgement: occupational PAL increment added to activity PAL.
JOB_PAL_INCREMENT: Dict[str, float] = {
    "office": 0.0,
    "mixed": 0.05,
    "field": 0.1,
    "manual": 0.3,
    "sport": 0.3,
}
DEFAULT_JOB = "office"

# Alias maps unifying onboarding IDs and legacy /water-profile enum values.
ACTIVITY_ALIASES: Dict[str, str] = {
    "very_active": "athlete",
}
JOB_ALIASES: Dict[str, str] = {
    "outdoor": "field",
}
HEALTH_ALIASES: Dict[str, str] = {
    # Legacy schema mistranslated "Bệnh thận" (kidney) as "neurological".
    "neurological": "kidney",
}
VEGGIE_ALIASES: Dict[str, str] = {
    "medium": "mid",
}

MEDICAL_ADVICE_CONDITIONS = frozenset({"kidney", "heart"})


@dataclass(frozen=True)
class BreakdownPart:
    """Single named contribution (ml) to the computed daily drink goal."""

    id: str
    ml: int


@dataclass(frozen=True)
class WaterGoalResult:
    """Computed daily drink target with transparent breakdown and medical flag."""

    total_ml: int
    breakdown: Tuple[BreakdownPart, ...]
    needs_medical_advice: bool


def _raw_id(value: object) -> str:
    if value is None:
        return ""
    if hasattr(value, "value"):
        value = value.value
    return str(value).strip().lower()


def normalize_activity_level(value: object) -> str:
    key = _raw_id(value)
    key = ACTIVITY_ALIASES.get(key, key)
    return key if key in ACTIVITY_PAL else DEFAULT_ACTIVITY


def normalize_job_type(value: object) -> str:
    key = _raw_id(value)
    key = JOB_ALIASES.get(key, key)
    return key if key in JOB_PAL_INCREMENT else DEFAULT_JOB


def normalize_veggie_intake(value: object) -> str:
    key = _raw_id(value)
    key = VEGGIE_ALIASES.get(key, key)
    return key if key in ("low", "mid", "high") else "mid"


def normalize_health_conditions(values: Optional[Iterable[object]]) -> Tuple[str, ...]:
    if not values:
        return ()
    if isinstance(values, str):
        values = [values]
    normalized = []
    for item in values:
        key = _raw_id(item)
        if not key:
            continue
        normalized.append(HEALTH_ALIASES.get(key, key))
    return tuple(normalized)


def needs_medical_advice(health_conditions: Optional[Iterable[object]]) -> bool:
    """Kidney or heart disease: the amount to drink is the doctor's call."""
    return bool(
        MEDICAL_ADVICE_CONDITIONS & set(normalize_health_conditions(health_conditions))
    )


def _round_nearest_50_half_up(value: float) -> int:
    # Snap tiny IEEE-754 representation drift (e.g. 3624.9999999999995) before
    # half-up rounding so exact .5 multiples of 50 always round up.
    snapped = round(value, 6)
    return math.floor((snapped / ROUND_STEP_ML) + 0.5) * ROUND_STEP_ML


def _round_half_up_signed(value: float) -> int:
    snapped = round(value, 6)
    magnitude = math.floor(abs(snapped) + 0.5)
    return -magnitude if snapped < 0 else magnitude


def _base_for_age_and_sex(age: int, is_male: bool) -> int:
    if age >= EFSA_ADULT_MIN_AGE:
        return EFSA_ADULT_MALE_ML if is_male else EFSA_ADULT_FEMALE_ML
    if age >= EFSA_CHILD_9_13_MIN_AGE:
        return EFSA_CHILD_9_13_MALE_ML if is_male else EFSA_CHILD_9_13_FEMALE_ML
    return EFSA_CHILD_4_8_ML


def calculate_water_goal(
    *,
    gender: Optional[object],
    age: int,
    weight_kg: float,
    activity_level: Optional[object] = DEFAULT_ACTIVITY,
    job_type: Optional[object] = DEFAULT_JOB,
    health_conditions: Optional[Iterable[object]] = None,
) -> WaterGoalResult:
    """Calculate daily DRINKS target (ml) from body, activity, and health inputs."""
    is_male = _raw_id(gender) == "male"
    conditions = set(normalize_health_conditions(health_conditions))
    follows_doctor = needs_medical_advice(health_conditions)

    base = _base_for_age_and_sex(age, is_male)

    # Kidney/heart disease (any age) and children (<14) use the plain EFSA base
    # with no personal adjustments and no 1500 ml adult floor.
    if follows_doctor or age < EFSA_ADULT_MIN_AGE:
        return WaterGoalResult(
            total_ml=base,
            breakdown=(BreakdownPart("base", base),),
            needs_medical_advice=follows_doctor,
        )

    act_key = normalize_activity_level(activity_level)
    job_key = normalize_job_type(job_type)
    pal = min(MAX_PAL, round(ACTIVITY_PAL[act_key] + JOB_PAL_INCREMENT[job_key], 2))

    ref_weight = REF_WEIGHT_MALE_KG if is_male else REF_WEIGHT_OTHER_KG
    weight_adj = (weight_kg - ref_weight) * WEIGHT_SLOPE_ML_PER_KG
    activity_adj = round((pal - EFSA_BASELINE_PAL) * ACTIVITY_SLOPE_ML_PER_PAL, 6)

    personal_delta = weight_adj + activity_adj
    personal_body = max(float(base), base + personal_delta)
    raw_total = personal_body + CLIMATE_ALLOWANCE_ML

    parts = [BreakdownPart("base", base)]
    if personal_delta > 0:
        weight_ml = _round_half_up_signed(weight_adj)
        activity_ml = _round_half_up_signed(activity_adj)
        if weight_ml != 0:
            parts.append(BreakdownPart("weight", weight_ml))
        if activity_ml != 0:
            parts.append(BreakdownPart("activity", activity_ml))

    parts.append(BreakdownPart("climate", CLIMATE_ALLOWANCE_ML))

    if "lactating" in conditions:
        raw_total += EFSA_LACTATION_ADD_ML
        parts.append(BreakdownPart("lactating", EFSA_LACTATION_ADD_ML))
    elif "pregnant" in conditions:
        raw_total += EFSA_PREGNANCY_ADD_ML
        parts.append(BreakdownPart("pregnant", EFSA_PREGNANCY_ADD_ML))

    rounded = _round_nearest_50_half_up(raw_total)
    total_ml = max(ADULT_MIN_GOAL_ML, min(ADULT_MAX_GOAL_ML, rounded))

    return WaterGoalResult(
        total_ml=total_ml,
        breakdown=tuple(parts),
        needs_medical_advice=False,
    )
