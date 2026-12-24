from datetime import date, datetime
from typing import List, Optional, Tuple

from sqlalchemy import and_, func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.time_utils import (
    local_date_of,
    now_utc,
    to_utc,
    utc_bounds_for_local_date,
    utc_bounds_for_local_range,
)
from app.crud.base import CRUDBase
from app.crud.user import lock_user
from app.models.daily_summary import DailySummary
from app.models.intake_log import IntakeLog
from app.schemas.intake_log import (
    HYDRATION_FACTORS,
    IntakeLogCreate,
    IntakeLogUpdate,
)

# Flat 20 XP per log, capped at 200 XP per user-local calendar day.
XP_PER_LOG = 20
DAILY_XP_CAP = 200


class CRUDIntakeLog(CRUDBase[IntakeLog, IntakeLogCreate, IntakeLogUpdate]):
    """CRUD operations for IntakeLog model"""

    def get_by_client_log_id(
        self, db: Session, *, user_id: str, client_log_id: str
    ) -> Optional[IntakeLog]:
        return (
            db.query(self.model)
            .filter(
                and_(
                    self.model.user_id == user_id,
                    self.model.client_log_id == client_log_id,
                )
            )
            .first()
        )

    def create_idempotent(
        self,
        db: Session,
        *,
        obj_in: IntakeLogCreate,
        user_id: str,
        tz_name: Optional[str] = None,
        now: Optional[datetime] = None,
    ) -> Tuple[IntakeLog, bool]:
        """Create an intake log idempotently by (user_id, client_log_id).

        Returns ``(log, created)``. When ``client_log_id`` already exists for
        this user (including under a concurrent insert race), returns the
        existing row with ``created=False`` and awards nothing twice.
        """
        # Drinks sent together take turns, or each would read the day's XP
        # before the others are saved and pass the daily cap.
        lock_user(db, user_id)
        if obj_in.client_log_id is not None:
            existing = self.get_by_client_log_id(
                db, user_id=user_id, client_log_id=obj_in.client_log_id
            )
            if existing is not None:
                return existing, False

        hydration_factor = HYDRATION_FACTORS.get(
            obj_in.liquid_type, HYDRATION_FACTORS["other"]
        )
        effective_volume = int(obj_in.volume_ml * hydration_factor)

        logged_at_utc = (
            to_utc(obj_in.logged_at)
            if obj_in.logged_at is not None
            else to_utc(now or now_utc())
        )
        log_day = local_date_of(logged_at_utc, tz_name)
        start_utc, end_utc = utc_bounds_for_local_date(log_day, tz_name)

        day_xp = (
            db.query(func.coalesce(func.sum(IntakeLog.xp_earned), 0))
            .filter(
                IntakeLog.user_id == user_id,
                IntakeLog.logged_at >= start_utc,
                IntakeLog.logged_at < end_utc,
            )
            .scalar()
        ) or 0
        base_xp = XP_PER_LOG if day_xp < DAILY_XP_CAP else 0

        db_obj = IntakeLog(
            user_id=user_id,
            client_log_id=obj_in.client_log_id,
            volume_ml=obj_in.volume_ml,
            liquid_type=obj_in.liquid_type,
            hydration_factor=hydration_factor,
            effective_volume_ml=effective_volume,
            xp_earned=base_xp,
            temperature=obj_in.temperature,
            location=obj_in.location,
            mood_before=obj_in.mood_before,
            source=obj_in.source,
            logged_at=logged_at_utc,
        )

        db.add(db_obj)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            if obj_in.client_log_id is not None:
                existing = self.get_by_client_log_id(
                    db, user_id=user_id, client_log_id=obj_in.client_log_id
                )
                if existing is not None:
                    return existing, False
            raise

        db.refresh(db_obj)
        return db_obj, True

    def create(
        self,
        db: Session,
        *,
        obj_in: IntakeLogCreate,
        user_id: str,
        tz_name: Optional[str] = None,
        now: Optional[datetime] = None,
    ) -> IntakeLog:
        """Create new intake log with server-side calculations"""
        log, _ = self.create_idempotent(
            db, obj_in=obj_in, user_id=user_id, tz_name=tz_name, now=now
        )
        return log

    def get_by_user_and_date(
        self,
        db: Session,
        user_id: str,
        target_date: date,
        tz_name: Optional[str] = None,
    ) -> List[IntakeLog]:
        """Get all intake logs for a user on a specific local calendar date"""
        start_utc, end_utc = utc_bounds_for_local_date(target_date, tz_name)
        return (
            db.query(self.model)
            .filter(
                and_(
                    self.model.user_id == user_id,
                    self.model.logged_at >= start_utc,
                    self.model.logged_at < end_utc,
                )
            )
            .order_by(self.model.logged_at.desc())
            .all()
        )

    def get_by_user_date_range(
        self,
        db: Session,
        user_id: str,
        date_from: date,
        date_to: date,
        tz_name: Optional[str] = None,
    ) -> List[IntakeLog]:
        """Every drink in an inclusive local date range, newest first"""
        start_utc, end_utc = utc_bounds_for_local_range(date_from, date_to, tz_name)
        return (
            db.query(self.model)
            .filter(
                and_(
                    self.model.user_id == user_id,
                    self.model.logged_at >= start_utc,
                    self.model.logged_at < end_utc,
                )
            )
            .order_by(self.model.logged_at.desc())
            .all()
        )

    def get_recent_by_user(
        self,
        db: Session,
        user_id: str,
        limit: int = 10,
    ) -> List[IntakeLog]:
        """Get recent intake logs for a user"""
        return (
            db.query(self.model)
            .filter(self.model.user_id == user_id)
            .order_by(self.model.logged_at.desc())
            .limit(limit)
            .all()
        )

    def get_daily_stats(
        self,
        db: Session,
        user_id: str,
        target_date: date,
        tz_name: Optional[str] = None,
    ) -> dict:
        """Get daily intake statistics for a user on a local calendar date"""
        start_utc, end_utc = utc_bounds_for_local_date(target_date, tz_name)
        result = (
            db.query(
                func.count(self.model.id).label("log_count"),
                func.coalesce(func.sum(self.model.volume_ml), 0).label("total_volume"),
                func.coalesce(func.sum(self.model.effective_volume_ml), 0).label(
                    "total_effective"
                ),
                func.coalesce(func.sum(self.model.xp_earned), 0).label("xp_earned"),
                func.coalesce(func.sum(self.model.bonus_xp), 0).label("bonus_xp"),
                func.coalesce(
                    func.sum(self.model.xp_earned + self.model.bonus_xp), 0
                ).label("total_xp"),
                func.avg(self.model.volume_ml).label("avg_volume"),
            )
            .filter(
                and_(
                    self.model.user_id == user_id,
                    self.model.logged_at >= start_utc,
                    self.model.logged_at < end_utc,
                )
            )
            .first()
        )

        return {
            "date": target_date,
            "log_count": int(result.log_count or 0),
            "total_volume_ml": int(result.total_volume or 0),
            "total_effective_ml": int(result.total_effective or 0),
            "xp_earned": int(result.xp_earned or 0),
            "bonus_xp": int(result.bonus_xp or 0),
            "total_xp_earned": int(result.total_xp or 0),
            "average_volume_ml": float(result.avg_volume or 0),
        }

    def get_liquid_type_stats(
        self,
        db: Session,
        user_id: str,
        date_from: date,
        date_to: date,
        tz_name: Optional[str] = None,
    ) -> List[dict]:
        """Get liquid type distribution statistics over local date range"""
        start_utc, end_utc = utc_bounds_for_local_range(date_from, date_to, tz_name)
        result = (
            db.query(
                self.model.liquid_type,
                func.count(self.model.id).label("count"),
                func.sum(self.model.volume_ml).label("total_volume"),
                func.sum(self.model.effective_volume_ml).label("total_effective"),
                func.avg(self.model.volume_ml).label("avg_volume"),
            )
            .filter(
                and_(
                    self.model.user_id == user_id,
                    self.model.logged_at >= start_utc,
                    self.model.logged_at < end_utc,
                )
            )
            .group_by(self.model.liquid_type)
            .all()
        )

        return [
            {
                "liquid_type": r.liquid_type,
                "log_count": r.count,
                "total_volume_ml": r.total_volume or 0,
                "total_effective_ml": r.total_effective or 0,
                "average_volume_ml": float(r.avg_volume or 0),
            }
            for r in result
        ]

    def count_by_user_and_date(
        self,
        db: Session,
        user_id: str,
        target_date: date,
        tz_name: Optional[str] = None,
    ) -> int:
        """Count intake logs for a user on a specific local calendar date"""
        start_utc, end_utc = utc_bounds_for_local_date(target_date, tz_name)
        return (
            db.query(func.count(self.model.id))
            .filter(
                and_(
                    self.model.user_id == user_id,
                    self.model.logged_at >= start_utc,
                    self.model.logged_at < end_utc,
                )
            )
            .scalar()
        )


