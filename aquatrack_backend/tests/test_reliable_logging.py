"""Tests for Part 1 of ADR-0013: idempotent intake logging, user-local days,
late logged_at, delete/edit DailySummary recomputation, 5000 ml limit,
idempotent migration, sliding 30-day refresh rotation, and app 1.0.2 compat.
"""

from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

import pytest
from fastapi.testclient import TestClient
from jose import jwt
from sqlalchemy import create_engine, inspect, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import sessionmaker

from app.core import time_utils
from app.core.config import settings
from app.core.database import Base, _ensure_intake_log_columns, get_db
from app.core.security import create_refresh_token, get_current_user_id
from app.crud.intake_log import intake_log_crud
from app.main import app
from app.models.daily_summary import DailySummary
from app.models.intake_log import IntakeLog
from app.models.user import User
from app.schemas.intake_log import IntakeLogCreate
from app.services.streak_service import StreakService

VN_TZ = ZoneInfo("Asia/Ho_Chi_Minh")


def _make_user(db, uid: str, email: str, tz: str = "Asia/Ho_Chi_Minh") -> User:
    u = User(
        id=uid,
        email=email,
        hashed_password="x",
        username=uid,
        daily_goal_ml=2000,
        calculated_daily_goal_ml=2000,
        timezone=tz,
        total_xp=0,
        coins=100,
        coins_granted_up_to_level=1,
        current_streak=0,
        longest_streak=0,
    )
    db.add(u)
    db.commit()
    db.refresh(u)
    return u


def _client_for(db, user_id: str) -> TestClient:
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: user_id
    return TestClient(app)


def _freeze_utc(monkeypatch, dt_utc: datetime):
    """Freeze now_utc() across time_utils and every module that imported it."""
    import app.crud.intake_log as crud_intake
    import app.schemas.intake_log as schema_intake
    import app.services.friends_view_service as fvs
    import app.services.quest_service as qs

    fn = lambda: dt_utc  # noqa: E731
    monkeypatch.setattr(time_utils, "now_utc", fn)
    monkeypatch.setattr(schema_intake, "now_utc", fn)
    monkeypatch.setattr(crud_intake, "now_utc", fn)
    monkeypatch.setattr(qs, "now_utc", fn)
    monkeypatch.setattr(fvs, "now_utc", fn)


# ── Idempotency ──────────────────────────────────────────────────────────────


def test_same_client_log_id_twice_awards_nothing_twice(db, user):
    # Push user to 230 XP so the next +20 XP crosses Level 2 (250 XP -> +10 coins).
    user.total_xp = 230
    user.coins = 100
    user.coins_granted_up_to_level = 1
    db.commit()

    client = _client_for(db, user.id)
    try:
        payload = {
            "volume_ml": 500,
            "liquid_type": "water",
            "source": "quick_log",
            "client_log_id": "drink-uuid-0001",
        }
        first = client.post("/api/v1/intake/", json=payload)
        assert first.status_code == 201
        first_body = first.json()
        assert first_body["intake_log"]["client_log_id"] == "drink-uuid-0001"
        assert first_body["intake_log"]["xp_earned"] == 20
        assert first_body["level_progress"]["coins_awarded"] == 10

        second = client.post("/api/v1/intake/", json=payload)
        assert second.status_code == 201
        second_body = second.json()

        assert second_body["intake_log"]["id"] == first_body["intake_log"]["id"]
        assert second_body["level_progress"]["coins_awarded"] == 0
        assert second_body["level_progress"]["today_total_ml"] == 500

        assert db.query(IntakeLog).filter(IntakeLog.user_id == user.id).count() == 1
        db.refresh(user)
        assert user.coins == 110
    finally:
        app.dependency_overrides.clear()


