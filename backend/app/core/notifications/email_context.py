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
    # Notice and task mail: the live notice template shows a title and a body.
    "notice_title": ("task_title", "notice_title", "title", "heading", "notice_heading",
                     "subject_title", "notice_subject", "subject"),
    "notice_body": ("notice_body", "body", "message", "content", "notice_message"),
    # Product or workspace name in subjects such as "Welcome to <product>".
    "product_name": ("platform_name", "product_name", "app_name", "workspace_name", "product"),
    "email": ("email", "user_email", "email_address"),
    "first_name": ("first_name", "given_name"),
    "payment_method": ("payment_method", "method", "payment_mode", "paid_via"),
    "paid_on": ("paid_on", "payment_date", "paid_date", "date"),
    "currency": ("currency", "currency_code", "currency_symbol", "amount_currency"),
    "pay_url": ("pay_url", "payment_url", "pay_link", "payment_link", "receipt_url"),
    "event_name": ("sport_name", "event_name", "event", "event_title", "name", "title"),
    "event_details": ("event_details", "details", "description"),
    "assigned_by": ("assigned_by", "assigned_by_name", "teacher_name", "created_by"),
    "venue": ("venue", "location", "place"),
    "class_name": ("class_name", "class", "grade"),
    "instructions": ("instructions", "exam_instructions", "notes"),
    "student_name": ("student_name", "student", "child_name"),
    "recipient_name": ("name", "recipient_name", "parent_name", "guardian_name", "full_name",
                       "first_name", "greeting_name", "user_name"),
    "fee_amount": ("fee_amount", "amount", "amount_due", "balance", "total_amount"),
    "invoice_number": ("invoice_number", "invoice_id", "invoice_no", "invoice"),
    "fee_head": ("fee_type", "fee_head", "fee_category", "head"),
    "due_date": ("due_date", "due_on", "payment_due_date"),
    "school_name": ("school_name", "institution_name", "organisation_name", "organization_name"),
    "exam_name": ("exam_title", "exam_name", "exam", "examination_name", "title"),
    "start_date": ("start_date", "starts_on", "exam_start_date", "event_date"),
    "username": ("username", "login_username", "user_name"),
    "login_url": ("login_url", "login_link", "portal_url", "payment_portal_url"),
    "reset_link": ("reset_link", "reset_url", "password_reset_link"),
}


# The link variable each live Mailflow template actually uses, read from the template
# source on 22 December 2026. A template with no link variable has no entry.
LINK_VARIABLES: Dict[str, str] = {
    "fee_reminder": "payment_portal_url",
    "exam_notification": "portal_url",
    "sport_notification": "rsvp_url",
    "welcome_email": "login_url",
    "password_reset": "reset_link",
    "task_assignment": "portal_url",
    "task_update": "portal_url",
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
    notice_title: Optional[str] = None,
    notice_body: Optional[str] = None,
    product_name: Optional[str] = None,
    email: Optional[str] = None,
    first_name: Optional[str] = None,
    payment_method: Optional[str] = None,
    paid_on: Optional[Any] = None,
    currency: Optional[str] = None,
    pay_url: Optional[str] = None,
    event_name: Optional[str] = None,
    event_details: Optional[str] = None,
    venue: Optional[str] = None,
    class_name: Optional[str] = None,
    instructions: Optional[str] = None,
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
        "notice_title": notice_title,
        "notice_body": notice_body,
        "product_name": product_name,
        "email": email,
        "first_name": first_name,
        "payment_method": payment_method,
        "paid_on": paid_on,
        "currency": currency,
        "pay_url": pay_url,
        "event_name": event_name,
        "event_details": event_details,
        "venue": venue,
        "class_name": class_name,
        "instructions": instructions,
    }
    context: Dict[str, Any] = {}
    for value_key, names in ALIASES.items():
        value = values.get(value_key)
        if value is None or value == "":
            continue
        for name in names:
            context[name] = value
    # A currency is shown as a code or a symbol depending on the template; fill both.
    if context.get("currency"):
        code = str(context["currency"]).upper()
        symbol = {"INR": "\u20b9", "USD": "$", "EUR": "\u20ac", "GBP": "\u00a3"}.get(code, code)
        context["currency_code"] = code
        context["currency_symbol"] = symbol
        context["amount_currency"] = code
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
            "login_url", "reset_link", "notice_title", "notice_body", "product_name",
            "email", "first_name", "payment_method", "paid_on", "currency", "pay_url",
            "event_name", "event_details", "venue", "class_name", "instructions",
        )
    })
    merged.update({k: v for k, v in given.items() if v not in (None, "")})
    # Put the link under the exact name this template reads, not a lookalike.
    link_name = LINK_VARIABLES.get(template_key or "")
    if link_name and not merged.get(link_name):
        for candidate in ("pay_url", "login_url", "reset_link", "payment_url",
                          "receipt_url", "rsvp_url"):
            if merged.get(candidate):
                merged[link_name] = merged[candidate]
                break
    return merged
