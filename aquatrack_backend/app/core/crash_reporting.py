"""Crash reporting (Sentry), limited to what is needed to fix a bug.

SDK 3.x collects request bodies, headers, IP addresses, local variables and AI
prompts unless told not to. This API handles passwords, body data and coach
chats, so every one of those categories is switched off, and exception
messages are scrubbed because database and validation errors quote user input.
"""

import re
from typing import Any, Dict, Optional

import sentry_sdk
from sentry_sdk.integrations.fastapi import FastApiIntegration
from sentry_sdk.integrations.starlette import StarletteIntegration

from app.core.config import settings

_OFF = {"mode": "off"}

DATA_COLLECTION: Dict[str, Any] = {
    "user_info": False,
    "cookies": _OFF,
    "http_headers": {"request": _OFF},
    "http_bodies": [],
    "url_query_params": _OFF,
    "graphql": {"document": False, "variables": False},
    "gen_ai": {"inputs": False, "outputs": False},
    "mcp": {"inputs": False, "outputs": False},
    "database_query_data": False,
    "queues": False,
    "stack_frame_variables": False,
}

_MAX_MESSAGE = 300
_EMAIL = re.compile(r"[^\s@'\"<>()\[\]=,;:]+@[^\s@'\"<>()\[\]=,;:]+")
_TOKEN = re.compile(r"\beyJ[\w-]+\.[\w-]+\.[\w-]*")
# Quoted text and long digit runs are where drivers and parsers echo input.
_QUOTED = re.compile(r"'[^']*'|\"[^\"]*\"")
_KEY_DETAIL = re.compile(r"=\s*\([^)]*\)")
# These quote type and attribute names, which is the clue needed to fix them.
_CODE_ERRORS = {"AttributeError", "TypeError", "NameError", "ImportError"}


def scrub_message(message: str, keep_quotes: bool = False) -> str:
    """First line only, without quoted values, emails or tokens."""
    first_line = next((ln for ln in message.splitlines() if ln.strip()), "")
    patterns = [_TOKEN, _EMAIL, _KEY_DETAIL]
    if not keep_quotes:
        patterns.append(_QUOTED)
    for pattern in patterns:
        first_line = pattern.sub("[removed]", first_line)
    return first_line.strip()[:_MAX_MESSAGE]


def before_send(event: Dict[str, Any], hint: Dict[str, Any]) -> Dict[str, Any]:
    for exception in (event.get("exception") or {}).get("values") or []:
        if isinstance(exception.get("value"), str):
            exception["value"] = scrub_message(
                exception["value"], keep_quotes=exception.get("type") in _CODE_ERRORS
            )

    # The route and method say where it broke; nothing else is needed.
    request = event.get("request")
    if request:
        event["request"] = {
            key: request[key] for key in ("method", "url") if key in request
        }
    event.pop("user", None)
    event.pop("breadcrumbs", None)
    event.pop("server_name", None)
    return event


def init_crash_reporting(dsn: Optional[str] = None, **overrides: Any) -> bool:
    """Start reporting if a DSN is configured. Returns whether it is on."""
    dsn = settings.SENTRY_DSN if dsn is None else dsn
    if not dsn:
        return False

    options: Dict[str, Any] = {
        "dsn": dsn,
        "environment": settings.ENVIRONMENT,
        "release": settings.SENTRY_RELEASE or None,
        "integrations": [StarletteIntegration(), FastApiIntegration()],
        # Keeps the Anthropic, OpenAI, SQLAlchemy and HTTP client hooks out.
        "auto_enabling_integrations": False,
        "data_collection": DATA_COLLECTION,
        "max_request_body_size": "never",
        "max_breadcrumbs": 0,
        # Crashes only: no performance tracing, no headers on outgoing calls.
        "traces_sample_rate": None,
        "trace_propagation_targets": [],
        "before_send": before_send,
    }
    options.update(overrides)
    try:
        sentry_sdk.init(**options)
    except Exception as error:  # A bad DSN must not stop the API from starting.
        print(f"Crash reporting disabled: {type(error).__name__}")
        return False
    return True