def test_same_client_log_id_concurrent_two_sessions_gives_one_row(tmp_path):
    """Simulate two concurrent requests on two independent DB sessions racing on
    the same (user_id, client_log_id): second hits IntegrityError and recovers."""
    db_file = tmp_path / "race.db"
    eng = create_engine(
        f"sqlite:///{db_file}", connect_args={"check_same_thread": False}
    )
    Base.metadata.create_all(eng)
    SessionFactory = sessionmaker(bind=eng, autocommit=False, autoflush=False)

    setup = SessionFactory()
    _make_user(setup, "u-race", "race@test.com")
    setup.close()

    s1 = SessionFactory()
    s2 = SessionFactory()
    try:
        # Force both sessions past the initial SELECT pre-check by bypassing it
        # on s2 (simulating the race where both saw "not found" before commit).
        orig_lookup = intake_log_crud.get_by_client_log_id
        calls = {"n": 0}

        def racy_lookup(db_sess, *, user_id, client_log_id):
            calls["n"] += 1
            if calls["n"] == 2:
                return None  # simulate concurrent pre-check miss
            return orig_lookup(db_sess, user_id=user_id, client_log_id=client_log_id)

        obj = IntakeLogCreate(
            volume_ml=250, liquid_type="water", client_log_id="race-id-123456"
        )
        log1, created1 = intake_log_crud.create_idempotent(
            s1, obj_in=obj, user_id="u-race", tz_name="Asia/Ho_Chi_Minh"
        )
        assert created1 is True

        intake_log_crud.get_by_client_log_id = racy_lookup
        try:
            log2, created2 = intake_log_crud.create_idempotent(
                s2, obj_in=obj, user_id="u-race", tz_name="Asia/Ho_Chi_Minh"
            )
        finally:
            intake_log_crud.get_by_client_log_id = orig_lookup

        assert created2 is False
        assert log2.id == log1.id
        assert s1.query(IntakeLog).filter(IntakeLog.user_id == "u-race").count() == 1
    finally:
        s1.close()
        s2.close()
        eng.dispose()


def test_same_client_log_id_allowed_for_two_different_users(db, user):
    other = _make_user(db, "user-2", "other@test.com")
    obj = IntakeLogCreate(
        volume_ml=300, liquid_type="water", client_log_id="shared-id-99999"
    )
    log_a, created_a = intake_log_crud.create_idempotent(
        db, obj_in=obj, user_id=user.id, tz_name=user.timezone
    )
    log_b, created_b = intake_log_crud.create_idempotent(
        db, obj_in=obj, user_id=other.id, tz_name=other.timezone
    )
    assert created_a is True and created_b is True
    assert log_a.id != log_b.id


def test_invalid_client_log_id_rejected(db, user):
    client = _client_for(db, user.id)
    try:
        for bad in ("short", "bad space id!", "x" * 65):
            res = client.post(
                "/api/v1/intake/",
                json={"volume_ml": 250, "client_log_id": bad},
            )
            assert res.status_code == 422, f"Expected 422 for {bad!r}"
    finally:
        app.dependency_overrides.clear()


# ── User-local day boundaries (23:30, 00:30, 06:30 Vietnam time) ────────────


@pytest.mark.parametrize(
    "vn_dt,expected_local_date",
    [
        # 23:30 VN on May 10 = 16:30 UTC on May 10
        (datetime(2026, 5, 10, 23, 30, tzinfo=VN_TZ), date(2026, 5, 10)),
        # 00:30 VN on May 11 = 17:30 UTC on May 10 (UTC is still May 10!)
        (datetime(2026, 5, 11, 0, 30, tzinfo=VN_TZ), date(2026, 5, 11)),
        # 06:30 VN on May 11 = 23:30 UTC on May 10 (UTC is STILL May 10!)
        (datetime(2026, 5, 11, 6, 30, tzinfo=VN_TZ), date(2026, 5, 11)),
    ],
)
def test_vietnam_day_boundaries_for_intake_summary_stats_and_streak(
    db, user, monkeypatch, vn_dt, expected_local_date
):
    frozen_utc = vn_dt.astimezone(timezone.utc)
    _freeze_utc(monkeypatch, frozen_utc)

    client = _client_for(db, user.id)
    try:
        res = client.post(
            "/api/v1/intake/",
            json={"volume_ml": 1600, "liquid_type": "water"},
        )
        assert res.status_code == 201
        assert res.json()["level_progress"]["today_total_ml"] == 1600

        today_logs = client.get("/api/v1/intake/today")
        assert today_logs.status_code == 200
        assert len(today_logs.json()) == 1

        summary = client.get("/api/v1/intake/summary/today")
        assert summary.status_code == 200
        assert summary.json()["date"] == expected_local_date.isoformat()
        assert summary.json()["total_effective_ml"] == 1600

        row = (
            db.query(DailySummary)
            .filter(
                DailySummary.user_id == user.id,
                DailySummary.date == expected_local_date,
            )
            .one()
        )
        assert row.total_effective_ml == 1600
        assert row.goal_achieved is True
        assert StreakService.calculate_current_streak(db, user.id) == 1

        dash = client.get("/api/v1/stats/dashboard")
        assert dash.status_code == 200
        assert dash.json()["today"]["total_effective_ml"] == 1600
    finally:
        app.dependency_overrides.clear()


