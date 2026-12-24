"""Tests for the unified evidence-based daily drink goal formula (ADR-0012)."""

import json
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.api.deps import get_current_user
from app.core.database import get_db
from app.core.security import get_current_user_id
from app.main import app
from app.services.onboarding_service import OnboardingService
from app.services.water_formula_service import (
    ActivityLevel,
    Gender,
    HealthCondition,
    JobType,
    UserWaterProfile,
    VeggieIntake,
    WaterFormulaService,
)
from app.services.water_goal import calculate_water_goal

VECTORS_PATH = (
    Path(__file__).resolve().parent.parent.parent / "docs" / "water-goal-vectors.json"
)
VECTORS = json.loads(VECTORS_PATH.read_text(encoding="utf-8"))["vectors"]


@pytest.mark.parametrize("case", VECTORS, ids=[v["name"] for v in VECTORS])
def test_shared_water_goal_vectors(case):
    inp = case["input"]
    result = calculate_water_goal(
        gender=inp["gender"],
        age=inp["age"],
        weight_kg=inp["weight_kg"],
        activity_level=inp["activity_level"],
        job_type=inp["job_type"],
        health_conditions=inp["health_conditions"],
    )
    assert result.total_ml == case["expected_ml"]
    assert result.needs_medical_advice is case["needs_medical_advice"]
    assert len(result.breakdown) >= 1
    assert result.breakdown[0].id == "base"

    # OnboardingService must return the exact same total.
    onboarding_ml = OnboardingService.calculate_daily_goal(
        gender=inp["gender"],
        age=inp["age"],
        height=170,
        weight=inp["weight_kg"],
        activity_level=inp["activity_level"],
        job_type=inp["job_type"],
        health_conditions=inp["health_conditions"],
        veggie_intake="medium",
        coffee_cups_per_day=3,
        alcohol_units_per_day=2,
    )
    assert onboarding_ml == case["expected_ml"]


def test_diet_fields_do_not_change_goal():
    baseline = OnboardingService.calculate_daily_goal(
        gender="male",
        age=28,
        height=168,
        weight=75.0,
        activity_level="active",
        job_type="mixed",
        health_conditions=["none"],
        veggie_intake="low",
        coffee_cups_per_day=0,
        alcohol_units_per_day=0,
    )
    heavy_diet = OnboardingService.calculate_daily_goal(
        gender="male",
        age=28,
        height=168,
        weight=75.0,
        activity_level="active",
        job_type="mixed",
        health_conditions=["diabetes", "hypertension", "gout"],
        veggie_intake="high",
        coffee_cups_per_day=6,
        alcohol_units_per_day=5,
    )
    assert heavy_diet == baseline


def test_water_formula_service_delegates_and_fixes_kidney_warning():
    profile = UserWaterProfile(
        gender=Gender.FEMALE,
        age=42,
        height=160,
        weight=70.0,
        activity_level=ActivityLevel.VERY_ACTIVE,
        job_type=JobType.OUTDOOR,
        health_conditions=[HealthCondition.NEUROLOGICAL],
        veggie_intake=VeggieIntake.HIGH,
        coffee_cups_per_day=4,
        alcohol_units_per_day=2,
    )
    res = WaterFormulaService.calculate_daily_water(profile)
    assert res.total_ml == 1600
    assert res.has_warnings is True
    assert res.warning_message is not None
    assert "bệnh thận" in res.warning_message.lower()
    assert "thần kinh" not in res.warning_message.lower()
    assert res.veggie_add == 0
    assert res.coffee_add == 0
    assert res.alcohol_add == 0


def test_partial_profile_update_preserves_saved_fields(db, user):
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: user.id
    client = TestClient(app)
    try:
        # Initial full onboarding save.
        full = client.put(
            "/api/v1/users/profile",
            json={
                "gender": "female",
                "age": 32,
                "height": 162,
                "weight": 55.0,
                "activity_level": "active",
                "job_type": "field",
                "health_conditions": ["pregnant"],
                "veggie_intake": "high",
                "coffee_cups_per_day": 2,
                "alcohol_units_per_day": 1,
            },
        )
        assert full.status_code == 200

        # Partial update: change only weight.
        partial = client.put("/api/v1/users/profile", json={"weight": 70.0})
        assert partial.status_code == 200
        body = partial.json()

        assert body["weight"] == 70.0
        assert body["gender"] == "female"
        assert body["age"] == 32
        assert body["height"] == 162
        assert body["activity_level"] == "active"
        assert body["job_type"] == "field"
        assert body["health_conditions"] == ["pregnant"]
        assert body["veggie_intake"] == "high"
        assert body["coffee_cups_per_day"] == 2
        assert body["alcohol_units_per_day"] == 1

        expected = calculate_water_goal(
            gender="female",
            age=32,
            weight_kg=70.0,
            activity_level="active",
            job_type="field",
            health_conditions=["pregnant"],
        ).total_ml
        assert body["daily_goal_ml"] == expected
        assert body["calculated_daily_goal_ml"] == expected

        # Partial update with alias values (as sent by edit_body_info_screen).
        alias_update = client.put(
            "/api/v1/users/profile",
            json={"activity_level": "very_active", "job_type": "outdoor"},
        )
        assert alias_update.status_code == 200
        alias_body = alias_update.json()
        assert alias_body["gender"] == "female"
        assert alias_body["weight"] == 70.0
        assert (
            alias_body["daily_goal_ml"]
            == calculate_water_goal(
                gender="female",
                age=32,
                weight_kg=70.0,
                activity_level="athlete",
                job_type="field",
                health_conditions=["pregnant"],
            ).total_ml
        )
    finally:
        app.dependency_overrides.clear()


def test_water_profile_endpoints_use_new_formula_and_kidney_label(db, user):
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user] = lambda: user
    client = TestClient(app)
    try:
        enums = client.get("/api/v1/water-profile/enums")
        assert enums.status_code == 200
        conditions = enums.json()["health_conditions"]
        assert conditions["kidney"] == "Bệnh thận"
        assert "neurological" not in conditions

        updated = client.put(
            "/api/v1/water-profile/",
            json={
                "gender": "male",
                "age": 28,
                "height": 175,
                "weight": 100.0,
                "activity_level": "athlete",
                "job_type": "sport",
                "health_conditions": ["none"],
                "veggie_intake": "mid",
                "coffee_cups_per_day": 2,
                "alcohol_units_per_day": 0,
            },
        )
        assert updated.status_code == 200
        assert updated.json()["calculated_daily_goal_ml"] == 3200

        calc = client.post("/api/v1/water-profile/calculate")
        assert calc.status_code == 200
        calc_body = calc.json()
        assert calc_body["total_ml"] == 3200
        assert calc_body["has_warnings"] is False
        assert calc_body["breakdown"]["coffee_add"] == 0
        assert calc_body["breakdown"]["veggie_add"] == 0
    finally:
        app.dependency_overrides.clear()


@pytest.mark.parametrize("bad_age", [9, 101])
def test_profile_update_rejects_age_outside_10_to_100(db, user, bad_age):
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: user.id
    client = TestClient(app)
    try:
        res = client.put("/api/v1/users/profile", json={"age": bad_age})
        assert res.status_code == 422
    finally:
        app.dependency_overrides.clear()


@pytest.mark.parametrize("ok_age", [10, 100])
def test_profile_update_accepts_age_bounds_10_and_100(db, user, ok_age):
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: user.id
    client = TestClient(app)
    try:
        res = client.put("/api/v1/users/profile", json={"age": ok_age})
        assert res.status_code == 200
        assert res.json()["age"] == ok_age
    finally:
        app.dependency_overrides.clear()
