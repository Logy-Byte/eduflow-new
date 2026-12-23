"""Fee defaulters: the overdue list, reminders that cannot double up, and escalation."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "defsch"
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


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Defaulter School", "admin_name": "Def Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 9", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Late Child", "email": f"late@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    overdue = (await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 1", "total_amount": 5000,
        "due_date": "2020-01-31"}, headers=h)).json()
    ahead = (await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 2", "total_amount": 5000,
        "due_date": "2035-01-31"}, headers=h)).json()
    return h, cid, sid, overdue, ahead


@pytest.mark.asyncio
async def test_overdue_list_reminders_and_escalation():
    async with _client() as ac:
        h, cid, sid, overdue, ahead = await _setup(ac)

        listed = await ac.get("/api/fees/defaulters", headers=h)
        assert listed.status_code == 200, listed.text
        body = listed.json()
        numbers = [r["invoice_number"] for r in body["rows"]]
        # The invoice not yet due is not a defaulter.
        assert overdue["invoice_number"] in numbers
        assert ahead["invoice_number"] not in numbers
        row = body["rows"][0]
        assert row["balance"] == 5000 and row["days_overdue"] > 30
        assert row["reminders_sent"] == 0 and row["reminder_due"] is True

        dry = await ac.post("/api/fees/defaulters/remind", json={"dry_run": True}, headers=h)
        assert dry.json()["would_remind"] == 1

        sent = await ac.post("/api/fees/defaulters/remind", json={"note": "First reminder"}, headers=h)
        assert sent.status_code == 200, sent.text
        assert sent.json()["reminded"] == 1

        after = (await ac.get("/api/fees/defaulters", headers=h)).json()["rows"][0]
        assert after["reminders_sent"] == 1 and after["reminder_due"] is False

        # A second run the same day reminds nobody.
        again = await ac.post("/api/fees/defaulters/remind", json={}, headers=h)
        assert again.json()["reminded"] == 0

        esc = (await ac.get("/api/fees/defaulters/escalation", headers=h)).json()
        assert esc["count"] == 1
        assert "over 30 days overdue" in esc["rows"][0]["reason"]

        audit = (await ac.get("/api/reports/audit-trail?action=reminders_sent", headers=h)).json()
        # Newest first: an earlier run in this test sent nothing, so look for the run that did.
        assert audit and any(row["details"]["count"] == 1 for row in audit)

        # Paying it off takes it off both lists.
        assert (await ac.post("/api/fees/payments", json={
            "invoice_id": overdue["id"], "amount": 5000, "payment_method": "cash"},
            headers=h)).status_code == 200
        assert (await ac.get("/api/fees/defaulters", headers=h)).json()["count"] == 0
        assert (await ac.get("/api/fees/defaulters/escalation", headers=h)).json()["count"] == 0


@pytest.mark.asyncio
async def test_another_school_sees_no_defaulters():
    async with _client() as ac:
        h, cid, sid, overdue, ahead = await _setup(ac)
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Defaulter School", "admin_name": "Other Admin",
            "admin_email": "admin@defsch2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "defsch2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@defsch2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "defsch2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "defsch2"}
        assert (await ac.get("/api/fees/defaulters", headers=h2)).json()["count"] == 0
        assert (await ac.post("/api/fees/defaulters/remind", json={}, headers=h2)).json()["reminded"] == 0
