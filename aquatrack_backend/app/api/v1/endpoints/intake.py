from datetime import date, timedelta
from typing import Any, List, Optional, Tuple

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel
from sqlalchemy import and_, func
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user_id
from app.core.time_utils import (
    local_date_of,
    user_today,
    utc_bounds_for_local_date,
    utc_bounds_for_local_range,
)
from app.crud.intake_log import (
    authoritative_total_xp,
    intake_log_crud,
    recompute_daily_summary,
)
from app.crud.user import user_crud
from app.models.intake_log import IntakeLog
from app.schemas.intake_log import (
    HYDRATION_FACTORS,
    IntakeLogCreate,
    IntakeLogResponse,
    IntakeLogUpdate,
)


# Response schemas
class AchievementUnlocked(BaseModel):
    achievement_id: str
    achievement_key: str
    achievement_type: str
    title: str
    description: str
    icon: str
    xp_reward: int
    unlocked_at: Any


class IntakeLogWithAchievements(BaseModel):
    intake_log: IntakeLogResponse
    achievements: List[AchievementUnlocked] = []
    level_progress: Optional[dict] = None


router = APIRouter()


def _user_tz(db: Session, user_id: str) -> Tuple[Optional[Any], Optional[str]]:
    user = user_crud.get(db, user_id)
    return user, (user.timezone if user else None)


def _sync_streak(db: Session, user_id: str, fallback_user=None) -> Tuple[int, int]:
    current_streak = fallback_user.current_streak if fallback_user else 0
    longest_streak = fallback_user.longest_streak if fallback_user else 0
    try:
        from app.services.streak_service import StreakService

        StreakService.reconcile_freeze(db, user_id)
        canonical_streak = StreakService.calculate_current_streak(db, user_id)
        current_streak = canonical_streak
        longest_streak = max(longest_streak, canonical_streak)
        fresh_user = user_crud.get(db, user_id)
        if fresh_user and (
            fresh_user.current_streak != canonical_streak
            or fresh_user.longest_streak < canonical_streak
        ):
            fresh_user.current_streak = canonical_streak
            if fresh_user.longest_streak < canonical_streak:
                fresh_user.longest_streak = canonical_streak
            db.add(fresh_user)
            db.commit()
    except Exception:
        pass
    return current_streak, longest_streak


