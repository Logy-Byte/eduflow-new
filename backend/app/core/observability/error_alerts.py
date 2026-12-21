"""One alert mail per distinct server error, not one per request.

Unhandled exceptions are grouped by method, route and exception type. The first
one schedules a flush; the flush sends a single mail with the count, the first
and last occurrence and a sample traceback. Nothing here may slow or break the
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

_groups: Dict[str, dict] = {}


def record(request, exc):
    method = getattr(request, "method", "?")
    route_obj = getattr(request, "scope", {}).get("route")
    route = str(getattr(route_obj, "path", None) or getattr(request, "url", ""))
    sig = f"{method} {route} :: {type(exc).__name__}"
    now = datetime.now(timezone.utc)
    group = _groups.get(sig)
    if group is None:
        state = getattr(request, "state", None)
        group = {
            "signature": sig,
            "method": method,
            "route": route,
            "exception": type(exc).__name__,
            "count": 0,
            "first": now,
            "last": now,
            "request_id": getattr(state, "request_id", None) or uuid.uuid4().hex[:12],
            "user_id": getattr(state, "user_id", None),
            "user_role": getattr(state, "user_role", None),
            "org": getattr(state, "org_name", None) or getattr(state, "org_slug", None),
            "traceback": "".join(
                traceback.format_exception(type(exc), exc, exc.__traceback__)
            )[-4000:],
        }
        _groups[sig] = group
    group["count"] += 1
    group["last"] = now
    return group


async def _flush_one(sig):
    await asyncio.sleep(WINDOW_SECONDS)
    group = _groups.pop(sig, None)
    if not group:
        return
    try:
        from app.core.db import SessionLocal
        from app.core.notifications.comms_service import comms_service

        recipient = os.environ.get("EDUFLOW_ERROR_ALERT_EMAIL", DEFAULT_RECIPIENT)
        async with SessionLocal() as db:
            context = {
                "subject": f"[EduFlow] {group['exception']} on {group['method']} {group['route']}",
                "message": (
                    f"Route: {group['method']} {group['route']}\n"
                    f"Institution: {group['org'] or 'unknown'}\n"
                    f"User: {group['user_id'] or 'anonymous'}\n"
                    f"Request id: {group['request_id']}\n"
                    f"Exception: {group['exception']}\n"
                    f"Occurrences: {group['count']} between {group['first']} and {group['last']}\n\n"
                    f"{group['traceback']}"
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
        logger.error("Unhandled server error (no loop to alert): %s", group["signature"])
