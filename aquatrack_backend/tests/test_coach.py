"""The coach must talk about the user's own numbers, and never push water on
someone whose doctor decides how much they drink."""

from datetime import datetime, timedelta, timezone
from types import SimpleNamespace

import pytest
from fastapi.testclient import TestClient

from app.core.database import get_db
from app.core.security import get_current_user_id
from app.main import app
from app.models.conversation import ConversationSession
from app.models.intake_log import IntakeLog
from app.models.user import User
from app.services import ai_coach_service as coach
from app.services.ai_coach_service import (
    ASK_A_DOCTOR,
    AICoachService,
    CoachFacts,
    ai_coach_service,
    describe_facts,
    quick_replies_for,
    rule_based_reply,
)

URL = "/api/v1/coach/conversation"


def _user(db, user_id="u1", **fields):
    values = {"daily_goal_ml": 2600, "timezone": "Asia/Ho_Chi_Minh", **fields}
    user = User(
        id=user_id,
        email=f"{user_id}@example.com",
        username=user_id,
        hashed_password="x",
        **values,
    )
    db.add(user)
    db.commit()
    return user


def _drink(db, ml, when=None, user_id="u1"):
    db.add(
        IntakeLog(
            user_id=user_id,
            volume_ml=ml,
            liquid_type="water",
            hydration_factor=1.0,
            effective_volume_ml=ml,
            logged_at=when or datetime.now(timezone.utc),
        )
    )
    db.commit()


@pytest.fixture
def client(db):
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: "u1"
    yield TestClient(app)
    app.dependency_overrides.clear()


class FakeClaude:
    """Records each request and answers like the Messages API."""

    def __init__(self, answer="Bạn uống đều đấy.", stop_reason="end_turn", error=None):
        self.requests = []
        self.answer, self.stop_reason, self.error = answer, stop_reason, error
        self.messages = SimpleNamespace(create=self._create)

    def _create(self, **request):
        self.requests.append(request)
        if self.error:
            raise self.error
        return SimpleNamespace(
            stop_reason=self.stop_reason,
            content=[
                SimpleNamespace(type="thinking", thinking=""),
                SimpleNamespace(type="text", text=self.answer),
            ],
        )


@pytest.fixture
def claude(monkeypatch):
    fake = FakeClaude()
    monkeypatch.setattr(ai_coach_service, "anthropic_client", fake)
    return fake


def _send(client, text, session="s1", **extra):
    return client.post(
        f"{URL}/send", json={"content": text, "session_id": session, **extra}
    )


def test_the_model_gets_real_numbers_and_not_what_the_app_claims(client, db, claude):
    _user(db)
    _drink(db, 850)

    made_up = {"total_today": 1200, "daily_goal": 2000}
    response = _send(client, "Tiến độ thế nào?", context=made_up)

    assert response.status_code == 200
    assert response.json()["ai_response"]["content"] == "Bạn uống đều đấy."
    system = claude.requests[0]["system"]
    assert "850 ml" in system and "2.600 ml" in system and "còn 1.750 ml" in system
    assert "1200" not in system and "2000" not in system and "2.000" not in system
    # Newer models answer 400 to these.
    assert not {"temperature", "top_p", "top_k"} & set(claude.requests[0])


def test_the_model_sees_the_earlier_conversation_in_order(client, db, claude):
    _user(db)
    _send(client, "Mình tên Lan")
    _send(client, "Mình tên gì?")

    turns = claude.requests[1]["messages"]
    assert [(t["role"], t["content"]) for t in turns] == [
        ("user", "Mình tên Lan"),
        ("assistant", "Bạn uống đều đấy."),
        ("user", "Mình tên gì?"),
    ]


@pytest.mark.parametrize("condition", ["kidney", "heart", "neurological"])
def test_kidney_and_heart_patients_are_never_pushed(client, db, claude, condition):
    _user(db, health_conditions=[condition])
    _drink(db, 300)

    body = _send(client, "Mình nên uống bao nhiêu?").json()

    system = claude.requests[0]["system"]
    assert "bác sĩ chỉ định" in system
    assert "2.600" not in system and "còn " not in describe_facts(
        CoachFacts(300, 2600, 1, 10, follows_doctor=True)
    ).replace("còn thiếu", "")
    actions = [q["action"] for q in body["ai_response"]["quick_replies"]]
    assert not [a for a in actions if a.startswith("log_water")]


