"""Accounting export: a day book an accountant can post from."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "acctsch"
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


async def _school(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Accounting School", "admin_name": "Acct Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


async def _student(ac, h):
    cid = (await ac.post("/api/classes", json={"name": "Class 5", "section": "A"}, headers=h)).json()["id"]
    made = await ac.post("/api/students", json={
        "full_name": "Ravi Kumar", "email": f"ravi@{SLUG}.example.com",
        "class_id": cid, "password": PASSWORD}, headers=h)
    assert made.status_code in (200, 201), made.text
    return made.json()["id"]


async def _receipt(ac, h, sid, amount, method="cash"):
    """A fee receipt through the real fees API, so the day book reads real rows."""
    invoice = await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 1 fees", "total_amount": 5000,
        "due_date": "2030-04-05"}, headers=h)
    assert invoice.status_code in (200, 201), invoice.text
    paid = await ac.post("/api/fees/payments", json={
        "invoice_id": invoice.json()["id"], "amount": amount,
        "payment_method": method}, headers=h)
    assert paid.status_code in (200, 201), paid.text
    return paid.json()


@pytest.mark.asyncio
async def test_the_day_book_lists_receipts_and_adds_up():
    async with _client() as ac:
        h = await _school(ac)
        sid = await _student(ac, h)
        await _receipt(ac, h, sid, 2000, method="cash")
        await _receipt(ac, h, sid, 1500, method="upi")

        today = __import__("datetime").date.today().isoformat()
        summary = (await ac.get(
            f"/api/accounting/day-book/summary?start={today}&end={today}", headers=h)).json()
        assert summary["receipts"] == 2
        assert summary["total"] == 3500.0
        assert summary["by_mode"]["cash"] == 2000.0
        assert summary["by_mode"]["upi"] == 1500.0

        export = await ac.get(
            f"/api/accounting/day-book?start={today}&end={today}", headers=h)
        assert export.status_code == 200
        assert export.headers["content-type"].startswith("text/csv")
        body = export.text
        assert body.splitlines()[0].startswith("Date,Voucher no,Voucher type")
        assert "RCT-" in body and "Ravi Kumar" in body
        assert "3500.00" in body

        # A window with nothing in it is an empty book, not an error.
        empty = await ac.get(
            "/api/accounting/day-book?start=2031-01-01&end=2031-01-31", headers=h)
        assert empty.status_code == 200
        assert "RCT-" not in empty.text
        assert "0.00" in empty.text

        # A backwards window is refused rather than silently corrected.
        assert (await ac.get(
            "/api/accounting/day-book?start=2031-02-01&end=2031-01-01",
            headers=h)).status_code == 422
