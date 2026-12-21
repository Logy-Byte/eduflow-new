"""Who hears about what, on which channel, at what severity.

One policy per event, per institution. Each policy names the roles that hear
about it, the channels to try in order, and how severe it is. A channel that is
unavailable or has no provider keys is skipped and the next one is tried, and
what actually happened is recorded - a call that could not be placed is reported
as not placed, never as a call.
"""
from typing import Dict, List, Optional

CHANNELS = ("in_app", "email", "sms", "whatsapp", "call")

DEFAULTS: Dict[str, dict] = {
    "attendance_absent": {
        "label": "Student absent",
        "roles": ["parent"],
        "channels": ["in_app", "call", "sms", "email"],
        "severity": "severe",
    },
    "attendance_late": {
        "label": "Student late",
        "roles": ["parent"],
        "channels": ["in_app", "sms", "email"],
        "severity": "warning",
    },
    "fee_due": {
        "label": "Fee due",
        "roles": ["parent"],
        "channels": ["in_app", "email"],
        "severity": "warning",
    },
    "fee_invoice_raised": {
        "label": "Fee invoice raised",
        "roles": ["parent"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "payment_recorded": {
        "label": "Payment recorded",
        "roles": ["parent"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "results_published": {
        "label": "Results published",
        "roles": ["parent", "teacher"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "exam_scheduled": {
        "label": "Exam scheduled",
        "roles": ["teacher", "parent"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "student_admitted": {
        "label": "Student admitted",
        "roles": ["parent", "admin"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "notice_or_circular": {
        "label": "Notice or circular",
        "roles": ["parent", "teacher"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "holiday_or_event_created": {
        "label": "Holiday or event created",
        "roles": ["parent", "teacher"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "inter_school_event_invite": {
        "label": "Inter-school event invite",
        "roles": ["admin"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "document_issued": {
        "label": "Document or certificate issued",
        "roles": ["parent"],
        "channels": ["in_app", "email"],
        "severity": "info",
    },
    "password_reset": {
        "label": "Password reset",
        "roles": ["parent", "teacher", "admin"],
        "channels": ["email"],
        "severity": "warning",
    },
    "system_alert": {
        "label": "System alert for admins",
        "roles": ["admin"],
        "channels": ["email", "call"],
        "severity": "severe",
    },
}

SEVERITIES = ("info", "warning", "severe")


def resolve(overrides):
    """Default policy with the institution's overrides applied on top."""
    out = {}
    overrides = overrides or {}
    for key, default in DEFAULTS.items():
        entry = {
            "label": default["label"],
            "roles": list(default["roles"]),
            "channels": list(default["channels"]),
            "severity": default["severity"],
            "enabled": True,
        }
        override = overrides.get(key) or {}
        for field in ("roles", "channels", "severity", "enabled"):
            if field in override and override[field] is not None:
                entry[field] = override[field]
        entry["channels"] = [c for c in entry["channels"] if c in CHANNELS]
        out[key] = entry
    return out


def channels_for(policy):
    """Channels to try, in policy order."""
    chosen = [c for c in (policy.get("channels") or []) if c in CHANNELS]
    return chosen or list(CHANNELS)
