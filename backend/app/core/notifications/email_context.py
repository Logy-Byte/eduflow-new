"""One place that fills an email template's variables.

Mailflow renders each template on its own side, and the live templates use more names than
the sample doc lists: a fee reminder that arrived on 22 December showed the school, the
student and the due date but left the amount, the invoice number, the greeting and the fee
head blank, because the caller passed `amount` and the template asked for `fee_amount`.

So every context is filled through here, and each value is written under every name a
template might use for it. An extra name is ignored by a template; a missing one prints as
blank in a parent's inbox.
"""
from typing import Any, Dict, Optional

# The names each template is documented to need, from the Mailflow template doc.
TEMPLATE_VARIABLES: Dict[str, tuple] = {
    "password_reset": ("name", "reset_link"),
    "fee_reminder": ("student_name", "fee_amount", "due_date"),
    "exam_notification": ("student_name", "exam_name", "start_date"),
    "welcome_email": ("name", "username", "login_url"),
}

# Value -> every template name that means it. The first name is the documented one.
ALIASES: Dict[str, tuple] = {
    "student_name": ("student_name", "student", "child_name"),
    "recipient_name": ("name", "recipient_name", "parent_name", "guardian_name", "full_name"),
    "fee_amount": ("fee_amount", "amount", "amount_due", "balance", "total_amount"),
    "invoice_number": ("invoice_number", "invoice_id", "invoice_no", "invoice"),
    "fee_head": ("fee_type", "fee_head", "fee_category", "head"),
    "due_date": ("due_date", "due_on", "payment_due_date"),
    "school_name": ("school_name", "institution_name", "organisation_name", "organization_name"),
    "exam_name": ("exam_name", "exam", "examination_name"),
    "start_date": ("start_date", "starts_on", "exam_start_date"),
    "username": ("username", "login_username", "user_name"),
    "login_url": ("login_url", "login_link", "portal_url", "payment_portal_url"),
    "reset_link": ("reset_link", "reset_url", "password_reset_link"),
}


def build_context(
    template_key: Optional[str] = None,
    *,
    student_name: Optional[str] = None,
    recipient_name: Optional[str] = None,
    fee_amount: Optional[Any] = None,
    invoice_number: Optional[str] = None,
    fee_head: Optional[str] = None,
    due_date: Optional[Any] = None,
    school_name: Optional[str] = None,
    exam_name: Optional[str] = None,
    start_date: Optional[Any] = None,
    username: Optional[str] = None,
    login_url: Optional[str] = None,
    reset_link: Optional[str] = None,
    extra: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Every name a template might use, filled from the values we actually have."""
    values = {
        "student_name": student_name,
        "recipient_name": recipient_name,
        "fee_amount": fee_amount,
        "invoice_number": invoice_number,
        "fee_head": fee_head,
        "due_date": due_date,
        "school_name": school_name,
        "exam_name": exam_name,
        "start_date": start_date,
        "username": username,
        "login_url": login_url,
        "reset_link": reset_link,
    }
    context: Dict[str, Any] = {}
    for value_key, names in ALIASES.items():
        value = values.get(value_key)
        if value is None or value == "":
            continue
        for name in names:
            context[name] = value
    for key, value in (extra or {}).items():
        if value is not None and value != "":
            context[key] = value
    return context


def fill(template_key: Optional[str], context: Optional[Dict[str, Any]]) -> Dict[str, Any]:
    """Normalises a caller's context: keeps what it has, then adds every alias for it."""
    given = dict(context or {})
    canonical: Dict[str, Any] = {}
    for value_key, names in ALIASES.items():
        for name in names:
            if given.get(name) not in (None, ""):
                canonical[value_key] = given[name]
                break
    merged = build_context(template_key, extra=given, **{
        key: canonical.get(key) for key in (
            "student_name", "recipient_name", "fee_amount", "invoice_number", "fee_head",
            "due_date", "school_name", "exam_name", "start_date", "username",
            "login_url", "reset_link",
        )
    })
    merged.update({k: v for k, v in given.items() if v not in (None, "")})
    return merged
