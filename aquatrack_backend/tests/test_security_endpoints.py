"""Regression tests for closed debug/operational endpoints and OpenAPI gating."""

import os
import subprocess
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.api.deps import get_current_user
from app.core.database import get_db
from app.main import app
from app.models import User

BACKEND_ROOT = Path(__file__).resolve().parent.parent


def _make_user(db, email: str, role: str = "user") -> User:
    account = User(
        email=email,
        hashed_password="x",
        username=email.split("@")[0],
        full_name=email.split("@")[0],
        role=role,
        is_active=True,
        daily_goal_ml=2000,
    )
    db.add(account)
    db.commit()
    db.refresh(account)
    return account


@pytest.fixture
def accounts(db):
    return {
        "super": _make_user(db, "sec-super@aquatrack.vn", "super_admin"),
        "ops": _make_user(db, "sec-ops@aquatrack.vn", "operations"),
        "support": _make_user(db, "sec-sup@aquatrack.vn", "support"),
        "plain": _make_user(db, "sec-plain@example.com", "user"),
    }


@pytest.fixture
def as_role(db, accounts):
    def _client(key: str) -> TestClient:
        app.dependency_overrides[get_db] = lambda: db
        app.dependency_overrides[get_current_user] = lambda: accounts[key]
        return TestClient(app)

    yield _client
    app.dependency_overrides.clear()


def test_debug_user_route_is_removed(db, user):
    paths = [getattr(route, "path", "") for route in app.routes]
    assert not any("debug-user" in p for p in paths)

    app.dependency_overrides[get_db] = lambda: db
    try:
        res = TestClient(app).get(f"/api/v1/auth/debug-user/{user.email}")
    finally:
        app.dependency_overrides.clear()

    assert res.status_code == 404
    assert res.json() == {"detail": "Not Found"}


@pytest.mark.parametrize("path", ["/metrics", "/health/detailed"])
def test_operational_endpoints_reject_anonymous(path):
    app.dependency_overrides.clear()
    res = TestClient(app).get(path)
    assert res.status_code in (401, 403)


@pytest.mark.parametrize("path", ["/metrics", "/health/detailed"])
def test_operational_endpoints_forbid_ordinary_user(as_role, path):
    res = as_role("plain").get(path)
    assert res.status_code == 403


@pytest.mark.parametrize("path", ["/metrics", "/health/detailed"])
@pytest.mark.parametrize("role_key", ["support", "ops", "super"])
def test_operational_endpoints_allow_staff(as_role, path, role_key):
    res = as_role(role_key).get(path)
    assert res.status_code == 200


def test_health_and_root_stay_public():
    app.dependency_overrides.clear()
    client = TestClient(app)

    health = client.get("/health")
    assert health.status_code == 200
    assert health.json()["status"] == "ok"

    root = client.get("/")
    assert root.status_code == 200


def test_openapi_disabled_outside_development():
    script = (
        "from fastapi.testclient import TestClient\n"
        "from app.main import app\n"
        "assert app.openapi_url is None, f'expected None, got {app.openapi_url!r}'\n"
        "assert app.docs_url is None\n"
        "assert app.redoc_url is None\n"
        "res = TestClient(app).get('/openapi.json')\n"
        "assert res.status_code == 404, f'expected 404, got {res.status_code}'\n"
    )
    env = {
        **os.environ,
        "ENVIRONMENT": "production",
        "DATABASE_URL": "sqlite:///:memory:",
        "PYTHONUTF8": "1",
    }
    proc = subprocess.run(
        [sys.executable, "-c", script],
        cwd=str(BACKEND_ROOT),
        env=env,
        capture_output=True,
        text=True,
        check=False,
    )
    assert proc.returncode == 0, proc.stderr or proc.stdout
