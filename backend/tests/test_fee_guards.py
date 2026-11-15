"""Create an invoice and record payments, through the real routes on the throwaway test database.

Everything exists only inside this test run.
"""
import datetime

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "feeflow"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


@pytest.mark.asyncio
async def test_invoice_and_payment_guards():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Fee Flow School", "admin_name": "Fee Admin",
            "admin_email": "admin@feeflow.example.com", "admin_password": "a-long-enough-pass",
            "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@feeflow.example.com", "password": "a-long-enough-pass"},
                              headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        cid = (await ac.post("/api/classes", json={"name": "Class", "section": "A"}, headers=h)).json()["id"]
        stu = await ac.post("/api/students", json={
            "full_name": "Stu One", "email": "stu@feeflow.example.com", "class_id": cid,
            "password": "another-long-pass"}, headers=h)
        sid = stu.json()["id"]
        due = "2030-01-31"
        assert (await ac.post("/api/fees/invoices", json={"student_id": sid, "title": "T", "total_amount": 0, "due_date": due}, headers=h)).status_code == 422
        assert (await ac.post("/api/fees/invoices", json={"student_id": sid, "title": "T", "total_amount": -5, "due_date": due}, headers=h)).status_code == 422
        assert (await ac.post("/api/fees/invoices", json={"student_id": 99999, "title": "T", "total_amount": 100, "due_date": due}, headers=h)).status_code == 404
        inv = await ac.post("/api/fees/invoices", json={"student_id": sid, "title": "T", "total_amount": 100, "due_date": due}, headers=h)
        assert inv.status_code == 200, inv.text
        iid = inv.json()["id"]
        for bad in (0, -10, 150):
            r = await ac.post("/api/fees/payments", json={"invoice_id": iid, "amount": bad, "payment_method": "cash"}, headers=h)
            assert r.status_code == 422, (bad, r.text)
        assert (await ac.post("/api/fees/payments", json={"invoice_id": iid, "amount": 40, "payment_method": "cash"}, headers=h)).status_code == 200
        assert (await ac.post("/api/fees/payments", json={"invoice_id": iid, "amount": 61, "payment_method": "cash"}, headers=h)).status_code == 422
        assert (await ac.post("/api/fees/payments", json={"invoice_id": iid, "amount": 60, "payment_method": "cash"}, headers=h)).status_code == 200
        got = [i for i in (await ac.get("/api/fees/invoices", headers=h)).json() if i["id"] == iid][0]
        assert got["status"] == "paid" and got["paid_amount"] == 100


@pytest.mark.asyncio
async def test_fee_categories_and_structures():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Fee Struct School", "admin_name": "Fee Admin",
            "admin_email": "admin@feeflow.example.com", "admin_password": "a-long-enough-pass",
            "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@feeflow.example.com", "password": "a-long-enough-pass"},
                              headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        cid = (await ac.post("/api/classes", json={"name": "Class", "section": "A"}, headers=h)).json()["id"]
        assert (await ac.get("/api/fees/categories", headers=h)).json() == []
        assert (await ac.post("/api/fees/categories", json={"name": "  "}, headers=h)).status_code == 422
        c = await ac.post("/api/fees/categories", json={"name": "Tuition"}, headers=h)
        assert c.status_code == 200, c.text
        assert (await ac.post("/api/fees/categories", json={"name": "tuition"}, headers=h)).status_code == 409
        catid = c.json()["id"]
        body = {"class_id": cid, "fee_category_id": catid, "amount": 5000, "frequency": "term"}
        assert (await ac.post("/api/fees/structures", json={**body, "amount": 0}, headers=h)).status_code == 422
        assert (await ac.post("/api/fees/structures", json={**body, "frequency": "weekly"}, headers=h)).status_code == 422
        assert (await ac.post("/api/fees/structures", json={**body, "class_id": 9999}, headers=h)).status_code == 404
        assert (await ac.post("/api/fees/structures", json={**body, "fee_category_id": 9999}, headers=h)).status_code == 404
        assert (await ac.post("/api/fees/structures", json=body, headers=h)).status_code == 200
        assert (await ac.post("/api/fees/structures", json=body, headers=h)).status_code == 409
        got = (await ac.get("/api/fees/structures", headers=h)).json()
        assert len(got) == 1 and got[0]["category_name"] == "Tuition" and got[0]["class_name"] == "Class - A"
