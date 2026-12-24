"""AI Coach: answers a chat message using the user's real hydration numbers.

Provider ladder: Anthropic Claude > OpenAI > Ollama (local dev) > rules. All of
them get the same instructions and facts, so the answer never depends on a
number the client sent or on a goal that is not the user's own.
"""

import asyncio
import logging
import re
import time
from collections import defaultdict
from dataclasses import dataclass
from datetime import timedelta
from typing import Callable, Dict, List, Optional, Sequence, Tuple

from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.text_format import format_ml
from app.core.time_utils import local_date_of, user_now
from app.crud.intake_log import intake_log_crud
from app.models.conversation import Conversation
from app.models.user import User
from app.services.water_goal import needs_medical_advice

try:
    import ollama
except ImportError:
    ollama = None

try:
    import openai
except ImportError:
    openai = None

try:
    import anthropic
except ImportError:
    anthropic = None

logger = logging.getLogger(__name__)

OPENAI_MODEL = "gpt-3.5-turbo"
OLLAMA_MODEL = "qwen2.5:3b"

# Must stay below the app's own receive timeout, so a slow provider still leaves
# time for the rule-based answer.
PROVIDER_TIMEOUT_SECONDS = 12.0
# Room for models that think before they answer; the prompt keeps replies short.
MAX_OUTPUT_TOKENS = 2000
HISTORY_MESSAGES = 10
HISTORY_CHARS = 1000
# A provider that is down fails on every message; one alert an hour is enough.
ALERT_INTERVAL_SECONDS = 3600

INSTRUCTIONS = """Bạn là Coach trong Wafubi, ứng dụng ghi và nhắc uống nước cho người Việt.

Trả lời đúng điều người dùng vừa hỏi, bằng tiếng Việt thân thiện, 1 đến 3 câu ngắn. Xưng "mình", gọi "bạn". Viết chữ thường, không markdown, không emoji.

Số liệu:
- Chỉ dùng số trong phần "Số liệu của người dùng". Không đoán số không có ở đó.
- Phần đó là mới nhất. Nếu khác với câu trước trong cuộc trò chuyện thì dùng phần đó.
- Bạn không ghi nước thay người dùng được. Khi họ kể vừa uống, nhắc họ bấm nút ghi nước.

An toàn:
- Bạn không phải bác sĩ. Khi người dùng hỏi về bệnh, thuốc, thai kỳ hoặc kể triệu chứng, khuyên họ hỏi bác sĩ và không tự đưa ra lượng nước.
- Nếu có dấu hiệu nặng như lú lẫn, ngất, đau ngực, không tiểu được hoặc nôn liên tục, khuyên họ đi khám ngay hoặc gọi 115.
- Không khuyên uống dồn. Mỗi lần gợi ý nhiều nhất một ly 250 ml.
- Không hứa nước chữa bệnh, giảm cân hay làm đẹp da.

Nếu câu hỏi không liên quan tới uống nước hay thói quen hằng ngày, trả lời thật ngắn rồi quay lại chủ đề uống nước."""

UNANSWERABLE = "Mình chưa trả lời được câu này. Bạn thử hỏi cách khác nhé."
ASK_A_DOCTOR = (
    "Chuyện này bạn nên hỏi bác sĩ, vì lượng nước phù hợp còn tùy tình trạng của bạn. "
    "Nếu thấy lú lẫn, ngất, đau ngực hoặc nôn liên tục, hãy đi khám ngay hoặc gọi 115."
)

_HEALTH_WORDS = (
    "bệnh",
    "thuốc",
    "đau",
    "sỏi",
    "bầu",
    "mang thai",
    "thai kỳ",
    "nôn",
    "ngất",
    "chóng mặt",
    "sốt",
    "phù",
    "tiểu đường",
    "huyết áp",
    "bác sĩ",
)


@dataclass(frozen=True)
class CoachFacts:
    """The only numbers the coach may talk about."""

    total_ml: int
    goal_ml: int
    drink_count: int
    hour: int
    days_logged: int = 0  # in the 7 days before today
    days_on_goal: int = 0
    average_ml: int = 0  # over the days with at least one drink
    follows_doctor: bool = False  # kidney or heart condition: never push water

    @property
    def remaining_ml(self) -> int:
        return max(0, self.goal_ml - self.total_ml)

    @property
    def next_drink_ml(self) -> Optional[int]:
        """One modest glass, or nothing when more water should not be suggested."""
        if self.follows_doctor or self.remaining_ml == 0:
            return None
        return max(100, min(250, round(self.remaining_ml / 50) * 50))


@dataclass(frozen=True)
class CoachReply:
    text: str
    # (label, action); the app understands "log_water:<ml>" and "open_<screen>".
    quick_replies: Tuple[Tuple[str, Optional[str]], ...] = ()


