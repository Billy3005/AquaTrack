"""Shop endpoints — the coin storefront (ADR 0004).

Avatar purchases live in `/avatars`. This router covers the rest of the Shop:
the one-time **Streak Freeze** consumable and **Avatar Frames** (ADR 0014).
"""

from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user_id
from app.crud import user_crud
from app.models.user import User
from app.services.avatar_frame_service import (
    FRAME_PRICES,
    FrameError,
    equip_frame,
    purchase_frame,
)
from app.services.streak_service import FreezePurchaseError, StreakService

router = APIRouter()


class StreakFreezeStatus(BaseModel):
    owned: bool
    price: int


class StreakFreezePurchaseResponse(BaseModel):
    owned: bool
    coins: int
    price: int


@router.get("/streak-freeze", response_model=StreakFreezeStatus)
async def get_streak_freeze_status(
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """Whether the user currently owns a Streak Freeze, and its price.

    Reconciles first: a Freeze that already burned on a missed night shows as
    consumed (repurchasable) the moment the Shop is opened.
    """
    StreakService.reconcile_freeze(db, current_user_id)
    user = user_crud.get(db, current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )
    return StreakFreezeStatus(
        owned=bool(user.streak_freeze_owned),
        price=StreakService.STREAK_FREEZE_PRICE,
    )


@router.post("/streak-freeze/purchase", response_model=StreakFreezePurchaseResponse)
async def purchase_streak_freeze(
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
):
    """Buy one Streak Freeze. Binary inventory — rejects if already owned."""
    user = user_crud.get(db, current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="User not found"
        )

    try:
        user = StreakService.purchase_freeze(db, user)
    except FreezePurchaseError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))

    return StreakFreezePurchaseResponse(
        owned=bool(user.streak_freeze_owned),
        coins=user.coins,
        price=StreakService.STREAK_FREEZE_PRICE,
    )


class FrameItem(BaseModel):
    id: str
    price: int
    owned: bool


class FrameShop(BaseModel):
    """Every frame call answers with the whole state, so the app never guesses."""

    frames: List[FrameItem]
    equipped: Optional[str]
    coins: int


class EquipFrameRequest(BaseModel):
    frame_id: Optional[str] = None  # null takes the frame off


def _frame_shop(user: User) -> FrameShop:
    owned = user.owned_frames or []
    return FrameShop(
        frames=[
            FrameItem(id=frame_id, price=price, owned=frame_id in owned)
            for frame_id, price in FRAME_PRICES.items()
        ],
        equipped=user.frame_id,
        coins=user.coins or 0,
    )


def _current_user(
    current_user_id: str = Depends(get_current_user_id),
    db: Session = Depends(get_db),
) -> User:
    user = user_crud.get(db, current_user_id)
    if not user:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND, detail="Không tìm thấy tài khoản"
        )
    return user


@router.get("/frames", response_model=FrameShop)
async def get_frames(user: User = Depends(_current_user)):
    """Avatar Frames with prices, which ones are owned and which one is worn."""
    return _frame_shop(user)


@router.post("/frames/{frame_id}/purchase", response_model=FrameShop)
async def buy_frame(
    frame_id: str,
    user: User = Depends(_current_user),
    db: Session = Depends(get_db),
):
    """Buy a frame. It is not put on until the user equips it."""
    try:
        return _frame_shop(purchase_frame(db, user, frame_id))
    except FrameError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))


@router.put("/frames/equipped", response_model=FrameShop)
async def wear_frame(
    body: EquipFrameRequest,
    user: User = Depends(_current_user),
    db: Session = Depends(get_db),
):
    """Wear an owned frame, or send null to take it off."""
    try:
        return _frame_shop(equip_frame(db, user, body.frame_id))
    except FrameError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))
