"""Averages and streaks shown on the Stats screen."""

from datetime import timedelta

import pytest
from fastapi.testclient import TestClient

from app.api.v1.endpoints import stats
from app.core.database import get_db
from app.core.security import get_current_user_id
from app.core.time_utils import user_now
from app.crud.intake_log import recompute_daily_summary
from app.main import app
from app.models.intake_log import IntakeLog
from app.models.user import User

TZ = "Asia/Ho_Chi_Minh"


@pytest.fixture
def client(db):
    stats._INSIGHT_CACHE.clear()
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: "u1"
    yield TestClient(app)
    app.dependency_overrides.clear()


def _history(db, *, days, per_day, ml, include_today=True, **fields):
    user = User(
        id="u1",
        email="u1@example.com",
        username="u1",
        hashed_password="x",
        timezone=TZ,
        **{"daily_goal_ml": 2000, **fields},
    )
    db.add(user)
    noon = user_now(TZ).replace(hour=12, minute=0, second=0, microsecond=0)
    for back in range(0 if include_today else 1, days):
        for n in range(per_day):
            db.add(
                IntakeLog(
                    user_id="u1",
                    volume_ml=ml,
                    liquid_type="water",
                    hydration_factor=1.0,
                    effective_volume_ml=ml,
                    logged_at=noon - timedelta(days=back, minutes=n),
                )
            )
    db.commit()
    for back in range(days):
        recompute_daily_summary(db, user, (noon - timedelta(days=back)).date())
    return user


def test_month_counts_every_drink_not_just_the_last_hundred(client, db):
    _history(db, days=40, per_day=8, ml=250)

    body = client.get("/api/v1/stats/dashboard").json()

    assert body["month"]["log_count"] == 240
    assert body["month"]["average_daily_ml"] == 2000
    assert body["month"]["days_with_intake"] == 30
    assert body["week"]["log_count"] == 56
    assert body["week"]["average_daily_ml"] == 2000


def test_streak_is_not_zero_before_today_is_finished(client, db):
    _history(db, days=5, per_day=8, ml=250, include_today=False)

    assert (
        client.get("/api/v1/stats/dashboard").json()["streaks"]["current_streak"] == 4
    )
    assert client.get("/api/v1/stats/streaks").json()["current_streak"] == 4


def test_insights_compare_with_the_users_own_goal(client, db):
    _history(db, days=3, per_day=8, ml=250, daily_goal_ml=3000)

    text = str(client.get("/api/v1/stats/insights").json())

    assert "Mục tiêu là 3.000 ml" in text and "Còn dưới mục tiêu" in text


def test_the_average_tile_and_the_insight_say_the_same_number(client, db):
    # Two finished days with drinks, five days without, and a small start today.
    _history(db, days=3, per_day=3, ml=250, include_today=False)
    db.add(
        IntakeLog(
            user_id="u1",
            volume_ml=100,
            liquid_type="water",
            hydration_factor=1.0,
            effective_volume_ml=100,
            logged_at=user_now(TZ),
        )
    )
    db.commit()

    tile = client.get("/api/v1/stats/goals/progress?days=7").json()["averages"]
    insight = str(client.get("/api/v1/stats/insights?days=7").json())

    assert tile["average_daily_intake_ml"] == 750
    assert "trung bình 750 ml" in insight


def test_insights_do_not_judge_the_amount_for_kidney_patients(client, db):
    _history(db, days=3, per_day=2, ml=250, health_conditions=["kidney"])

    assert "mục tiêu" not in str(client.get("/api/v1/stats/insights").json())
