"""Every major action that can mail someone, and whether this institution sends it.

One entry per action. Each names the Mailflow template key it uses and who it
goes to. An institution turns an action off in its settings; a missing template
is reported rather than sent as something else.
"""
from typing import Dict, Optional

ACTIONS = [
    {"key": "student_admitted", "label": "Student admitted or enrolled",
     "template": "notice_broadcast", "recipients": ["student", "parent"]},
    {"key": "faculty_created", "label": "Faculty member added",
     "template": "school_owner_invite", "recipients": ["faculty"]},
    {"key": "owner_or_staff_invite", "label": "Owner or staff invite",
     "template": "school_owner_invite", "recipients": ["invitee"]},
    {"key": "fee_invoice_raised", "label": "Fee invoice raised",
     "template": "fee_reminder", "recipients": ["student", "parent"]},
    {"key": "payment_recorded", "label": "Payment recorded",
     "template": "payment_recorded", "recipients": ["student", "parent"]},
    {"key": "fee_due_reminder", "label": "Fee due reminder",
     "template": "fee_reminder", "recipients": ["parent"]},
    {"key": "exam_scheduled", "label": "Exam scheduled",
     "template": "exam_notification", "recipients": ["student", "parent", "faculty"]},
    {"key": "results_published", "label": "Results published",
     "template": "exam_notification", "recipients": ["student", "parent"]},
    {"key": "attendance_absent", "label": "Absence or attendance alert",
     "template": "notice_broadcast", "recipients": ["parent"]},
    {"key": "notice_or_circular", "label": "Notice or circular",
     "template": "notice_broadcast", "recipients": ["student", "parent", "faculty"]},
    {"key": "holiday_or_event_created", "label": "Holiday or event created",
     "template": "notice_broadcast", "recipients": ["student", "parent", "faculty"]},
    {"key": "inter_school_event_invite", "label": "Inter-school event invite",
     "template": "notice_broadcast", "recipients": ["other school admin"]},
    {"key": "password_reset", "label": "Password reset",
     "template": "password_reset", "recipients": ["user"]},
    {"key": "promotion_or_class_change", "label": "Promotion or class change",
     "template": "notice_broadcast", "recipients": ["student", "parent"]},
    {"key": "document_issued", "label": "Document or certificate issued",
     "template": "notice_broadcast", "recipients": ["student", "parent"]},
]

BY_KEY = {a["key"]: a for a in ACTIONS}


def action(key: str) -> Optional[dict]:
    return BY_KEY.get(key)


def is_enabled(toggles: Optional[Dict[str, bool]], key: str) -> bool:
    """On unless the institution has explicitly turned it off."""
    if not toggles:
        return True
    return toggles.get(key, True) is not False


def matrix(toggles: Optional[Dict[str, bool]], configured_templates) -> list:
    """Every action with its switch state and whether its template exists."""
    configured = set(configured_templates or ())
    out = []
    for entry in ACTIONS:
        out.append({
            **entry,
            "enabled": is_enabled(toggles, entry["key"]),
            "template_configured": entry["template"] in configured,
        })
    return out


async def enabled_for_org(db, org_id, key: str) -> bool:
    """Read this institution's switch for one action. On when unset."""
    if db is None or not org_id:
        return True
    from sqlalchemy import select

    from app.models import InstitutionSettings

    res = await db.execute(
        select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
    )
    row = res.scalar_one_or_none()
    return is_enabled(row.notification_toggles if row else None, key)