@router.post(
    "/", response_model=IntakeLogWithAchievements, status_code=status.HTTP_201_CREATED
)
async def create_intake_log(
    intake_log_data: IntakeLogCreate,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Create new intake log entry with idempotency, user-timezone day summary,
    and streak tracking.
    """
    from app.core.leveling import calculate_level_from_xp, reconcile_level_coins

    user, tz_name = _user_tz(db, current_user_id)

    db_intake_log, created = intake_log_crud.create_idempotent(
        db=db, obj_in=intake_log_data, user_id=current_user_id, tz_name=tz_name
    )
    achievements = []  # No achievements for now

    today = user_today(tz_name)
    log_day = local_date_of(db_intake_log.logged_at, tz_name)

    if created:
        # Referral (ADR-0007): the referred user's first water log validates
        # their referral (stamp + welcome bonus). Best-effort and idempotent.
        try:
            from app.services import referral_service

            referral_service.validate_referral(db, referred_id=current_user_id)
        except Exception:
            pass

    # Also on a retry: the first attempt may have died after saving the drink
    # and before updating the day. Recomputing twice changes nothing.
    if user is not None:
        recompute_daily_summary(db, user, log_day)

    if created:
        current_streak, longest_streak = _sync_streak(
            db, current_user_id, fallback_user=user
        )
    else:
        # Duplicate client_log_id: do not re-run side effects or award anything.
        current_streak = user.current_streak if user else 0
        longest_streak = user.longest_streak if user else 0

    today_stats = intake_log_crud.get_daily_stats(
        db, current_user_id, today, tz_name=tz_name
    )
    today_total_ml = today_stats["total_effective_ml"]

    user = user_crud.get(db, current_user_id)
    daily_goal = user.daily_goal_ml if user else 2000
    goal_achieved = today_total_ml >= (daily_goal * 0.8)

    level_progress = None
    if user:
        total_xp = authoritative_total_xp(db, user)
        _li = calculate_level_from_xp(total_xp)
        _coins_awarded = reconcile_level_coins(db, user, total_xp) if created else 0
        level_progress = {
            "current_level": _li["level"],
            "current_xp": _li["current_xp"],
            "xp_for_next_level": _li["xp_for_next_level"],
            "progress_percent": _li["progress_percentage"],
            "coins_awarded": _coins_awarded,
            "current_streak": current_streak,
            "longest_streak": longest_streak,
            "goal_achieved_today": goal_achieved,
            "today_total_ml": today_total_ml,
            "daily_goal_ml": user.daily_goal_ml or 2000,
        }

    achievement_responses = [
        AchievementUnlocked(
            achievement_id=ach["achievement_id"],
            achievement_key=ach["achievement_key"],
            achievement_type=(
                ach["achievement_type"].value
                if hasattr(ach["achievement_type"], "value")
                else str(ach["achievement_type"])
            ),
            title=ach["title"],
            description=ach["description"],
            icon=ach["icon"],
            xp_reward=ach["xp_reward"],
            unlocked_at=ach["unlocked_at"],
        )
        for ach in achievements
    ]

    return IntakeLogWithAchievements(
        intake_log=db_intake_log,
        achievements=achievement_responses,
        level_progress=level_progress,
    )


@router.get("/", response_model=List[IntakeLogResponse])
async def get_intake_logs(
    skip: int = Query(0, ge=0),
    limit: int = Query(100, ge=1, le=1000),
    date_from: Optional[date] = Query(None, description="Filter logs from this date"),
    date_to: Optional[date] = Query(None, description="Filter logs until this date"),
    liquid_type: Optional[str] = Query(None, description="Filter by liquid type"),
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Get user's intake logs with optional filters (in user's local timezone).
    """
    _, tz_name = _user_tz(db, current_user_id)
    filters = [IntakeLog.user_id == current_user_id]

    if date_from:
        start_utc, _ = utc_bounds_for_local_date(date_from, tz_name)
        filters.append(IntakeLog.logged_at >= start_utc)
    if date_to:
        _, end_utc = utc_bounds_for_local_date(date_to, tz_name)
        filters.append(IntakeLog.logged_at < end_utc)
    if liquid_type:
        filters.append(IntakeLog.liquid_type == liquid_type)

    query = db.query(IntakeLog).filter(and_(*filters))
    query = query.order_by(IntakeLog.logged_at.desc())
    query = query.offset(skip).limit(limit)

    return query.all()


@router.get("/today", response_model=List[IntakeLogResponse])
async def get_today_intake_logs(
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Get today's intake logs for current user (in user's local timezone).
    """
    _, tz_name = _user_tz(db, current_user_id)
    today = user_today(tz_name)
    return intake_log_crud.get_by_user_and_date(
        db, current_user_id, today, tz_name=tz_name
    )


@router.get("/summary/today")
async def get_today_summary(
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Get today's intake summary (total volume, effective volume, log count, XP)
    in the user's local timezone.
    """
    _, tz_name = _user_tz(db, current_user_id)
    today = user_today(tz_name)
    stats = intake_log_crud.get_daily_stats(db, current_user_id, today, tz_name=tz_name)

    return {
        "date": today,
        "log_count": stats["log_count"],
        "total_volume_ml": stats["total_volume_ml"],
        "total_effective_ml": stats["total_effective_ml"],
        "total_xp_earned": stats["total_xp_earned"],
    }


@router.get("/recent", response_model=List[IntakeLogResponse])
async def get_recent_intake_logs(
    limit: int = Query(10, ge=1, le=50),
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Get recent intake logs for current user
    """
    query = db.query(IntakeLog).filter(IntakeLog.user_id == current_user_id)
    query = query.order_by(IntakeLog.logged_at.desc()).limit(limit)

    return query.all()


@router.get("/{intake_log_id}", response_model=IntakeLogResponse)
async def get_intake_log(
    intake_log_id: str,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Get specific intake log by ID
    """
    intake_log = intake_log_crud.get(db=db, id=intake_log_id)
    if not intake_log:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Intake log not found"
        )

    if intake_log.user_id != current_user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not enough permissions to access this intake log",
        )

    return intake_log


