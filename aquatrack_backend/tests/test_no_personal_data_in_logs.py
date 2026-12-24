"""Server output is kept by the host, so it must not carry who a user is."""

from fastapi.testclient import TestClient

from app.core.database import get_db
from app.main import app


def test_sign_up_sign_in_and_profile_print_nothing_personal(db, capfd, caplog):
    app.dependency_overrides[get_db] = lambda: db
    client = TestClient(app)
    account = {
        "email": "private.person@example.com",
        "password": "Correct-horse-9",
        "username": "privateperson",
        "full_name": "Private Person",
    }
    try:
        created = client.post("/api/v1/auth/register", json=account)
        assert created.status_code == 200
        client.post("/api/v1/auth/register", json=account)  # already taken
        login = client.post(
            "/api/v1/auth/login",
            json={"email": account["email"], "password": account["password"]},
        )
        headers = {"Authorization": f"Bearer {login.json()['access_token']}"}
        client.put(
            "/api/v1/users/profile",
            json={"weight": 71.5, "health_conditions": ["kidney"]},
            headers=headers,
        )
        assert client.get("/api/v1/users/profile", headers=headers).status_code == 200
    finally:
        app.dependency_overrides.clear()

    out, err = capfd.readouterr()
    text = (out + err + caplog.text).lower()
    for secret in (
        "private.person",
        "privateperson",
        "correct-horse",
        "71.5",
        "kidney",
    ):
        assert secret not in text