def recompute_daily_summary(db: Session, user, target_day: date) -> DailySummary:
    """Recompute and upsert ``DailySummary`` for ``target_day`` from live logs."""
    tz_name = user.timezone if user else None
    daily_goal = (user.daily_goal_ml if user else None) or 2000
    # Drinks saved at the same moment take turns here. Otherwise each one finds
    # no summary for the day and adds its own.
    lock_user(db, user.id)
    stats = intake_log_crud.get_daily_stats(db, user.id, target_day, tz_name=tz_name)

    total_volume = stats["total_volume_ml"]
    total_effective = stats["total_effective_ml"]
    log_count = stats["log_count"]
    xp_earned = stats["xp_earned"]
    bonus_xp = stats["bonus_xp"]
    progress_pct = (total_effective / daily_goal * 100.0) if daily_goal > 0 else 0.0
    goal_achieved = total_effective >= (daily_goal * 0.8)

    rows = (
        db.query(DailySummary)
        .filter(DailySummary.user_id == user.id, DailySummary.date == target_day)
        .order_by(DailySummary.id)
        .all()
    )
    summary = rows[0] if rows else None
    for duplicate in rows[1:]:  # left behind by versions without the lock
        db.delete(duplicate)
    if summary:
        summary.daily_goal_ml = daily_goal
        summary.total_volume_ml = total_volume
        summary.total_effective_ml = total_effective
        summary.log_count = log_count
        summary.progress_percentage = progress_pct
        summary.goal_achieved = goal_achieved
        summary.xp_earned = xp_earned
        summary.bonus_xp = bonus_xp
    else:
        summary = DailySummary(
            user_id=user.id,
            date=target_day,
            daily_goal_ml=daily_goal,
            total_volume_ml=total_volume,
            total_effective_ml=total_effective,
            log_count=log_count,
            progress_percentage=progress_pct,
            goal_achieved=goal_achieved,
            xp_earned=xp_earned,
            bonus_xp=bonus_xp,
        )
        db.add(summary)

    db.commit()
    db.refresh(summary)
    return summary