@router.put("/{intake_log_id}", response_model=IntakeLogResponse)
async def update_intake_log(
    intake_log_id: str,
    intake_log_update: IntakeLogUpdate,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Update intake log and recompute that local day's DailySummary.
    Preserves the flat XP assigned at creation instead of recalculating by volume.
    """
    intake_log = intake_log_crud.get(db=db, id=intake_log_id)
    if not intake_log:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Intake log not found"
        )

    if intake_log.user_id != current_user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not enough permissions to update this intake log",
        )

    update_data = intake_log_update.model_dump(exclude_unset=True)

    if "volume_ml" in update_data or "liquid_type" in update_data:
        new_volume = update_data.get("volume_ml", intake_log.volume_ml)
        new_liquid_type = update_data.get("liquid_type", intake_log.liquid_type)

        hydration_factor = HYDRATION_FACTORS.get(
            new_liquid_type, HYDRATION_FACTORS["other"]
        )
        effective_volume = int(new_volume * hydration_factor)

        update_data.update(
            {
                "hydration_factor": hydration_factor,
                "effective_volume_ml": effective_volume,
            }
        )

    updated_log = intake_log_crud.update(db=db, db_obj=intake_log, obj_in=update_data)

    user, tz_name = _user_tz(db, current_user_id)
    if user is not None:
        log_day = local_date_of(updated_log.logged_at, tz_name)
        recompute_daily_summary(db, user, log_day)
        _sync_streak(db, current_user_id, fallback_user=user)

    return updated_log


@router.delete("/{intake_log_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_intake_log(
    intake_log_id: str,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Delete intake log and recompute that local day's DailySummary and streak.
    """
    intake_log = intake_log_crud.get(db=db, id=intake_log_id)
    if not intake_log:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Intake log not found"
        )

    if intake_log.user_id != current_user_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not enough permissions to delete this intake log",
        )

    user, tz_name = _user_tz(db, current_user_id)
    log_day = local_date_of(intake_log.logged_at, tz_name)

    intake_log_crud.remove(db=db, id=intake_log_id)

    if user is not None:
        recompute_daily_summary(db, user, log_day)
        _sync_streak(db, current_user_id, fallback_user=user)

    return


@router.get("/stats/liquid-types")
async def get_liquid_types_stats(
    days: int = Query(7, ge=1, le=365, description="Number of days to analyze"),
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Get liquid types distribution for the last N local days.
    """
    _, tz_name = _user_tz(db, current_user_id)
    end_date = user_today(tz_name)
    start_date = end_date - timedelta(days=days - 1)
    start_utc, end_utc = utc_bounds_for_local_range(start_date, end_date, tz_name)

    result = (
        db.query(
            IntakeLog.liquid_type,
            func.count(IntakeLog.id).label("count"),
            func.sum(IntakeLog.volume_ml).label("total_volume"),
            func.sum(IntakeLog.effective_volume_ml).label("total_effective"),
        )
        .filter(
            and_(
                IntakeLog.user_id == current_user_id,
                IntakeLog.logged_at >= start_utc,
                IntakeLog.logged_at < end_utc,
            )
        )
        .group_by(IntakeLog.liquid_type)
        .all()
    )

    return [
        {
            "liquid_type": r.liquid_type,
            "log_count": r.count,
            "total_volume_ml": r.total_volume or 0,
            "total_effective_ml": r.total_effective or 0,
        }
        for r in result
    ]
