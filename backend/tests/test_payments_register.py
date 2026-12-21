"""The payments register: every collection in one list, with the voided ones asked for."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "payreg"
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


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Pay Register School", "admin_name": "Pay Admin",
        "admin_email": f"admin@{SLUG}.example.com", "admin_password": PASSWORD,
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": f"admin@{SLUG}.example.com", "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 6", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Pay Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    inv = (await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 1", "total_amount": 1000,
        "due_date": "2030-03-31"}, headers=h)).json()
    return h, cid, sid, inv


@pytest.mark.asyncio
async def test_register_lists_live_payments_and_keeps_voided_ones_apart():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h, cid, sid, inv = await _setup(ac)
        cash = (await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 300, "payment_method": "cash"}, headers=h)).json()
        upi = (await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 200, "payment_method": "upi"}, headers=h)).json()
        assert (await ac.post(f"/api/fees/payments/{upi['id']}/void", json={
            "reason": "Wrong student's UPI reference"}, headers=h)).status_code == 200

        live = await ac.get("/api/fees/payments", headers=h)
        assert live.status_code == 200, live.text
        assert [r["id"] for r in live.json()] == [cash["id"]]
        row = live.json()[0]
        assert row["invoice_number"] == inv["invoice_number"]
        assert row["student_id"] == sid
        assert row["student_name"] == "Pay Child"
        assert row["amount"] == 300 and row["payment_method"] == "cash"
        assert row["voided"] is False

        all_rows = (await ac.get("/api/fees/payments?voided=all", headers=h)).json()
        assert {r["id"] for r in all_rows} == {cash["id"], upi["id"]}
        voided_row = next(r for r in all_rows if r["id"] == upi["id"])
        assert voided_row["voided"] is True
        assert voided_row["void_reason"] == "Wrong student's UPI reference"

        only_voided = (await ac.get("/api/fees/payments?voided=voided", headers=h)).json()
        assert [r["id"] for r in only_voided] == [upi["id"]]

        assert (await ac.get("/api/fees/payments?voided=sometimes", headers=h)).status_code == 422


@pytest.mark.asyncio
async def test_register_filters_and_invoice_detail_payments():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h, cid, sid, inv = await _setup(ac)
        await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 300, "payment_method": "cash"}, headers=h)
        await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 200, "payment_method": "upi"}, headers=h)

        by_method = (await ac.get("/api/fees/payments?method=UPI", headers=h)).json()
        assert [r["payment_method"] for r in by_method] == ["upi"]

        by_student = (await ac.get(f"/api/fees/payments?student_id={sid}", headers=h)).json()
        assert len(by_student) == 2
        assert (await ac.get("/api/fees/payments?student_id=99999", headers=h)).json() == []

        by_invoice = (await ac.get(f"/api/fees/payments?invoice_id={inv['id']}", headers=h)).json()
        assert len(by_invoice) == 2

        # The date range covers the whole day the payment landed.
        today = by_invoice[0]["paid_at"][:10]
        inside = (await ac.get(f"/api/fees/payments?start={today}&end={today}", headers=h)).json()
        assert len(inside) == 2
        outside = (await ac.get("/api/fees/payments?end=2020-01-01", headers=h)).json()
        assert outside == []

        detail = await ac.get(f"/api/fees/invoices/{inv['id']}", headers=h)
        assert detail.status_code == 200, detail.text
        body = detail.json()
        assert body["invoice_number"] == inv["invoice_number"]
        assert body["paid_amount"] == 500
        assert len(body["payments"]) == 2
        assert body["balance"] == 500

        # Another school cannot read the invoice or the register.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other School", "admin_name": "Other Admin",
            "admin_email": "admin@payreg2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "payreg2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@payreg2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "payreg2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "payreg2"}
        assert (await ac.get(f"/api/fees/invoices/{inv['id']}", headers=h2)).status_code == 404
        assert (await ac.get("/api/fees/payments", headers=h2)).json() == []
