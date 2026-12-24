"""Avatar Frames (ADR 0014): buying, wearing, and who can see them."""

import re
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import get_current_user_id
from app.main import app
from app.models import User
from app.services.avatar_frame_service import (
    FRAME_PRICES,
    FrameError,
    purchase_frame,
)
from app.services.friends_view_service import _entry

URL = "/api/v1/shop/frames"


@pytest.fixture
def client(db, user):
    app.dependency_overrides[get_db] = lambda: db
    app.dependency_overrides[get_current_user_id] = lambda: user.id
    user.coins = 500
    db.commit()
    yield TestClient(app)
    app.dependency_overrides.clear()


def test_a_new_user_owns_no_frame(client):
    body = client.get(URL).json()

    assert [(f["id"], f["price"]) for f in body["frames"]] == list(FRAME_PRICES.items())
    assert not any(f["owned"] for f in body["frames"])
    assert body["equipped"] is None and body["coins"] == 500


def test_buy_wear_and_take_off(client, db, user):
    bought = client.post(f"{URL}/koi/purchase").json()
    assert bought["coins"] == 100
    assert [f["id"] for f in bought["frames"] if f["owned"]] == ["koi"]
    assert bought["equipped"] is None

    worn = client.put(f"{URL}/equipped", json={"frame_id": "koi"}).json()
    assert worn["equipped"] == "koi"
    assert (
        _entry(
            user,
            {"hydration_percentage": 0, "daily_goal_achieved": 0, "total_volume_ml": 0},
        )["frame_id"]
        == "koi"
    )

    off = client.put(f"{URL}/equipped", json={"frame_id": None}).json()
    assert off["equipped"] is None
    assert [f["id"] for f in off["frames"] if f["owned"]] == ["koi"]


@pytest.mark.parametrize(
    "coins, frame_id, message",
    [
        (79, "ripple", "Không đủ xu"),
        (500, "gold", "Khung này không tồn tại"),
    ],
)
def test_refused_purchases_cost_nothing(client, db, user, coins, frame_id, message):
    user.coins = coins
    db.commit()

    response = client.post(f"{URL}/{frame_id}/purchase")

    assert response.status_code == 400 and response.json()["detail"] == message
    db.refresh(user)
    assert user.coins == coins and not user.owned_frames


def test_only_an_owned_frame_can_be_worn(client):
    response = client.put(f"{URL}/equipped", json={"frame_id": "koi"})
    assert response.status_code == 400
    assert response.json()["detail"] == "Bạn chưa có khung này"


def test_a_double_tap_charges_once(client, db, user):
    other = Session(bind=db.get_bind())
    try:
        stale = other.get(User, user.id)
        assert not stale.owned_frames
        purchase_frame(db, user, "lotus")
        with pytest.raises(FrameError):
            purchase_frame(other, stale, "lotus")
    finally:
        other.close()

    db.refresh(user)
    assert user.coins == 320 and user.owned_frames == ["lotus"]


def test_the_app_has_a_drawing_for_every_frame():
    dart = (
        Path(__file__).parents[2]
        / "aquatrack_app/lib/features/avatars/widgets/avatar_frame.dart"
    )
    if not dart.exists():
        pytest.skip("app sources are not here")
    names = re.search(r"enum AvatarFrameStyle \{([^}]*)\}", dart.read_text("utf-8"))
    assert [n.strip() for n in names.group(1).split(",")] == list(FRAME_PRICES)