def load_facts(db: Session, user: User) -> CoachFacts:
    """Read today's and last week's numbers in the user's own time zone."""
    tz_name = user.timezone
    now = user_now(tz_name)
    today = now.date()
    goal = user.daily_goal_ml or settings.DEFAULT_DAILY_GOAL_ML
    stats = intake_log_crud.get_daily_stats(db, user.id, today, tz_name=tz_name)

    per_day: Dict = defaultdict(int)
    for log in intake_log_crud.get_by_user_date_range(
        db,
        user.id,
        today - timedelta(days=7),
        today - timedelta(days=1),
        tz_name=tz_name,
    ):
        per_day[local_date_of(log.logged_at, tz_name)] += log.effective_volume_ml

    return CoachFacts(
        total_ml=stats["total_effective_ml"],
        goal_ml=goal,
        drink_count=stats["log_count"],
        hour=now.hour,
        days_logged=len(per_day),
        days_on_goal=sum(1 for ml in per_day.values() if ml >= goal),
        average_ml=round(sum(per_day.values()) / len(per_day)) if per_day else 0,
        follows_doctor=needs_medical_advice(user.health_conditions),
    )


def describe_facts(facts: CoachFacts) -> str:
    lines = [
        "Số liệu của người dùng:",
        f"- Bây giờ là {facts.hour} giờ.",
        f"- Hôm nay đã uống {format_ml(facts.total_ml)} trong {facts.drink_count} lần.",
    ]
    if facts.follows_doctor:
        lines.append(
            "- Người dùng cần uống theo lượng nước bác sĩ chỉ định. Không nói nên uống "
            "bao nhiêu, không giục uống thêm, không nhắc còn thiếu bao nhiêu."
        )
    else:
        lines.append(
            f"- Mục tiêu mỗi ngày là {format_ml(facts.goal_ml)}, "
            + (
                f"còn {format_ml(facts.remaining_ml)}."
                if facts.remaining_ml
                else "hôm nay đã đủ, không cần giục uống thêm."
            )
        )
    if facts.days_logged:
        week = (
            f"- 7 ngày trước đó: ghi nước {facts.days_logged} ngày, "
            f"trung bình {format_ml(facts.average_ml)} mỗi ngày có ghi"
        )
        if not facts.follows_doctor:
            week += f", đạt mục tiêu {facts.days_on_goal} ngày"
        lines.append(week + ".")
    else:
        lines.append("- 7 ngày trước đó chưa ghi lần uống nào.")
    return "\n".join(lines)


def build_messages(
    message: str, history: Sequence[Conversation]
) -> List[Dict[str, str]]:
    """Earlier turns in time order, then the new message; starts with the user."""
    turns = [
        {
            "role": "user" if item.message_type == "user" else "assistant",
            "content": item.content[:HISTORY_CHARS],
        }
        for item in history
        if item.message_type in ("user", "ai") and item.content.strip()
    ]
    while turns and turns[0]["role"] != "user":
        turns.pop(0)
    return turns + [{"role": "user", "content": message}]


def rule_based_reply(message: str, facts: CoachFacts) -> str:
    """Used when no AI provider answers. Says only what the numbers support."""
    text = message.lower()
    words = re.findall(r"\w+", text)

    if any(word in text for word in _HEALTH_WORDS):
        return ASK_A_DOCTOR

    drunk = f"Hôm nay bạn đã uống {format_ml(facts.total_ml)}"
    if facts.follows_doctor:
        progress = (
            f"{drunk}. Lượng nước phù hợp với bạn nên theo chỉ định của bác sĩ, "
            "mình chỉ giúp bạn ghi lại cho dễ theo dõi."
        )
    elif facts.remaining_ml == 0:
        progress = f"{drunk}, đủ mục tiêu {format_ml(facts.goal_ml)} rồi."
    elif facts.hour >= 21:
        progress = (
            f"{drunk} trên mục tiêu {format_ml(facts.goal_ml)}. Muộn rồi, bạn đừng uống dồn, "
            "mai mình uống đều hơn từ sáng nhé."
        )
    elif facts.total_ml == 0:
        progress = (
            f"Hôm nay bạn chưa ghi lần uống nào. Mục tiêu là {format_ml(facts.goal_ml)}, "
            "bắt đầu bằng một ly nhỏ nhé."
        )
    else:
        progress = (
            f"{drunk}, còn {format_ml(facts.remaining_ml)} nữa là đủ mục tiêu "
            f"{format_ml(facts.goal_ml)}. Chia ra từng ly nhỏ cho dễ uống nhé."
        )

    if "nhắc" in words:
        return (
            "Bạn đặt giờ nhắc trong mục Nhắc nhở nhé. "
            "Chọn những lúc bạn hay quên, như giữa buổi sáng và giữa buổi chiều."
        )
    if "mệt" in words:
        return (
            "Mệt có thể do nhiều nguyên nhân, như thiếu ngủ, căng thẳng hay uống ít nước. "
            f"{progress} Nếu mệt kéo dài, bạn nên đi khám."
        )
    if len(words) <= 4 and {"chào", "hello", "hi", "hey"} & set(words):
        return f"Chào bạn. {progress}"
    return progress


