"""Avatar Frames: cosmetic borders bought with coins (ADR 0014).

Only ids and prices live here. The drawings are in the app's
`avatar_frame.dart`, whose enum names must match these ids.
"""

from typing import Optional

from sqlalchemy.orm import Session

from app.crud.user import lock_user
from app.models.user import User

# Cheapest first; this is also the order the Shop shows them in.
FRAME_PRICES: dict[str, int] = {
    "ripple": 80,
    "bubbles": 120,
    "lotus": 180,
    "coral": 220,
    "ice": 260,
    "koi": 400,
}


class FrameError(Exception):
    """A purchase or equip that cannot be done; the message is for the user."""


def purchase_frame(db: Session, user: User, frame_id: str) -> User:
    price = FRAME_PRICES.get(frame_id)
    if price is None:
        raise FrameError("Khung này không tồn tại")

    user = lock_user(db, user.id)
    owned = list(user.owned_frames or [])
    if frame_id in owned:
        raise FrameError("Bạn đã có khung này")
    if (user.coins or 0) < price:
        raise FrameError("Không đủ xu")

    user.coins -= price
    # A new list, so SQLAlchemy sees the JSON column change.
    user.owned_frames = owned + [frame_id]
    db.commit()
    db.refresh(user)
    return user


def equip_frame(db: Session, user: User, frame_id: Optional[str]) -> User:
    """Wear an owned frame, or none at all."""
    if frame_id is not None and frame_id not in (user.owned_frames or []):
        raise FrameError("Bạn chưa có khung này")
    user.frame_id = frame_id
    db.commit()
    db.refresh(user)
    return user
