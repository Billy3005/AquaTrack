"""Requests sent together must never create, lose or double-spend coins.

Each test starts the second request from a copy loaded before the first one
landed, which is what two requests at the same moment see.
"""

from contextlib import contextmanager

import pytest
from sqlalchemy.orm import Session

from app.core.leveling import reconcile_level_coins
from app.models import CoinGift, Referral, User
from app.services import gifts_service, quest_service, referral_service
from app.services.quest_service import QuestAlreadyClaimed


@contextmanager
def _second_request(db, *user_ids):
    other = Session(bind=db.get_bind())
    try:
        yield other, [other.get(User, uid) for uid in user_ids]
    finally:
        other.close()


def _person(db, user_id, coins=0, **fields):
    db.add(
        User(
            id=user_id,
            email=f"{user_id}@example.com",
            hashed_password="x",
            coins=coins,
            timezone="Asia/Ho_Chi_Minh",
            **fields,
        )
    )
    db.commit()


def _coins(db, user_id):
    db.expire_all()
    return db.get(User, user_id).coins


@pytest.fixture
def friends(db, monkeypatch):
    monkeypatch.setattr(gifts_service.friend_crud, "are_friends", lambda *a, **k: True)
    _person(db, "an", coins=60)
    _person(db, "binh", coins=0)


def test_a_double_tap_cannot_gift_the_same_coins_twice(db, friends):
    with _second_request(db, "an", "binh") as (other, _):
        first = gifts_service.send_coin_gift(
            db, sender_id="an", receiver_id="binh", amount=50
        )
        second = gifts_service.send_coin_gift(
            other, sender_id="an", receiver_id="binh", amount=50
        )
        other.rollback()

    assert first["success"] and not second["success"]
    assert (_coins(db, "an"), _coins(db, "binh")) == (10, 50)
    assert db.query(CoinGift).count() == 1


def test_gift_limit_still_applies(db, friends):
    db.get(User, "an").coins = 500
    db.commit()
    results = [
        gifts_service.send_coin_gift(db, sender_id="an", receiver_id="binh", amount=50)[
            "success"
        ]
        for _ in range(3)
    ]
    assert results == [True, True, False]


def test_two_quests_claimed_together_both_pay(db, monkeypatch):
    _person(db, "an", coins=0)
    monkeypatch.setattr(quest_service, "_is_done", lambda *a, **k: True)
    paid = [
        quest_id
        for quest_id, definition in quest_service._ALL_DEFS.items()
        if definition.reward_coin and not definition.is_chest
    ][:2]
    expected = sum(quest_service._ALL_DEFS[q].reward_coin for q in paid)

    with _second_request(db, "an") as (other, (stale,)):
        quest_service.claim_quest(db, db.get(User, "an"), paid[0])
        quest_service.claim_quest(other, stale, paid[1])
        with pytest.raises(QuestAlreadyClaimed):
            quest_service.claim_quest(other, stale, paid[0])

    assert _coins(db, "an") == expected


def test_a_level_is_paid_once(db):
    _person(db, "an", coins=0, coins_granted_up_to_level=1)
    with _second_request(db, "an") as (other, (stale,)):
        first = reconcile_level_coins(db, db.get(User, "an"), 5000)
        second = reconcile_level_coins(other, stale, 5000)

    assert first > 0 and second == 0
    assert _coins(db, "an") == first


def test_the_welcome_bonus_is_paid_once(db):
    _person(db, "an")
    _person(db, "binh", coins=100)
    db.add(Referral(referrer_id="an", referred_id="binh"))
    db.commit()
    with _second_request(db, "binh") as (other, _):
        other.query(Referral).all()  # still pending in the second request
        assert referral_service.validate_referral(db, referred_id="binh")
        assert not referral_service.validate_referral(other, referred_id="binh")

    assert _coins(db, "binh") == 100 + referral_service.WELCOME_BONUS_COINS
