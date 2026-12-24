"""User-timezone and UTC time helpers (ADR-0013).

Every instant stored in the database is UTC. Every "today", "this hour", or
calendar-day boundary is computed in the acting user's IANA timezone, falling
back to Asia/Ho_Chi_Minh when unset or invalid.
"""

from dataclasses import dataclass
from datetime import date, datetime, timedelta, timezone
from typing import Optional, Tuple
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

DEFAULT_TIMEZONE = "Asia/Ho_Chi_Minh"


def now_utc() -> datetime:
    """Current UTC instant (tz-aware). Single seam for freezing time in tests."""
    return datetime.now(timezone.utc)


def resolve_tz(tz_name: Optional[str]) -> ZoneInfo:
    """Return a ZoneInfo for ``tz_name``, falling back to Asia/Ho_Chi_Minh."""
    if tz_name:
        try:
            return ZoneInfo(tz_name.strip())
        except (ZoneInfoNotFoundError, KeyError, ValueError):
            pass
    return ZoneInfo(DEFAULT_TIMEZONE)


def to_utc(dt: datetime) -> datetime:
    """Normalise a datetime to tz-aware UTC.

    SQLite reads ``DateTime(timezone=True)`` back as naive datetimes; Postgres
    reads ``timestamptz`` back as tz-aware datetimes. Naive values are treated
    as UTC because every writer stores UTC instants.
    """
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def to_naive_utc(dt: datetime) -> datetime:
    """Return naive UTC datetime for queries/comparisons against naive UTC columns."""
    return to_utc(dt).replace(tzinfo=None)


def user_now(tz_name: Optional[str], now: Optional[datetime] = None) -> datetime:
    """Current wall-clock time in the user's timezone (tz-aware)."""
    return to_utc(now or now_utc()).astimezone(resolve_tz(tz_name))


def user_today(tz_name: Optional[str], now: Optional[datetime] = None) -> date:
    """Calendar date of 'today' in the user's timezone."""
    return user_now(tz_name, now).date()


def local_date_of(dt: datetime, tz_name: Optional[str]) -> date:
    """Calendar date in ``tz_name`` for a stored instant ``dt``."""
    return to_utc(dt).astimezone(resolve_tz(tz_name)).date()


def local_hour_of(dt: datetime, tz_name: Optional[str]) -> int:
    """Local hour (0..23) in ``tz_name`` for a stored instant ``dt``."""
    return to_utc(dt).astimezone(resolve_tz(tz_name)).hour


def utc_bounds_for_local_date(
    day: date, tz_name: Optional[str]
) -> Tuple[datetime, datetime]:
    """Return [start_utc, end_utc) as tz-aware UTC datetimes for local ``day``."""
    tz = resolve_tz(tz_name)
    start_local = datetime(day.year, day.month, day.day, tzinfo=tz)
    end_local = start_local + timedelta(days=1)
    return start_local.astimezone(timezone.utc), end_local.astimezone(timezone.utc)


def utc_bounds_for_local_range(
    date_from: date, date_to: date, tz_name: Optional[str]
) -> Tuple[datetime, datetime]:
    """Return [start_utc, end_utc) covering inclusive local dates [date_from, date_to]."""
    tz = resolve_tz(tz_name)
    start_local = datetime(date_from.year, date_from.month, date_from.day, tzinfo=tz)
    end_local = datetime(
        date_to.year, date_to.month, date_to.day, tzinfo=tz
    ) + timedelta(days=1)
    return start_local.astimezone(timezone.utc), end_local.astimezone(timezone.utc)


@dataclass
class PeriodWindow:
    start_utc: datetime  # naive UTC, inclusive (matches legacy naive UTC columns)
    end_utc: datetime  # naive UTC, exclusive
    start_date: date  # local, inclusive
    end_date: date  # local, exclusive
    key: str


def get_period_window(
    now: datetime, tz_name: Optional[str], period: str
) -> PeriodWindow:
    """Compute the current reset window in the user's local timezone."""
    tz = resolve_tz(tz_name)
    now_local = to_utc(now).astimezone(tz)

    if period == "daily":
        start_local = now_local.replace(hour=0, minute=0, second=0, microsecond=0)
        end_local = start_local + timedelta(days=1)
        key = start_local.strftime("%Y-%m-%d")
    elif period == "weekly":
        monday = now_local - timedelta(days=now_local.weekday())
        start_local = monday.replace(hour=0, minute=0, second=0, microsecond=0)
        end_local = start_local + timedelta(days=7)
        iso = start_local.isocalendar()
        key = f"{iso.year}-W{iso.week:02d}"
    else:
        raise ValueError(f"Unknown period: {period}")

    start_utc = start_local.astimezone(timezone.utc).replace(tzinfo=None)
    end_utc = end_local.astimezone(timezone.utc).replace(tzinfo=None)
    return PeriodWindow(start_utc, end_utc, start_local.date(), end_local.date(), key)