def test_2330_and_0030_vietnam_fall_on_different_local_days(db, user, monkeypatch):
    """At 23:30 VN (May 10) vs 00:30 VN (May 11), UTC is May 10 for BOTH, yet
    the user's day must split cleanly at midnight Vietnam time."""
    t_2330 = datetime(2026, 5, 10, 23, 30, tzinfo=VN_TZ).astimezone(timezone.utc)
    t_0030 = datetime(2026, 5, 11, 0, 30, tzinfo=VN_TZ).astimezone(timezone.utc)

    client = _client_for(db, user.id)
    try:
        _freeze_utc(monkeypatch, t_2330)
        assert (
            client.post("/api/v1/intake/", json={"volume_ml": 500}).status_code == 201
        )

        _freeze_utc(monkeypatch, t_0030)
        assert (
            client.post("/api/v1/intake/", json={"volume_ml": 250}).status_code == 201
        )

        # At 00:30 VN on May 11, today's total is only the 250 ml drink.
        summary = client.get("/api/v1/intake/summary/today").json()
        assert summary["date"] == "2026-05-11"
        assert summary["total_effective_ml"] == 250
        assert summary["log_count"] == 1

        # Trends show May 10 = 500 ml and May 11 = 250 ml.
        trends = client.get("/api/v1/stats/trends/daily?days=2").json()["data"]
        by_day = {d["date"]: d["total_effective_ml"] for d in trends}
        assert by_day["2026-05-10"] == 500
        assert by_day["2026-05-11"] == 250
    finally:
        app.dependency_overrides.clear()


def test_invalid_timezone_falls_back_to_vietnam(monkeypatch):
    t_0030_vn = datetime(2026, 5, 11, 0, 30, tzinfo=VN_TZ).astimezone(timezone.utc)
    _freeze_utc(monkeypatch, t_0030_vn)
    assert time_utils.user_today("Not/A_Real_Zone") == date(2026, 5, 11)
    assert time_utils.user_today(None) == date(2026, 5, 11)


# ── Optional logged_at (offline queue late submission) ──────────────────────


def test_late_logged_at_counts_for_drunk_day_and_its_xp_cap(db, user, monkeypatch):
    # Freeze "now" at 2026-05-11 09:00 VN.
    now_vn = datetime(2026, 5, 11, 9, 0, tzinfo=VN_TZ)
    _freeze_utc(monkeypatch, now_vn.astimezone(timezone.utc))

    yesterday_vn = datetime(2026, 5, 10, 22, 0, tzinfo=VN_TZ)
    client = _client_for(db, user.id)
    try:
        # Send 11 late drinks from yesterday: first 10 get 20 XP, 11th gets 0 XP.
        xps = []
        for i in range(11):
            res = client.post(
                "/api/v1/intake/",
                json={
                    "volume_ml": 200,
                    "liquid_type": "water",
                    "logged_at": (yesterday_vn + timedelta(minutes=i)).isoformat(),
                    "client_log_id": f"late-yest-{i:04d}",
                },
            )
            assert res.status_code == 201
            xps.append(res.json()["intake_log"]["xp_earned"])

        assert xps[:10] == [20] * 10
        assert xps[10] == 0

        # Today's XP cap is untouched — logging today still earns 20 XP.
        today_res = client.post(
            "/api/v1/intake/",
            json={"volume_ml": 250, "client_log_id": "today-fresh-0001"},
        )
        assert today_res.status_code == 201
        assert today_res.json()["intake_log"]["xp_earned"] == 20
        assert today_res.json()["level_progress"]["today_total_ml"] == 250

        # Yesterday's DailySummary has 2200 ml and 200 XP.
        yest_summary = (
            db.query(DailySummary)
            .filter(
                DailySummary.user_id == user.id,
                DailySummary.date == date(2026, 5, 10),
            )
            .one()
        )
        assert yest_summary.total_effective_ml == 2200
        assert yest_summary.log_count == 11
        assert yest_summary.xp_earned == 200
        assert yest_summary.goal_achieved is True
    finally:
        app.dependency_overrides.clear()


