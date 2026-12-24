"""Derived-on-read social payloads, shaped for the Flutter friends UI.

See docs/adr/0003-friends-derived-on-read.md. Each friend's hydration standing
(daily progress, status, online) is derived from ``intake_logs`` on read, and
the weekly leaderboard from ``daily_summaries`` — nothing extra is stored. The
friends list keys status off the *recency of the last log* (not a stored %),
because ``DailySummary`` is only written once the daily goal is reached and so
leaves partial days looking empty. Response shapes match exactly what
`social_service.dart` parses.

Day boundaries use the **UTC** calendar date; see the ADR for that trade-off.
Friends list and leaderboard each issue a single batched query (no N+1).
"""

from datetime import date, datetime, timedelta
from typing import Dict, List, Optional

from sqlalchemy import and_, func
from sqlalchemy.orm import aliased, joinedload

from app.core.time_utils import (
    now_utc,
    to_utc,
    user_today,
    utc_bounds_for_local_date,
)
from app.models import DailySummary, IntakeLog, User
from app.models.friend import Friend
from app.models.friend_request import FriendRequest, FriendRequestStatus

ONLINE_WINDOW = timedelta(minutes=15)
# A friend who has logged today but whose last drink is older than this is
# considered "đang khát" (a sub-state of offline). See _status().
THIRSTY_AFTER = timedelta(hours=2)

# Max hydration reminders one user may send per (UTC) day. Caps spam and stops
# the "Hội Bạn Cùng Uống" quest from being farmed.
REMINDER_DAILY_LIMIT = 20

# A user may remind the *same* friend again only after this gap, so the "BẠN TÔI
# ƠI" interaction ranking reflects a real relationship, not back-to-back spam.
REMINDER_COOLDOWN = timedelta(minutes=30)

# Friends needed before the interaction ranking unlocks (client also gates).
INTERACTION_MIN_FRIENDS = 3


# --- time helpers -------------------------------------------------------


def _now_utc(now: Optional[datetime]) -> datetime:
    return to_utc(now) if now is not None else now_utc()


def _to_naive_utc(dt: Optional[datetime]) -> Optional[datetime]:
    if dt is None:
        return None
    return to_utc(dt).replace(tzinfo=None)


def _iso_utc(dt: Optional[datetime]) -> Optional[str]:
    """Serialize a (possibly naive) UTC datetime as a tz-aware ISO string."""
    if dt is None:
        return None
    return to_utc(dt).isoformat()


def reminders_sent_today(
    db, user_id: str, now: Optional[datetime] = None, tz_name: Optional[str] = None
) -> int:
    """Count hydration reminders the user has sent in their current local day."""
    from app.models import ReminderLog

    now = _now_utc(now)
    if tz_name is None:
        user = db.query(User).filter(User.id == user_id).first()
        tz_name = user.timezone if user else None
    start_utc, end_utc = utc_bounds_for_local_date(user_today(tz_name, now), tz_name)
    start_naive = start_utc.replace(tzinfo=None)
    end_naive = end_utc.replace(tzinfo=None)
    return (
        db.query(ReminderLog)
        .filter(
            ReminderLog.user_id == user_id,
            ReminderLog.created_at >= start_naive,
            ReminderLog.created_at < end_naive,
        )
        .count()
    )


def last_reminder_at(db, user_id: str, friend_id: str) -> Optional[datetime]:
    """When ``user_id`` last reminded ``friend_id`` (most recent), or None.

    Used to enforce REMINDER_COOLDOWN per friend pair (see
    social_service.send_hydration_reminder).
    """
    from app.models import ReminderLog

    row = (
        db.query(ReminderLog.created_at)
        .filter(
            ReminderLog.user_id == user_id,
            ReminderLog.friend_id == friend_id,
        )
        .order_by(ReminderLog.created_at.desc())
        .first()
    )
    return row[0] if row else None


# --- per-friend derivation ----------------------------------------------


