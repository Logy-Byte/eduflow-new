"""Instalments, concessions, refunds, GST fields and the late fee rule, through the real routes."""
import datetime

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "feedepth"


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
        "school_name": "Fee Depth School", "admin_name": "Depth Admin",
        "admin_email": "admin@feedepth.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@feedepth.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Class", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Depth Student", "email": "stu@feedepth.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    inv = await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 1", "total_amount": 1200, "due_date": "2030-01-31",
        "tax_rate": 18, "gstin": "29ABCDE1234F1Z5", "place_of_supply": "Karnataka"}, headers=h)
    assert inv.status_code == 200, inv.text
    return h, sid, inv.json()["id"]


@pytest.mark.asyncio
async def test_installment_plan_must_add_up_and_is_listed():
    async with _client() as ac:
        h, sid, iid = await _setup(ac)
        bad = await ac.post(f"/api/fees/invoices/{iid}/installments", json={
            "installments": [{"due_date": "2030-01-31", "amount": 500},
                             {"due_date": "2030-02-28", "amount": 500}]}, headers=h)
        assert bad.status_code == 422
        ok = await ac.post(f"/api/fees/invoices/{iid}/installments", json={
            "installments": [{"due_date": "2030-02-28", "amount": 400},
                             {"due_date": "2030-01-31", "amount": 800}]}, headers=h)
        assert ok.status_code == 200, ok.text
        rows = ok.json()["installments"]
        assert [r["amount"] for r in rows] == [800, 400]
        assert rows[0]["status"] == "pending"
        listed = await ac.get(f"/api/fees/invoices/{iid}/installments", headers=h)
        assert listed.status_code == 200 and len(listed.json()) == 2


@pytest.mark.asyncio
async def test_concession_reduces_the_invoice_and_stays_on_record():
    async with _client() as ac:
        h, sid, iid = await _setup(ac)
        r = await ac.post("/api/fees/concessions", json={
            "student_id": sid, "invoice_id": iid, "kind": "percent", "value": 25,
            "reason": "Merit scholarship"}, headers=h)
        assert r.status_code == 200, r.text
        assert r.json()["applied_amount"] == 300
        assert r.json()["invoice_total_after"] == 900
        got = [i for i in (await ac.get("/api/fees/invoices", headers=h)).json() if i["id"] == iid][0]
        assert got["total_amount"] == 900
        listed = (await ac.get(f"/api/fees/concessions?student_id={sid}", headers=h)).json()
        assert len(listed) == 1 and listed[0]["status"] == "approved"


@pytest.mark.asyncio
async def test_refund_cannot_exceed_the_payment_and_puts_the_balance_back():
    async with _client() as ac:
        h, sid, iid = await _setup(ac)
        pay = await ac.post("/api/fees/payments", json={
            "invoice_id": iid, "amount": 400, "payment_method": "cash"}, headers=h)
        pid = pay.json()["id"]
        too_much = await ac.post("/api/fees/refunds", json={
            "payment_id": pid, "amount": 500, "reason": "double"}, headers=h)
        assert too_much.status_code == 422
        ok = await ac.post("/api/fees/refunds", json={
            "payment_id": pid, "amount": 150, "reason": "transport cancelled"}, headers=h)
        assert ok.status_code == 200, ok.text
        assert ok.json()["invoice_paid_amount"] == 250
        assert ok.json()["invoice_status"] == "partial"
        again = await ac.post("/api/fees/refunds", json={
            "payment_id": pid, "amount": 300, "reason": "rest"}, headers=h)
        assert again.status_code == 422


@pytest.mark.asyncio
async def test_late_fee_rule_drives_the_overdue_amount():
    async with _client() as ac:
        h, sid, iid = await _setup(ac)
        overdue = await ac.post("/api/fees/invoices", json={
            "student_id": sid, "title": "Overdue", "total_amount": 1000, "due_date": "2020-01-01"}, headers=h)
        assert overdue.status_code == 200, overdue.text
        rule = await ac.put("/api/fees/late-fee-rule", json={
            "grace_days": 5, "kind": "percent", "value": 2, "max_amount": 100, "is_active": True}, headers=h)
        assert rule.status_code == 200, rule.text
        assert rule.json()["value"] == 2
        rows = (await ac.get("/api/fees/invoices", headers=h)).json()
        old = [r for r in rows if r["id"] == overdue.json()["id"]][0]
        assert old["late_fee"] == 20 and old["days_overdue"] > 5
        paid = [r for r in rows if r["id"] == iid][0]
        assert paid["late_fee"] == 0


@pytest.mark.asyncio
async def test_gst_fields_are_stored_on_the_invoice():
    async with _client() as ac:
        h, sid, iid = await _setup(ac)
        got = [i for i in (await ac.get("/api/fees/invoices", headers=h)).json() if i["id"] == iid][0]
        assert got["tax_rate"] == 18
        assert got["tax_amount"] == round(1200 * 18 / 118, 2)