def test_logged_at_rejects_naive_and_too_old_but_forgives_a_fast_clock(
    db, user, monkeypatch
):
    now_vn = datetime(2026, 5, 11, 9, 0, tzinfo=VN_TZ)
    _freeze_utc(monkeypatch, now_vn.astimezone(timezone.utc))

    client = _client_for(db, user.id)
    try:
        # Naive timestamp -> 422
        assert (
            client.post(
                "/api/v1/intake/",
                json={"volume_ml": 250, "logged_at": "2026-05-11T08:00:00"},
            ).status_code
            == 422
        )
        # Two weeks without a connection -> still saved, on its own day
        offline = (now_vn - timedelta(days=14)).isoformat()
        assert (
            client.post(
                "/api/v1/intake/",
                json={"volume_ml": 250, "logged_at": offline},
            ).status_code
            == 201
        )
        # Older than a sign-in can last -> 422
        too_old = (now_vn - timedelta(days=30, minutes=1)).isoformat()
        assert (
            client.post(
                "/api/v1/intake/",
                json={"volume_ml": 250, "logged_at": too_old},
            ).status_code
            == 422
        )
        # A phone clock running fast: the drink is saved at the server's time.
        fast_clock = (now_vn + timedelta(hours=3)).isoformat()
        saved = client.post(
            "/api/v1/intake/", json={"volume_ml": 250, "logged_at": fast_clock}
        )
        assert saved.status_code == 201
        stored = datetime.fromisoformat(
            saved.json()["intake_log"]["logged_at"].replace("Z", "+00:00")
        )
        assert stored == now_vn
    finally:
        app.dependency_overrides.clear()


# ── Delete & edit recomputation, flat XP, and anti-farming ──────────────────


def test_edit_and_delete_recompute_daily_summary_and_keep_flat_xp(
    db, user, monkeypatch
):
    now_vn = datetime(2026, 5, 11, 10, 0, tzinfo=VN_TZ)
    _freeze_utc(monkeypatch, now_vn.astimezone(timezone.utc))

    client = _client_for(db, user.id)
    try:
        r1 = client.post(
            "/api/v1/intake/", json={"volume_ml": 1000, "liquid_type": "water"}
        )
        r2 = client.post(
            "/api/v1/intake/", json={"volume_ml": 800, "liquid_type": "water"}
        )
        assert r1.status_code == 201 and r2.status_code == 201
        id1 = r1.json()["intake_log"]["id"]
        id2 = r2.json()["intake_log"]["id"]

        summary = (
            db.query(DailySummary)
            .filter(
                DailySummary.user_id == user.id,
                DailySummary.date == date(2026, 5, 11),
            )
            .one()
        )
        assert summary.total_effective_ml == 1800
        assert summary.log_count == 2
        assert summary.xp_earned == 40
        assert summary.goal_achieved is True  # 1800 >= 1600 (80% of 2000)

        # Edit log1 from 1000 ml water to 5000 ml smoothie (factor 0.85 -> 4250 ml):
        # XP MUST stay flat 20 (NOT 5000 // 100 = 50!).
        edited = client.put(
            f"/api/v1/intake/{id1}",
            json={"volume_ml": 5000, "liquid_type": "smoothie"},
        )
        assert edited.status_code == 200
        assert edited.json()["xp_earned"] == 20
        assert edited.json()["effective_volume_ml"] == 4250

        db.refresh(summary)
        assert summary.total_volume_ml == 5800
        assert summary.total_effective_ml == 5050
        assert summary.log_count == 2
        assert summary.xp_earned == 40
        assert summary.goal_achieved is True

        # Delete log1 -> drops back to 800 ml (< 1600), so goal_achieved flips False.
        deleted = client.delete(f"/api/v1/intake/{id1}")
        assert deleted.status_code == 204

        db.refresh(summary)
        assert summary.total_volume_ml == 800
        assert summary.total_effective_ml == 800
        assert summary.log_count == 1
        assert summary.xp_earned == 20
        assert summary.goal_achieved is False

        # Delete log2 -> 0 ml, 0 count, 0 XP.
        assert client.delete(f"/api/v1/intake/{id2}").status_code == 204
        db.refresh(summary)
        assert summary.total_effective_ml == 0
        assert summary.log_count == 0
        assert summary.xp_earned == 0
        assert summary.goal_achieved is False
    finally:
        app.dependency_overrides.clear()