def _status(has_log_today: bool, last_log_at: Optional[datetime], now: datetime) -> str:
    """Hydration-recency status (presence is reported separately via is_online).

    - ``dry``     : no water logged at all today ("khô").
    - ``thirsty`` : logged today, but the last drink was > THIRSTY_AFTER ago.
    - ``normal``  : logged today and drank within THIRSTY_AFTER ("đủ nước").
    """
    if not has_log_today or last_log_at is None:
        return "dry"
    return (
        "thirsty" if (to_utc(now) - to_utc(last_log_at)) > THIRSTY_AFTER else "normal"
    )


def _is_online(u: User, now: datetime) -> bool:
    now_naive = _to_naive_utc(now)
    candidates = [_to_naive_utc(u.last_login), _to_naive_utc(u.updated_at)]
    last = max((c for c in candidates if c is not None), default=None)
    if last is None:
        return False
    return (now_naive - last) <= ONLINE_WINDOW


def _last_active_iso(u: User) -> Optional[str]:
    candidates = [c for c in (u.last_login, u.updated_at) if c is not None]
    if not candidates:
        return None
    return _iso_utc(max(candidates))


# Per-user today's intake, batched: user_id -> (effective_ml, last_logged_at, count)
TodayIntake = Dict[str, tuple]


def _friend_dict(u: User, intake: Optional[tuple], now: datetime) -> dict:
    """Build the Flutter `Friend` shape for one user from pre-fetched intake.

    ``intake`` is ``(sum_effective_ml, last_logged_at, log_count)`` for today,
    supplied batched by the caller so this does no I/O (no N+1). Status and the
    progress bar are derived straight from ``intake_logs`` — not ``DailySummary``,
    which is only written when the daily goal is reached and so leaves partial
    days looking empty.
    """
    sum_ml, last_log_at, log_count = intake if intake else (0, None, 0)
    goal = u.daily_goal_ml or 2000
    daily_progress = round(min(sum_ml / goal, 1.0), 2) if goal else 0.0
    has_log_today = log_count > 0

    return {
        "id": u.id,
        "username": u.username,
        "display_name": u.full_name or u.username,
        "avatar_url": f"/avatars/{u.avatar_id}" if u.avatar_id else None,
        "frame_id": u.frame_id,
        "hydration_level": daily_progress,
        "daily_progress": daily_progress,
        "current_streak": u.current_streak or 0,
        "is_online": _is_online(u, now),
        "status": _status(has_log_today, last_log_at, now),
        "last_active": _last_active_iso(u),
        "weekly_rank": None,
        "weekly_score": None,
    }


# --- batch fetch helpers ------------------------------------------------


def _friend_users(db, user_id: str) -> List[User]:
    FriendUser = aliased(User)
    return (
        db.query(FriendUser)
        .join(Friend, Friend.friend_user_id == FriendUser.id)
        .filter(
            and_(
                Friend.user_id == user_id,
                Friend.is_active.is_(True),
                Friend.is_blocked.is_(False),
            )
        )
        .all()
    )


def _intake_today(db, users: List[User], now: datetime) -> TodayIntake:
    """One query: each user's today (in their own timezone) intake aggregate.

    Returns ``user_id -> (sum_effective_ml, last_logged_at, log_count)``.
    """
    if not users:
        return {}
    bounds_by_user = {
        u.id: utc_bounds_for_local_date(user_today(u.timezone, now), u.timezone)
        for u in users
    }
    min_start = min(b[0] for b in bounds_by_user.values())
    max_end = max(b[1] for b in bounds_by_user.values())

    rows = (
        db.query(
            IntakeLog.user_id,
            IntakeLog.effective_volume_ml,
            IntakeLog.logged_at,
        )
        .filter(
            IntakeLog.user_id.in_(list(bounds_by_user.keys())),
            IntakeLog.logged_at >= min_start,
            IntakeLog.logged_at < max_end,
        )
        .all()
    )
    acc: Dict[str, list] = {}
    for uid, eff, logged_at in rows:
        if logged_at is None:
            continue
        ts_utc = to_utc(logged_at)
        start_utc, end_utc = bounds_by_user[uid]
        if not (start_utc <= ts_utc < end_utc):
            continue
        cur = acc.get(uid)
        if cur is None:
            acc[uid] = [int(eff or 0), ts_utc, 1]
        else:
            cur[0] += int(eff or 0)
            if ts_utc > cur[1]:
                cur[1] = ts_utc
            cur[2] += 1
    return {uid: (v[0], v[1], v[2]) for uid, v in acc.items()}


