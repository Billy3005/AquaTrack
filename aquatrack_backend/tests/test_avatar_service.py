"""Avatar ownership + coin purchase rules.

Ownership is permanent and comes from either a derived threshold
(level/streak) or a stored coin purchase. The default avatar is always owned;
mission avatars are never ownable yet.
"""

import pytest
from sqlalchemy.orm import Session

from app.models.user import User
from app.services.avatar_service import AvatarPurchaseError, AvatarService


def test_default_avatar_always_owned(db, user):
    assert AvatarService.is_owned(user, "giot_nuoc") is True


def test_level_avatar_owned_only_at_threshold(db, user):
    user.current_level = 5
    assert AvatarService.is_owned(user, "suoi_non") is False  # needs level 6
    user.current_level = 6
    assert AvatarService.is_owned(user, "suoi_non") is True


def test_streak_avatar_owned_at_longest_streak(db, user):
    user.longest_streak = 99
    assert AvatarService.is_owned(user, "long_thuy") is False
    user.longest_streak = 100
    assert AvatarService.is_owned(user, "long_thuy") is True


def test_coin_avatar_locked_until_purchased(db, user):
    user.coins = 5000
    assert AvatarService.is_owned(user, "thuy_linh") is False
    AvatarService.purchase(db, user, "thuy_linh")
    assert AvatarService.is_owned(user, "thuy_linh") is True
    assert user.coins == 5000 - 1100
    assert "thuy_linh" in user.owned_avatars


def test_purchase_rejected_without_enough_coins(db, user):
    user.coins = 100
    with pytest.raises(AvatarPurchaseError):
        AvatarService.purchase(db, user, "thuy_linh")  # costs 1100
    assert user.coins == 100


def test_cannot_buy_non_coin_avatar(db, user):
    user.coins = 9999
    with pytest.raises(AvatarPurchaseError):
        AvatarService.purchase(db, user, "long_thuy")  # streak-only
    with pytest.raises(AvatarPurchaseError):
        AvatarService.purchase(db, user, "lam_ha")  # mission


def test_dual_unlock_owned_by_level_or_coin(db, user):
    # dong_chay: Cấp 10 hoặc 280 xu
    user.current_level = 10
    assert AvatarService.is_owned(user, "dong_chay") is True
    # Already owned via level → buying is rejected.
    user.coins = 1000
    with pytest.raises(AvatarPurchaseError):
        AvatarService.purchase(db, user, "dong_chay")

    user.current_level = 1
    assert AvatarService.is_owned(user, "dong_chay") is False
    AvatarService.purchase(db, user, "dong_chay")
    assert AvatarService.is_owned(user, "dong_chay") is True


def test_unknown_avatar_never_owned(db, user):
    assert AvatarService.is_owned(user, "avatar_1") is False


def test_purchase_uses_the_stored_balance_not_a_stale_copy(db, user):
    """Two purchases sent together each start from their own copy of the user.
    The second must see what the first already spent and bought."""
    user.coins = 1200
    db.commit()

    other = Session(bind=db.get_bind())
    try:
        stale = other.get(User, user.id)
        assert stale.coins == 1200  # loaded before the first purchase lands

        AvatarService.purchase(db, user, "hai_lam")  # 900, leaves 300

        with pytest.raises(AvatarPurchaseError):
            AvatarService.purchase(other, stale, "thuy_linh")  # costs 1100
    finally:
        other.close()

    db.refresh(user)
    assert user.coins == 300
    assert user.owned_avatars == ["hai_lam"]


def test_same_avatar_is_never_charged_twice(db, user):
    user.coins = 5000
    db.commit()

    other = Session(bind=db.get_bind())
    try:
        stale = other.get(User, user.id)
        assert stale.owned_avatars in (None, [])
        AvatarService.purchase(db, user, "hai_lam")
        with pytest.raises(AvatarPurchaseError):
            AvatarService.purchase(other, stale, "hai_lam")
    finally:
        other.close()

    db.refresh(user)
    assert user.coins == 4100
    assert user.owned_avatars == ["hai_lam"]