def test_delete_and_relog_cannot_farm_xp_or_coins(db, user, monkeypatch):
    now_vn = datetime(2026, 5, 11, 10, 0, tzinfo=VN_TZ)
    _freeze_utc(monkeypatch, now_vn.astimezone(timezone.utc))
    # Start at 50 XP so 10 drinks (+200 XP daily cap) hits 250 XP (Level 2 -> +10 coins).
    user.total_xp = 50
    user.coins = 100
    user.coins_granted_up_to_level = 1
    db.commit()

    client = _client_for(db, user.id)
    try:
        # Log 10 drinks -> 200 XP (daily cap) -> crosses Level 2 -> +10 coins.
        ids = []
        for _ in range(10):
            res = client.post("/api/v1/intake/", json={"volume_ml": 200})
            assert res.status_code == 201
            ids.append(res.json()["intake_log"]["id"])

        db.refresh(user)
        assert user.coins == 110
        assert user.coins_granted_up_to_level == 2

        # Delete all 10 drinks and log 12 new drinks.
        for log_id in ids:
            assert client.delete(f"/api/v1/intake/{log_id}").status_code == 204

        for _ in range(12):
            res = client.post("/api/v1/intake/", json={"volume_ml": 200})
            assert res.status_code == 201

        # Daily XP is still capped at 200, and Level 2 coins are NOT paid twice.
        summary = client.get("/api/v1/intake/summary/today").json()
        assert summary["total_xp_earned"] == 200
        db.refresh(user)
        assert user.coins == 110
    finally:
        app.dependency_overrides.clear()


# ── Volume limit (5000 ml) & /intake/debug removal ──────────────────────────


def test_volume_limit_raised_to_5000_and_debug_route_removed(db, user):
    from mcp_server.server import log_water

    paths = [getattr(r, "path", "") for r in app.routes]
    assert not any(p.endswith("/intake/debug") for p in paths)

    client = _client_for(db, user.id)
    try:
        assert client.post(
            "/api/v1/intake/debug", json={"volume_ml": 250}
        ).status_code in (404, 405)
        ok = client.post("/api/v1/intake/", json={"volume_ml": 5000})
        assert ok.status_code == 201
        assert ok.json()["intake_log"]["volume_ml"] == 5000

        too_big = client.post("/api/v1/intake/", json={"volume_ml": 5001})
        assert too_big.status_code == 422
    finally:
        app.dependency_overrides.clear()

    assert "1 and 5000" in log_water(5001)["error"]


# ── Migration idempotency on an old table ───────────────────────────────────


def test_ensure_intake_log_columns_migrates_old_table_and_is_idempotent(tmp_path):
    db_file = tmp_path / "legacy.db"
    eng = create_engine(f"sqlite:///{db_file}")
    try:
        with eng.begin() as conn:
            conn.execute(text("""
                    CREATE TABLE intake_logs (
                        id VARCHAR PRIMARY KEY,
                        user_id VARCHAR NOT NULL,
                        volume_ml INTEGER NOT NULL,
                        liquid_type VARCHAR NOT NULL DEFAULT 'water',
                        effective_volume_ml INTEGER NOT NULL
                    )
                    """))
            conn.execute(
                text(
                    "INSERT INTO intake_logs (id, user_id, volume_ml, effective_volume_ml) "
                    "VALUES ('old-1', 'u1', 250, 250), ('old-2', 'u1', 250, 250)"
                )
            )

        # Run migration twice — must not fail on the second run.
        _ensure_intake_log_columns(target_engine=eng)
        _ensure_intake_log_columns(target_engine=eng)

        cols = {c["name"] for c in inspect(eng).get_columns("intake_logs")}
        assert "client_log_id" in cols

        # Multiple NULL client_log_ids stay allowed, duplicate non-NULL fails.
        with eng.begin() as conn:
            conn.execute(
                text(
                    "INSERT INTO intake_logs (id, user_id, volume_ml, effective_volume_ml, client_log_id) "
                    "VALUES ('new-1', 'u1', 250, 250, 'cid-12345678')"
                )
            )
        with pytest.raises(IntegrityError):
            with eng.begin() as conn:
                conn.execute(
                    text(
                        "INSERT INTO intake_logs (id, user_id, volume_ml, effective_volume_ml, client_log_id) "
                        "VALUES ('new-2', 'u1', 250, 250, 'cid-12345678')"
                    )
                )
    finally:
        eng.dispose()