def _summaries_for_week(
    db, user_ids: List[str], monday: date, end_day: date
) -> Dict[str, List[DailySummary]]:
    """One query: all summaries in [monday, end_day] per user, grouped by id."""
    grouped: Dict[str, List[DailySummary]] = {uid: [] for uid in user_ids}
    if not user_ids:
        return grouped
    rows = (
        db.query(DailySummary)
        .filter(
            DailySummary.user_id.in_(user_ids),
            DailySummary.date >= monday,
            DailySummary.date <= end_day,
        )
        .all()
    )
    for r in rows:
        grouped.setdefault(r.user_id, []).append(r)
    return grouped


# --- friends list -------------------------------------------------------


def build_friends_payload(db, user: User, now: Optional[datetime] = None) -> dict:
    now = _now_utc(now)
    friends = _friend_users(db, user.id)
    intake = _intake_today(db, friends, now)
    return {"friends": [_friend_dict(f, intake.get(f.id), now) for f in friends]}


# --- friend requests ----------------------------------------------------


def build_requests_payload(db, user: User, now: Optional[datetime] = None) -> dict:
    now = _now_utc(now)
    requests = (
        db.query(FriendRequest)
        .filter(
            FriendRequest.receiver_id == user.id,
            FriendRequest.status == FriendRequestStatus.PENDING,
        )
        .options(joinedload(FriendRequest.sender))
        .order_by(FriendRequest.created_at.desc())
        .all()
    )
    senders = [r.sender for r in requests if r.sender is not None]
    intake = _intake_today(db, senders, now)

    out = []
    for r in requests:
        from_user = (
            _friend_dict(r.sender, intake.get(r.sender_id), now) if r.sender else None
        )
        out.append(
            {
                "id": r.id,
                "from_user_id": r.sender_id,
                "to_user_id": r.receiver_id,
                "from_user": from_user,
                "status": r.status.value,
                "created_at": r.created_at.isoformat() if r.created_at else None,
                "responded_at": (
                    r.responded_at.isoformat() if r.responded_at else None
                ),
                "message": r.message,
            }
        )
    return {"requests": out}


# --- weekly leaderboard -------------------------------------------------


def _day_pct(s: DailySummary) -> float:
    goal = s.daily_goal_ml or 0
    if goal <= 0:
        return 0.0
    return (s.total_effective_ml or 0) / goal * 100.0


def _week_stats_from(summaries: List[DailySummary], days_elapsed: int) -> dict:
    pct_sum = sum(min(_day_pct(s), 100.0) for s in summaries)
    total_volume = sum(s.total_effective_ml or 0 for s in summaries)
    goal_days = sum(1 for s in summaries if s.goal_achieved)
    hydration_pct = pct_sum / days_elapsed if days_elapsed else 0.0
    return {
        "hydration_percentage": round(hydration_pct, 1),
        "total_volume_ml": int(total_volume),
        "daily_goal_achieved": goal_days,
    }


def _entry(u: User, stats: dict) -> dict:
    return {
        "user_id": u.id,
        "username": u.username,
        "display_name": u.full_name or u.username,
        "avatar_url": f"/avatars/{u.avatar_id}" if u.avatar_id else None,
        "frame_id": u.frame_id,
        "weekly_score": stats["hydration_percentage"],
        "hydration_percentage": stats["hydration_percentage"],
        "daily_goal_achieved": stats["daily_goal_achieved"],
        "total_volume_ml": stats["total_volume_ml"],
        "rank": 0,
    }