def quick_replies_for(
    message: str, facts: CoachFacts
) -> Tuple[Tuple[str, Optional[str]], ...]:
    text = message.lower()
    replies: List[Tuple[str, Optional[str]]] = []
    if facts.next_drink_ml:
        replies.append(
            (
                f"Vừa uống {format_ml(facts.next_drink_ml)}",
                f"log_water:{facts.next_drink_ml}",
            )
        )
    if "cơ thể" in text:
        replies.append(("Xem nước trong cơ thể", "open_body"))
    if "nhắc" in text or facts.days_logged < 3:
        replies.append(("Đặt nhắc nhở", "open_reminders"))
    else:
        replies.append(("Xem thống kê", "open_stats"))
    return tuple(replies)


class Refused(Exception):
    """The provider declined to answer; asking another one is not the fix."""


class AICoachService:
    def __init__(self) -> None:
        self.anthropic_client = None
        self.openai_client = None
        self.ollama_model: Optional[str] = None
        self._last_alert: Dict[str, float] = {}

        if anthropic and settings.ANTHROPIC_API_KEY:
            self.anthropic_client = anthropic.Anthropic(
                api_key=settings.ANTHROPIC_API_KEY,
                timeout=PROVIDER_TIMEOUT_SECONDS,
                max_retries=0,
            )
        if openai and settings.OPENAI_API_KEY:
            self.openai_client = openai.OpenAI(
                api_key=settings.OPENAI_API_KEY,
                timeout=PROVIDER_TIMEOUT_SECONDS,
                max_retries=0,
            )
        if ollama:
            try:
                names = [m["name"] for m in ollama.list().get("models", [])]
                if names:
                    self.ollama_model = (
                        OLLAMA_MODEL if OLLAMA_MODEL in names else names[0]
                    )
            except Exception:
                logger.info("Ollama is not running")

        print(
            f"AI Coach providers: {[n for n, _ in self._providers()] or 'rules only'}"
        )

    def _providers(self) -> List[Tuple[str, Callable[[str, List[Dict]], str]]]:
        available = []
        if self.anthropic_client:
            available.append(("anthropic", self._ask_anthropic))
        if self.openai_client:
            available.append(("openai", self._ask_openai))
        if self.ollama_model:
            available.append(("ollama", self._ask_ollama))
        return available

    async def reply(
        self,
        message: str,
        facts: CoachFacts,
        history: Sequence[Conversation] = (),
    ) -> CoachReply:
        buttons = quick_replies_for(message, facts)
        system = f"{INSTRUCTIONS}\n\n{describe_facts(facts)}"
        messages = build_messages(message, history)

        for name, ask in self._providers():
            try:
                text = await asyncio.to_thread(ask, system, messages)
            except Refused:
                return CoachReply(UNANSWERABLE, buttons)
            except Exception as error:
                self._report_failure(name, error)
                continue
            if text:
                return CoachReply(text, buttons)

        return CoachReply(rule_based_reply(message, facts), buttons)

    def _report_failure(self, provider: str, error: Exception) -> None:
        """Say what failed without the user's message; alert at most hourly."""
        now = time.monotonic()
        last = self._last_alert.get(provider)
        due = last is None or now - last >= ALERT_INTERVAL_SECONDS
        if due:
            self._last_alert[provider] = now
        logger.log(
            logging.ERROR if due else logging.INFO,
            "Coach provider %s failed: %s status=%s",
            provider,
            type(error).__name__,
            getattr(error, "status_code", None),
        )

    def _ask_anthropic(self, system: str, messages: List[Dict]) -> str:
        # No sampling or thinking parameters: newer models reject some of them,
        # and COACH_MODEL can be changed without a code change.
        response = self.anthropic_client.messages.create(
            model=settings.COACH_MODEL,
            max_tokens=MAX_OUTPUT_TOKENS,
            system=system,
            messages=messages,
        )
        if response.stop_reason == "refusal":
            raise Refused
        return "".join(b.text for b in response.content if b.type == "text").strip()

    def _ask_openai(self, system: str, messages: List[Dict]) -> str:
        response = self.openai_client.chat.completions.create(
            model=OPENAI_MODEL,
            max_tokens=300,
            messages=[{"role": "system", "content": system}, *messages],
        )
        return (response.choices[0].message.content or "").strip()

    def _ask_ollama(self, system: str, messages: List[Dict]) -> str:
        response = ollama.chat(
            model=self.ollama_model,
            messages=[{"role": "system", "content": system}, *messages],
            options={"num_predict": 300},
        )
        return response["message"]["content"].strip()


ai_coach_service = AICoachService()
