from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.leveling import calculate_level_from_xp
from app.core.security import get_current_user_id
from app.crud import user_crud
from app.crud.intake_log import authoritative_total_xp, lifetime_totals
from app.schemas.user import UserPreferencesUpdate, UserResponse, UserStats, UserUpdate
from app.services import account_deletion_service
from app.services.avatar_service import AvatarService
from app.services.onboarding_service import OnboardingService
from app.services.streak_service import StreakService

router = APIRouter()


@router.get("/profile", response_model=UserResponse)
async def get_user_profile(
    current_user_id: str = Depends(get_current_user_id), db: Session = Depends(get_db)
):
    """
    Get detailed user profile.

    Returns comprehensive user information including stats and preferences.
    """
    user = user_crud.get(db, id=current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )

    # Debug logging for API response
    print(f"\n=== DEBUG /users/profile for user {user.email} ===")
    print("Body data from DB:")
    print(f"  gender: {user.gender} (type: {type(user.gender)})")
    print(f"  age: {user.age} (type: {type(user.age)})")
    print(f"  height: {user.height} (type: {type(user.height)})")
    print(f"  weight: {user.weight} (type: {type(user.weight)})")
    print(
        f"  activity_level: {user.activity_level} (type: {type(user.activity_level)})"
    )
    print(f"  job_type: {user.job_type} (type: {type(user.job_type)})")
    print(
        f"  health_conditions: {user.health_conditions} (type: {type(user.health_conditions)})"
    )
    print(
        f"  coffee_cups_per_day: {user.coffee_cups_per_day} (type: {type(user.coffee_cups_per_day)})"
    )
    print(
        f"  alcohol_units_per_day: {user.alcohol_units_per_day} (type: {type(user.alcohol_units_per_day)})"
    )
    print(f"  timezone: {user.timezone} (type: {type(user.timezone)})")
    print("=== END DEBUG ===\n")

    return user


@router.put("/profile", response_model=UserResponse)
async def update_user_profile(
    user_update: UserUpdate,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Update user profile and preferences.

    Updates user settings like username, avatar, daily goal, notifications, etc.
    If body info is provided, automatically calculates new daily goal.
    """
    user = user_crud.get(db, id=current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )

    # Only an owned avatar may be equipped.
    if user_update.avatar_id and user_update.avatar_id != user.avatar_id:
        if not AvatarService.is_owned(user, user_update.avatar_id):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Bạn chưa sở hữu avatar này",
            )

    # Check if username is already taken (if being updated)
    if user_update.username and user_update.username != user.username:
        existing_user = user_crud.get_by_username(db, username=user_update.username)
        if existing_user:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST, detail="Username already taken"
            )

    # Check if this is an onboarding / body-info update
    onboarding_fields = [
        "gender",
        "age",
        "height",
        "weight",
        "activity_level",
        "job_type",
        "health_conditions",
    ]
    is_onboarding_update = any(
        getattr(user_update, field, None) is not None for field in onboarding_fields
    )

    if is_onboarding_update:
        # Convert UserUpdate to dict for onboarding service
        update_data = user_update.dict(exclude_unset=True)

        # Use onboarding service to calculate goal and update user
        OnboardingService.update_user_with_onboarding(user, update_data)

        # Commit the changes
        db.add(user)
        db.commit()
        db.refresh(user)

        return user
    else:
        # Regular profile update
        updated_user = user_crud.update(db, db_obj=user, obj_in=user_update)
        return updated_user


@router.get("/stats", response_model=UserStats)
async def get_user_stats(
    current_user_id: str = Depends(get_current_user_id), db: Session = Depends(get_db)
):
    """
    Get user statistics summary.

    Every figure here is derived on read, not taken from the counter columns on
    `users`. Those columns are never written by the API, so trusting them made
    the Level screen report 0 logs and 0 ml for anyone whose data came from
    actually using the app rather than a seed script.
    """
    user = user_crud.get(db, id=current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )

    # Recompute the streak on read so it resets after a skipped day even when
    # the user hasn't logged anything (the stored value is only updated on log).
    current_streak = StreakService.calculate_current_streak(db, current_user_id)
    if current_streak != user.current_streak:
        user_crud.update_stats(db, user_id=current_user_id, new_streak=current_streak)

    total_xp = authoritative_total_xp(db, user)
    logs_count, volume_ml = lifetime_totals(db, current_user_id)

    return UserStats(
        current_level=calculate_level_from_xp(total_xp)["level"],
        total_xp=total_xp,
        current_streak=current_streak,
        longest_streak=user.longest_streak,
        total_logs_count=logs_count,
        total_volume_ml=volume_ml,
        total_volume_liters=volume_ml / 1000.0,
    )


@router.post("/preferences")
async def update_user_preferences(
    preferences: UserPreferencesUpdate,
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """
    Update user preferences (batch update).

    Takes a closed schema, not a free-form dict: an unknown key is a 422 rather
    than a silent write to whatever column happens to share its name.
    """
    user = user_crud.update_preferences(
        db,
        user_id=current_user_id,
        preferences=preferences.model_dump(exclude_unset=True),
    )
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )

    return {"message": "Preferences updated successfully"}


@router.delete("/account")
async def delete_user_account(
    current_user_id: str = Depends(get_current_user_id), db: Session = Depends(get_db)
):
    """
    Delete the account and everything attached to it. Cannot be undone.

    Really deletes — this is the in-app deletion path Google Play requires, so
    it must not degrade to a deactivation the user has to email support about.
    Use POST /auth/deactivate if the intent is a reversible pause.

    Audit-log rows survive with their actor detached; see
    account_deletion_service for why.
    """
    user = user_crud.get(db, id=current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )

    try:
        report = account_deletion_service.purge_user_data(db, current_user_id)
        db.commit()
    except Exception:
        db.rollback()
        raise

    return {
        "message": "Account and all associated data have been permanently deleted.",
        "rows_deleted": report.rows_deleted,
    }


@router.post("/reactivate")
async def reactivate_user_account(
    current_user_id: str = Depends(get_current_user_id), db: Session = Depends(get_db)
):
    """
    Reactivate deactivated user account.

    Restores access to a previously deactivated account.
    """
    user = user_crud.reactivate(db, user_id=current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )

    return {"message": "Account reactivated successfully"}
