"""One alert mail per distinct server error, not one per request.

Errors are grouped by method, route pattern and error type. The first one
schedules a flush; the flush sends a single mail with the count and the times.

The mail is deliberately narrow: method, route pattern, an opaque request id,
the error type, when it happened and how many times. Tracebacks, request URLs,
institution names, user ids and request values stay in the server logs, where
they cannot leave the system in plain email. Nothing here may slow or break the
request that failed: sending happens in the background and every failure inside
this module is swallowed and logged.
"""
import asyncio
import logging
import os
import traceback
import uuid
from datetime import datetime, timezone
from typing import Dict

logger = logging.getLogger("eduflow.error_alerts")

DEFAULT_RECIPIENT = "easybillissue@logybyte.in"
WINDOW_SECONDS = 60
UNKNOWN_ROUTE = "unknown route"

_groups: Dict[str, dict] = {}


def _route_pattern(request):
    """The matched route template, never the concrete URL."""
    scope = getattr(request, "scope", None) or {}
    route_obj = scope.get("route")
    path = getattr(route_obj, "path", None)
    if not path:
        return UNKNOWN_ROUTE
    return str(path)


def _request_id(request):
    state = getattr(request, "state", None)
    existing = getattr(state, "request_id", None) if state is not None else None
    return existing or uuid.uuid4().hex[:12]


def _record(request, label, exc=None):
    method = getattr(request, "method", "?")
    route = _route_pattern(request)
    sig = f"{method} {route} :: {label}"
    now = datetime.now(timezone.utc)
    group = _groups.get(sig)
    if group is None:
        group = {
            "signature": sig,
            "method": method,
            "route": route,
            "exception": label,
            "count": 0,
            "first": now,
            "last": now,
            "request_id": _request_id(request),
        }
        _groups[sig] = group
    group["count"] += 1
    group["last"] = now
    if exc is not None:
        # Full diagnostics stay in the logs.
        logger.error(
            "Server error %s (request %s): %s",
            sig,
            group["request_id"],
            "".join(traceback.format_exception(type(exc), exc, exc.__traceback__))[-4000:],
        )
    return group


def record(request, exc):
    """Record an unhandled exception and return its alert group."""
    return _record(request, type(exc).__name__, exc)


def record_status(request, status_code):
    """Record a response that came back as a server error without raising."""
    return _record(request, f"HTTP {status_code} response")


async def _flush_one(sig):
    await asyncio.sleep(WINDOW_SECONDS)
    group = _groups.pop(sig, None)
    if not group:
        return
    try:
        from app.core.db import AsyncSessionLocal
        from app.core.notifications.comms_service import comms_service

        recipient = os.environ.get("EDUFLOW_ERROR_ALERT_EMAIL", DEFAULT_RECIPIENT)
        async with AsyncSessionLocal() as db:
            context = {
                "subject": f"[EduFlow] {group['exception']} on {group['method']} {group['route']}",
                "message": (
                    f"Method: {group['method']}\n"
                    f"Route: {group['route']}\n"
                    f"Request id: {group['request_id']}\n"
                    f"Error: {group['exception']}\n"
                    f"Count: {group['count']}\n"
                    f"First seen: {group['first'].isoformat()}\n"
                    f"Last seen: {group['last'].isoformat()}\n\n"
                    "Traceback and request details are in the server logs under this request id."
                ),
                "school_name": "EduFlow",
                "recipient_name": "EduFlow alerts",
            }
            res = await comms_service.send_categorized_email(
                category="general",
                to_email=recipient,
                recipient_name="EduFlow alerts",
                template_key="server_error_alert",
                context=context,
                db=db,
            )
            if not res.get("ok"):
                logger.error(
                    "Server error alert not sent (%s) for %s",
                    res.get("detail"),
                    group["signature"],
                )
    except Exception:
        logger.exception("Server error alert failed for %s", sig)


def schedule(group):
    try:
        loop = asyncio.get_running_loop()
        loop.create_task(_flush_one(group["signature"]))
    except RuntimeError:
        logger.error("Server error (no loop to alert): %s", group["signature"])