def test_falls_back_to_rules_and_does_not_log_the_message(client, db, claude, caplog):
    _user(db)
    _drink(db, 600)
    claude.error = RuntimeError("bí mật của tôi")
    ai_coach_service._last_alert.clear()

    body = _send(client, "bí mật của tôi").json()

    assert "600 ml" in body["ai_response"]["content"]
    assert "2.600 ml" in body["ai_response"]["content"]
    assert "RuntimeError" in caplog.text
    assert "bí mật" not in caplog.text


def test_a_dead_provider_alerts_once_an_hour(caplog):
    service = AICoachService()
    for _ in range(3):
        service._report_failure("anthropic", RuntimeError())
    assert [r.levelname for r in caplog.records].count("ERROR") == 1


def test_a_refusal_is_not_sent_on_to_another_provider(client, db, claude, monkeypatch):
    _user(db)
    claude.stop_reason = "refusal"
    monkeypatch.setattr(ai_coach_service, "openai_client", object())  # would crash

    body = _send(client, "...").json()

    assert body["ai_response"]["content"] == coach.UNANSWERABLE


@pytest.mark.parametrize(
    "total, goal, expected",
    [
        (0, 2600, "log_water:250"),
        (2470, 2600, "log_water:150"),
        (2590, 2600, "log_water:100"),
        (2600, 2600, None),
        (3200, 2600, None),
    ],
)
def test_suggested_glass_is_small_and_stops_at_the_goal(total, goal, expected):
    actions = [a for _, a in quick_replies_for("chào", CoachFacts(total, goal, 1, 10))]
    assert [a for a in actions if a.startswith("log_water")] == (
        [expected] if expected else []
    )


def test_rules_send_health_questions_to_a_doctor():
    facts = CoachFacts(500, 2000, 2, 10)
    for text in ("Mình bị sỏi thận thì sao?", "đang mang thai", "uống thuốc này"):
        assert rule_based_reply(text, facts) == ASK_A_DOCTOR


def test_rules_do_not_urge_drinking_late_at_night():
    reply = rule_based_reply("tiến độ", CoachFacts(500, 2000, 2, 22))
    assert "đừng uống dồn" in reply


def test_rules_do_not_mistake_every_question_for_a_greeting():
    # "nhiều" contains "hi", which used to count as "hi".
    reply = rule_based_reply(
        "mình đã uống nhiều chưa vậy", CoachFacts(500, 2000, 2, 10)
    )
    assert not reply.startswith("Chào")


def test_history_page_one_is_the_newest_in_time_order(client, db, claude):
    _user(db)
    for i in range(4):
        _send(client, f"tin {i}")

    first = client.get(f"{URL}/history?session_id=s1&limit=4").json()
    second = client.get(f"{URL}/history?session_id=s1&limit=4&page=2").json()

    said = [m["content"] for m in first["messages"] if m["message_type"] == "user"]
    assert said == ["tin 2", "tin 3"]
    assert [m["message_type"] for m in first["messages"]] == ["user", "ai"] * 2
    assert first["has_more"] and not second["has_more"]
    assert second["messages"][0]["content"] == "tin 0"


def test_the_latest_conversation_comes_first(client, db, claude):
    _user(db)
    _send(client, "cũ", session="old")
    db.query(ConversationSession).update(
        {"last_message_at": datetime.utcnow() - timedelta(days=1)}
    )
    db.commit()
    _send(client, "mới", session="new")

    sessions = client.get(f"{URL}/sessions?limit=1").json()["sessions"]
    assert [s["session_id"] for s in sessions] == ["new"]


def test_a_session_id_of_someone_else_opens_a_new_one(client, db, claude):
    _user(db)
    _user(db, "u2")
    db.add(ConversationSession(session_id="theirs", user_id="u2"))
    db.commit()

    body = _send(client, "chào", session="theirs").json()

    assert body["session_id"] != "theirs"


@pytest.mark.parametrize("text", ["", "   ", "x" * 2001])
def test_empty_and_huge_messages_are_rejected(client, db, claude, text):
    _user(db)
    assert _send(client, text).status_code == 422
    assert claude.requests == []
