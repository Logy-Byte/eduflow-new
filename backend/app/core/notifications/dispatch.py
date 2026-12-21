"""Send one event according to the institution's notification policy.

Each role in the policy is contacted through the first channel that works: a
channel with no provider keys, or a recipient with no address for it, is skipped
and the next one is tried. Every attempt is recorded, so what actually happened
is on the log - including a call that could not be placed.
"""
from typing import Any, Dict, List, Optional

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.notifications import policy as policy_module
from app.core.notifications.comms_service import comms_service
from app.models import InstitutionSettings

_MATRIX_KEYS = {
    "attendance_absent",
    "notice_or_circular",
    "document_issued",
    "holiday_or_event_created",
    "inter_school_event_invite",
    "promotion_or_class_change",
}


async def _settings_row(db: AsyncSession, org_id: int) -> Optional[InstitutionSettings]:
    return (
        await db.execute(
            select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
        )
    ).scalar_one_or_none()


async def notify_event(
    db: AsyncSession,
    org_id: int,
    event_key: str,
    *,
    recipients: Dict[str, Any],
    context: Optional[Dict[str, Any]] = None,
    subject: Optional[str] = None,
    template_key: Optional[str] = None,
    sent_by: Optional[int] = None,
) -> Dict[str, Any]:
    row = await _settings_row(db, org_id)
    resolved = policy_module.resolve(row.notification_policy if row else None)
    entry = resolved.get(event_key)
    if entry is None:
        return {"event": event_key, "status": "unknown_event", "attempts": []}
    if not entry.get("enabled", True):
        return {"event": event_key, "status": "disabled", "attempts": []}

    channels = policy_module.channels_for(entry)
    ctx = dict(context or {})
    attempts: List[dict] = []
    delivered: List[dict] = []

    for role in entry["roles"]:
        targets = recipients.get(role) or []
        if isinstance(targets, dict):
            targets = [targets]
        for target in targets:
            if not target:
                continue
            name = target.get("name")
            email = target.get("email")
            phone = target.get("phone")
            done = False
            for channel in channels:
                outcome = {"role": role, "channel": channel, "target": email or phone or name}
                if channel == "in_app":
                    outcome.update(ok=True, detail="Recorded in the app log")
                elif channel == "email":
                    if not email:
                        outcome.update(ok=False, detail="No email address for this recipient")
                    else:
                        res = await comms_service.send_categorized_email(
                            category=ctx.get("category", "general"),
                            to_email=email,
                            recipient_name=name,
                            template_key=template_key,
                            context={
                                **ctx,
                                "recipient_name": name or ctx.get("recipient_name"),
                                "subject": subject or ctx.get("subject"),
                            },
                            db=db,
                            org_id=org_id,
                            sent_by=sent_by,
                            action_key=event_key if event_key in _MATRIX_KEYS else None,
                        )
                        outcome.update(
                            ok=bool(res.get("ok")),
                            detail=res.get("detail") or res.get("status"),
                        )
                else:
                    if not phone:
                        outcome.update(ok=False, detail="No phone number for this recipient")
                    else:
                        res = await comms_service.send_hub_message(
                            channel=channel,
                            to_phone=phone,
                            category=ctx.get("category", "general"),
                            recipient_name=name,
                            text=subject or ctx.get("message") or ctx.get("subject"),
                            context=ctx,
                            db=db,
                            org_id=org_id,
                            sent_by=sent_by,
                        )
                        outcome.update(
                            ok=bool(res.get("ok")),
                            detail=res.get("detail") or res.get("status"),
                        )
                attempts.append(outcome)
                if outcome["ok"]:
                    delivered.append({"role": role, "channel": channel})
                    done = True
                    break
            if not done:
                delivered.append({"role": role, "channel": None})

    return {
        "event": event_key,
        "severity": entry.get("severity"),
        "status": "sent" if any(d.get("channel") for d in delivered) else "not_sent",
        "delivered": delivered,
        "attempts": attempts,
    }