def test_startup_upgrades_a_database_from_before_this_release(tmp_path, monkeypatch):
    """The whole startup path, not one helper: the unique index must never be
    created before its column exists, or the server cannot start."""
    from app.core import database

    eng = create_engine(f"sqlite:///{tmp_path / 'live.db'}")
    try:
        Base.metadata.create_all(eng)
        with eng.begin() as conn:
            conn.execute(text("DROP INDEX uq_intake_logs_user_client_log_id"))
            conn.execute(text("ALTER TABLE intake_logs DROP COLUMN client_log_id"))

        monkeypatch.setattr(database, "engine", eng)
        database.init_db()
        database.init_db()

        found = inspect(eng)
        assert "client_log_id" in {c["name"] for c in found.get_columns("intake_logs")}
        assert "uq_intake_logs_user_client_log_id" in {
            i["name"] for i in found.get_indexes("intake_logs")
        }
    finally:
        eng.dispose()


def test_retry_repairs_a_day_the_first_attempt_left_unfinished(db, user):
    client = _client_for(db, user.id)
    body = {"volume_ml": 300, "client_log_id": "died-half-way"}
    try:
        assert client.post("/api/v1/intake/", json=body).status_code == 201
        # As if the server stopped after saving the drink.
        db.query(DailySummary).delete()
        db.commit()

        assert client.post("/api/v1/intake/", json=body).status_code == 201
        assert db.query(IntakeLog).count() == 1
        assert db.query(DailySummary).one().total_effective_ml == 300
    finally:
        app.dependency_overrides.clear()


def test_duplicate_summaries_from_older_versions_are_merged(db, user):
    day = time_utils.user_today(user.timezone)
    for _ in range(2):
        db.add(DailySummary(user_id=user.id, date=day, daily_goal_ml=2000))
    db.commit()

    client = _client_for(db, user.id)
    try:
        assert (
            client.post("/api/v1/intake/", json={"volume_ml": 300}).status_code == 201
        )
        assert db.query(DailySummary).one().total_effective_ml == 300
    finally:
        app.dependency_overrides.clear()


# ── Refresh token rotation (30-day sliding expiry) ──────────────────────────


def test_refresh_rotates_token_with_30_day_lifetime_and_blocks_deactivated(db, user):
    assert settings.REFRESH_TOKEN_EXPIRE_DAYS == 30
    token1 = create_refresh_token(subject=user.id)

    app.dependency_overrides[get_db] = lambda: db
    client = TestClient(app)
    try:
        res = client.post("/api/v1/auth/refresh", json={"refresh_token": token1})
        assert res.status_code == 200
        body = res.json()
        assert body["access_token"]
        assert body["refresh_token"]
        assert body["token_type"] == "bearer"

        decoded = jwt.decode(
            body["refresh_token"],
            settings.SECRET_KEY,
            algorithms=[settings.ALGORITHM],
        )
        assert decoded["sub"] == user.id
        assert decoded["type"] == "refresh"
        remaining_days = (
            datetime.fromtimestamp(decoded["exp"], tz=timezone.utc)
            - datetime.now(timezone.utc)
        ).total_seconds() / 86400
        assert 29.5 <= remaining_days <= 30.1

        # Rotated refresh token works for a subsequent refresh.
        res2 = client.post(
            "/api/v1/auth/refresh", json={"refresh_token": body["refresh_token"]}
        )
        assert res2.status_code == 200

        # Deactivated user is still rejected with 401.
        user.is_active = False
        db.commit()
        blocked = client.post(
            "/api/v1/auth/refresh", json={"refresh_token": res2.json()["refresh_token"]}
        )
        assert blocked.status_code == 401
    finally:
        app.dependency_overrides.clear()


# ── App 1.0.2 backwards compatibility ───────────────────────────────────────


def test_app_1_0_2_request_bodies_still_work(db, user):
    """App 1.0.2 omits client_log_id and logged_at; two identical taps must
    still create two distinct rows."""
    client = _client_for(db, user.id)
    try:
        v102_body = {
            "volume_ml": 250,
            "liquid_type": "water",
            "source": "quick_log",
        }
        r1 = client.post("/api/v1/intake/", json=v102_body)
        r2 = client.post("/api/v1/intake/", json=v102_body)
        assert r1.status_code == 201 and r2.status_code == 201
        assert r1.json()["intake_log"]["id"] != r2.json()["intake_log"]["id"]
        assert r1.json()["intake_log"]["client_log_id"] is None
        assert r2.json()["level_progress"]["today_total_ml"] == 500
    finally:
        app.dependency_overrides.clear()
