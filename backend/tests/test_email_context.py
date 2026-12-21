"""Every template name gets filled: a value we have is written under every name the live
Mailflow template might use for it, because a missing name prints blank in a parent's inbox."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.core.notifications.email_context import build_context, fill
from app.models.models import CommunicationLog
from app.seed import ensure_default_plans

SLUG = "mailctx"
EMAIL = f"admin@{SLUG}.example.com"
PASSWORD = "a-long-enough-pass"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


def test_a_fee_amount_is_filled_under_every_name_a_template_might_use():
    ctx = build_context(
        "fee_reminder",
        student_name="Asha",
        recipient_name="Rey",
        fee_amount="4999.00",
        invoice_number="QA-1",
        fee_head="Tuition",
        due_date="2026-12-31",
        school_name="Instinct QA Academy",
    )
    for name in ("fee_amount", "amount", "amount_due", "balance", "total_amount"):
        assert ctx[name] == "4999.00"
    for name in ("name", "recipient_name", "parent_name", "guardian_name", "full_name"):
        assert ctx[name] == "Rey"
    for name in ("invoice_number", "invoice_id", "invoice_no", "invoice"):
        assert ctx[name] == "QA-1"
    for name in ("fee_type", "fee_head", "fee_category", "head"):
        assert ctx[name] == "Tuition"
    assert ctx["student_name"] == "Asha"
    assert ctx["school_name"] == "Instinct QA Academy"
    assert ctx["due_date"] == "2026-12-31"


def test_a_caller_that_uses_another_name_still_gets_the_documented_one():
    ctx = fill("fee_reminder", {
        "amount": "1200.50", "invoice_id": "INV-9", "parent_name": "Guardian",
        "fee_type": "Transport", "due_date": "2027-01-05",
    })
    assert ctx["fee_amount"] == "1200.50"
    assert ctx["invoice_number"] == "INV-9"
    assert ctx["name"] == "Guardian"
    assert ctx["fee_head"] == "Transport"
    assert ctx["due_date"] == "2027-01-05"


def test_nothing_is_invented_when_a_value_is_missing():
    ctx = build_context("fee_reminder", student_name="Asha", due_date="2026-12-31")
    assert "fee_amount" not in ctx and "invoice_number" not in ctx
    assert ctx["student_name"] == "Asha"


@pytest.mark.asyncio
async def test_the_send_route_stores_the_filled_context_in_the_delivery_log():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Mail School", "admin_name": "Mail Admin",
            "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                              headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}

        sent = await ac.post("/api/communications/email/send", json={
            "category": "fees", "template_key": "fee_reminder",
            "to_emails": ["guardian@example.com"],
            "context": {"amount": "4999.00", "invoice_id": "QA-2",
                        "parent_name": "Guardian", "fee_type": "Tuition",
                        "due_date": "2026-12-31", "school_name": "Mail School"},
        }, headers=h)
        assert sent.status_code == 200, sent.text

        async with AsyncSessionLocal() as db:
            row = (await db.execute(
                select(CommunicationLog).order_by(CommunicationLog.id.desc()).limit(1)
            )).scalar_one()
        preview = row.message_preview or ""
        for name in ("fee_amount", "invoice_number", "name", "fee_head"):
            assert name in preview, preview


def test_the_notice_payment_and_event_fields_are_filled():
    notice = build_context("notice_broadcast", notice_title="Absence today",
                           notice_body="Marked absent on 22 December", school_name="QA")
    assert notice["title"] == "Absence today"
    assert notice["body"] == "Marked absent on 22 December"

    paid = build_context("payment_recorded", payment_method="UPI", paid_on="2026-12-22",
                         currency="INR", fee_amount="4999.00", invoice_number="QA-1")
    assert paid["method"] == "UPI" and paid["payment_mode"] == "UPI"
    assert paid["date"] == "2026-12-22" and paid["payment_date"] == "2026-12-22"
    assert paid["currency"] == "INR"

    event = build_context("sport_notification", event_name="Sports Day",
                          event_details="Track and field", venue="Main Ground",
                          start_date="2027-01-10")
    assert event["event"] == "Sports Day" and event["details"] == "Track and field"
    assert event["location"] == "Main Ground" and event["start_date"] == "2027-01-10"

    exam = build_context("exam_notification", exam_name="Term 1 Final",
                         class_name="Grade 6 A", instructions="Bring your admit card")
    assert exam["class"] == "Grade 6 A" and exam["exam_instructions"] == "Bring your admit card"

    welcome = build_context("welcome_email", recipient_name="Rey", product_name="EduFlow",
                            email="rey@logybyte.in", username="rey", login_url="/login")
    assert welcome["platform_name"] == "EduFlow" and welcome["product_name"] == "EduFlow"
    assert welcome["user_email"] == "rey@logybyte.in"