def build_leaderboard_payload(db, user: User, now: Optional[datetime] = None) -> dict:
    """Rank the user together with their friends over the current ISO week,
    by average goal-achievement % (tie-break: total ml). Single summary query."""
    now = _now_utc(now)
    today = user_today(user.timezone, now)
    monday = today - timedelta(days=today.weekday())
    days_elapsed = (today - monday).days + 1

    participants = [user] + _friend_users(db, user.id)
    by_user = _summaries_for_week(db, [p.id for p in participants], monday, today)

    entries = [
        _entry(p, _week_stats_from(by_user.get(p.id, []), days_elapsed))
        for p in participants
    ]
    entries.sort(
        key=lambda e: (e["hydration_percentage"], e["total_volume_ml"]),
        reverse=True,
    )
    for i, e in enumerate(entries, start=1):
        e["rank"] = i
    return {"leaderboard": entries}


# --- interaction ranking ("BẠN TÔI ƠI") --------------------------------


def _interaction_counts(db, me_id: str, friend_ids: List[str]) -> Dict[str, int]:
    """Per-friend count of interactions *they* directed at me (incoming),
    all-time: reminders they sent me + coin gifts they sent me. Two batched
    grouped queries (no N+1). Each reminder and each gift counts as 1."""
    counts = {fid: 0 for fid in friend_ids}
    if not friend_ids:
        return counts

    from app.models import CoinGift, ReminderLog

    reminders = (
        db.query(ReminderLog.user_id, func.count(ReminderLog.id))
        .filter(
            ReminderLog.friend_id == me_id,
            ReminderLog.user_id.in_(friend_ids),
        )
        .group_by(ReminderLog.user_id)
        .all()
    )
    for uid, c in reminders:
        counts[uid] = counts.get(uid, 0) + int(c or 0)

    gifts = (
        db.query(CoinGift.sender_id, func.count(CoinGift.id))
        .filter(
            CoinGift.receiver_id == me_id,
            CoinGift.sender_id.in_(friend_ids),
        )
        .group_by(CoinGift.sender_id)
        .all()
    )
    for sid, c in gifts:
        counts[sid] = counts.get(sid, 0) + int(c or 0)

    return counts


def build_interaction_leaderboard(db, user: User) -> dict:
    """Rank the user's friends by how much *they* interact with the user
    (incoming reminders + coin gifts), all-time — "những người bạn hay tương
    tác với mình". Friends with zero interactions are still ranked (shown as 0).

    The podium is only meaningful with several friends, so ``unlocked`` /
    ``total_friends`` let the client gate it behind INTERACTION_MIN_FRIENDS.
    """
    friends = _friend_users(db, user.id)
    counts = _interaction_counts(db, user.id, [f.id for f in friends])

    entries = [
        {
            "user_id": f.id,
            "username": f.username,
            "display_name": f.full_name or f.username,
            "avatar_url": f"/avatars/{f.avatar_id}" if f.avatar_id else None,
            "frame_id": f.frame_id,
            "interaction_count": counts.get(f.id, 0),
        }
        for f in friends
    ]
    # Most interactive first; stable display-name tie-break keeps order steady.
    entries.sort(key=lambda e: (-e["interaction_count"], e["display_name"]))
    for i, e in enumerate(entries, start=1):
        e["rank"] = i

    return {
        "interactions": entries,
        "total_friends": len(friends),
        "unlocked": len(friends) >= INTERACTION_MIN_FRIENDS,
    }


# --- social stats -------------------------------------------------------


def build_social_stats(db, user: User, now: Optional[datetime] = None) -> dict:
    now = _now_utc(now)
    friends = build_friends_payload(db, user, now)["friends"]
    pending = (
        db.query(FriendRequest)
        .filter(
            FriendRequest.receiver_id == user.id,
            FriendRequest.status == FriendRequestStatus.PENDING,
        )
        .count()
    )

    board = build_leaderboard_payload(db, user, now)["leaderboard"]
    me = next((e for e in board if e["user_id"] == user.id), None)

    return {
        "total_friends": len(friends),
        "online_friends": sum(1 for f in friends if f["is_online"]),
        "thirsty_friends": sum(1 for f in friends if f["status"] == "thirsty"),
        # "stressed" is retired; report "khô" (no log today) in its slot so the
        # existing SocialStats field stays populated for clients that read it.
        "stressed_friends": sum(1 for f in friends if f["status"] == "dry"),
        "pending_requests": pending,
        "my_rank": me["rank"] if me else None,
        "my_weekly_score": me["weekly_score"] if me else None,
    }
