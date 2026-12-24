"""Tests for intake liquid-type validation and shared hydration factors."""

import pytest
from fastapi.testclient import TestClient

from app.core.database import get_db
from app.core.security import get_current_user_id
from app.main import app
from app.schemas.intake_log import HYDRATION_FACTORS, IntakeLogUpdate


@pytest.fixture
def intake_client(db, user):
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: user.id
    yield TestClient(app)
    app.dependency_overrides.clear()


def test_create_smoothie_log_uses_0_85_hydration_factor(intake_client):
    res = intake_client.post(
        "/api/v1/intake/",
        json={"volume_ml": 500, "liquid_type": "smoothie"},
    )
    assert res.status_code == 201
    log = res.json()["intake_log"]
    assert log["liquid_type"] == "smoothie"
    assert log["hydration_factor"] == 0.85
    assert log["effective_volume_ml"] == 425


def test_update_log_to_smoothie_uses_0_85_hydration_factor(intake_client):
    created = intake_client.post(
        "/api/v1/intake/",
        json={"volume_ml": 400, "liquid_type": "water"},
    )
    assert created.status_code == 201
    log_id = created.json()["intake_log"]["id"]

    updated = intake_client.put(
        f"/api/v1/intake/{log_id}",
        json={"liquid_type": "smoothie"},
    )
    assert updated.status_code == 200
    body = updated.json()
    assert body["liquid_type"] == "smoothie"
    assert body["hydration_factor"] == 0.85
    assert body["effective_volume_ml"] == 340


def test_unknown_liquid_type_rejected_on_create_and_update(intake_client):
    bad_create = intake_client.post(
        "/api/v1/intake/",
        json={"volume_ml": 250, "liquid_type": "soda"},
    )
    assert bad_create.status_code == 422

    created = intake_client.post(
        "/api/v1/intake/",
        json={"volume_ml": 250, "liquid_type": "water"},
    )
    assert created.status_code == 201
    log_id = created.json()["intake_log"]["id"]

    bad_update = intake_client.put(
        f"/api/v1/intake/{log_id}",
        json={"liquid_type": "soda"},
    )
    assert bad_update.status_code == 422


def test_update_permits_omitted_liquid_type_and_rejects_explicit_null(intake_client):
    assert IntakeLogUpdate(volume_ml=300).liquid_type is None

    created = intake_client.post(
        "/api/v1/intake/",
        json={"volume_ml": 200, "liquid_type": "juice"},
    )
    assert created.status_code == 201
    log_id = created.json()["intake_log"]["id"]

    updated = intake_client.put(
        f"/api/v1/intake/{log_id}",
        json={"volume_ml": 300},
    )
    assert updated.status_code == 200
    body = updated.json()
    assert body["liquid_type"] == "juice"
    assert body["hydration_factor"] == 0.9
    assert body["effective_volume_ml"] == 270

    null_liquid = intake_client.put(
        f"/api/v1/intake/{log_id}",
        json={"liquid_type": None},
    )
    assert null_liquid.status_code == 422

    null_volume = intake_client.put(
        f"/api/v1/intake/{log_id}",
        json={"volume_ml": None},
    )
    assert null_volume.status_code == 422


def test_hydration_factors_match_evidence_based_table():
    assert HYDRATION_FACTORS == {
        "water": 1.0,
        "tea": 1.0,
        "coffee": 1.0,
        "juice": 0.9,
        "smoothie": 0.85,
        "sports_drink": 1.0,
        "other": 0.9,
    }


def test_mcp_server_liquid_types_include_smoothie():
    from mcp_server.server import _LIQUID_TYPES, log_water

    assert set(_LIQUID_TYPES) == set(HYDRATION_FACTORS)
    assert "smoothie" in (log_water.__doc__ or "")
