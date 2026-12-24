"""Quest, achievement and avatar catalogs: what users read, and can reach."""

import re

from app.services.achievement_service import CATALOG
from app.services.avatar_service import AVATAR_CATALOG, AvatarService
from app.services.quest_service import DAILY_QUESTS, WEEKLY_QUESTS

# English words that used to leak into Vietnamese sentences.
ENGLISH = re.compile(
    r"\b(hydration|hydrator|streak|scan|chat|hero|community|centurion|ai)\b",
    re.IGNORECASE,
)


def test_quests_and_achievements_read_as_plain_vietnamese():
    texts = [
        text
        for quest in DAILY_QUESTS + WEEKLY_QUESTS
        for text in (quest.name, quest.description)
    ] + [text for a in CATALOG for text in (a.name, a.description)]
    assert [t for t in texts if ENGLISH.search(t)] == []


def test_achievement_titles_are_not_repeated():
    titles = [a.name.lower() for a in CATALOG]
    assert len(titles) == len(set(titles))


def test_every_avatar_can_be_unlocked():
    unreachable = [
        spec.id
        for spec in AVATAR_CATALOG.values()
        if not (spec.default or spec.level_req or spec.streak_req or spec.coin_price)
    ]
    assert unreachable == []


def test_lam_ha_opens_with_a_thirty_day_streak(db, user):
    user.longest_streak = 29
    assert not AvatarService.is_owned(user, "lam_ha")
    user.longest_streak = 30
    assert AvatarService.is_owned(user, "lam_ha")
