"""Crash reports must reach Sentry without carrying anyone's data."""

import json

import pytest
import sentry_sdk
from fastapi import FastAPI, HTTPException, Request
from fastapi.testclient import TestClient
from sentry_sdk.transport import Transport
from sqlalchemy.exc import IntegrityError

from app.core.crash_reporting import init_crash_reporting, scrub_message

DSN = "https://public@o0.ingest.de.sentry.io/1"
SECRETS = ["an@example.com", "MatKhau123", "bearer-abc", "10.9.8.7", "than-hu", "72.5"]


class RecordingTransport(Transport):
    sent = []

    def capture_envelope(self, envelope):
        self.sent.append(envelope)


@pytest.fixture
def client():
    RecordingTransport.sent = []
    assert init_crash_reporting(DSN, transport=RecordingTransport)
    app = FastAPI()

    @app.post("/users/{user_id}/profile")
    async def profile(user_id: str, request: Request):
        body = await request.json()
        password = body["password"]  # noqa: F841 - a local that must not leak
        raise IntegrityError(
            "INSERT INTO users (email) VALUES (?)",
            {"email": body["email"], "hash": body["password"]},
            Exception(f"DETAIL: Key (email)=({body['email']}) already exists."),
        )

    @app.get("/broken")
    async def broken():
        # Built at run time: source lines around a crash are sent, values are not.
        raise HTTPException(500, detail="Failed for " + "@".join(["an", "example.com"]))

    @app.get("/missing")
    async def missing():
        raise HTTPException(404, detail="nope")

    yield TestClient(app, raise_server_exceptions=False)
    sentry_sdk.init()  # back to off for the rest of the suite


def _events():
    return [e for env in RecordingTransport.sent if (e := env.get_event())]


def test_crash_is_reported_without_user_data(client):
    response = client.post(
        "/users/u1/profile?email=an@example.com",
        json={
            "email": "an@example.com",
            "password": "MatKhau123",
            "condition": "than-hu",
            "weight": 72.5,
        },
        headers={"Authorization": "Bearer bearer-abc", "X-Forwarded-For": "10.9.8.7"},
    )
    assert response.status_code == 500

    events = _events()
    assert len(events) == 1
    assert events[0]["exception"]["values"][-1]["type"] == "IntegrityError"
    assert set(events[0]["request"]) <= {"method", "url"}
    payload = json.dumps(events[0], default=str)
    assert [s for s in SECRETS if s in payload] == []


def test_handled_500_is_reported_but_404_is_not(client):
    client.get("/missing")
    assert _events() == []
    client.get("/broken")
    assert len(_events()) == 1
    assert "an@example.com" not in json.dumps(_events(), default=str)


def test_off_without_a_dsn_and_safe_with_a_bad_one():
    assert init_crash_reporting("") is False
    assert init_crash_reporting("not-a-dsn") is False


@pytest.mark.parametrize(
    "raw, expected",
    [
        (
            "(psycopg2.errors.UniqueViolation) duplicate key\nDETAIL: x@y.vn",
            "(psycopg2.errors.UniqueViolation) duplicate key",
        ),
        (
            "invalid literal for int() with base 10: 'abc'",
            "invalid literal for int() with base 10: [removed]",
        ),
        ("no user an@example.com here", "no user [removed] here"),
        ("", ""),
    ],
)
def test_scrub_message(raw, expected):
    assert scrub_message(raw) == expected


def test_code_errors_keep_the_names_they_quote():
    message = "'NoneType' object has no attribute 'goal'"
    assert scrub_message(message, keep_quotes=True) == message