def authoritative_total_xp(db: Session, user) -> int:
    """The user's true Total XP — the single value the Level is derived from
    everywhere (matches /levels/current): repeatable intake XP
    (xp_earned + bonus_xp) plus the quest/milestone XP stored on user.total_xp.
    Use this (never user.total_xp alone) when reconciling Level-Up coins so the
    high-water mark tracks the real level."""
    intake_xp = (
        db.query(func.sum(IntakeLog.xp_earned + IntakeLog.bonus_xp))
        .filter(IntakeLog.user_id == user.id)
        .scalar()
        or 0
    )
    return int(intake_xp) + (user.total_xp or 0)


def lifetime_totals(db: Session, user_id: str) -> tuple[int, int]:
    """The user's lifetime (log count, total volume in ml), derived on read.

    `users.total_logs_count` and `users.total_volume_ml` exist as columns but
    nothing ever writes to them — logging water through the API leaves both at
    zero, so any screen trusting them shows a brand-new account forever. Only
    the seed scripts ever set them, which is why demo data looked right and
    real accounts did not.

    Volume uses `effective_volume_ml` (hydration-adjusted) to match the daily
    summary and the leaderboard; a coffee must not count the same across
    screens.
    """
    row = (
        db.query(
            func.count(IntakeLog.id),
            func.coalesce(func.sum(IntakeLog.effective_volume_ml), 0),
        )
        .filter(IntakeLog.user_id == user_id)
        .one()
    )
    return int(row[0] or 0), int(row[1] or 0)


# Global instance
intake_log_crud = CRUDIntakeLog(IntakeLog)
