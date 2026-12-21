"""The receipt URL the payment email points at is served, and only to people allowed to see it."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "recflow"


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


@pytest.mark.asyncio
async def test_receipt_is_served_to_staff_and_kept_from_others():
    async with _client() as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Receipt Flow School", "admin_name": "Rec Admin",
            "admin_email": "admin@recflow.example.com", "admin_password": "a-long-enough-pass",
            "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@recflow.example.com", "password": "a-long-enough-pass"},
                              headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}

        cid = (await ac.post("/api/classes", json={"name": "Class", "section": "A"}, headers=h)).json()["id"]
        sid = (await ac.post("/api/students", json={
            "full_name": "Rec Student", "email": "stu@recflow.example.com", "class_id": cid,
            "password": "another-long-pass"}, headers=h)).json()["id"]
        inv = await ac.post("/api/fees/invoices", json={
            "student_id": sid, "title": "Term 1", "total_amount": 100, "due_date": "2030-01-31"}, headers=h)
        assert inv.status_code == 200, inv.text
        iid = inv.json()["id"]
        pay = await ac.post("/api/fees/payments", json={
            "invoice_id": iid, "amount": 40, "payment_method": "cash"}, headers=h)
        assert pay.status_code == 200, pay.text
        pid = pay.json()["id"]
        receipt_no = pay.json()["receipt_number"]

        got = await ac.get(f"/api/fees/receipt/{pid}", headers=h)
        assert got.status_code == 200, got.text
        assert "text/html" in got.headers["content-type"]
        assert receipt_no in got.text and "Receipt Flow School" in got.text
        assert "40.00" in got.text

        # A teacher has no fee permissions and is not linked to this student.
        t = await ac.post("/api/teachers", json={
            "full_name": "Rec Teacher", "email": "tea@recflow.example.com", "password": "teacher-long-pass",
        }, headers=h)
        assert t.status_code == 200, t.text
        tlogin = await ac.post("/api/auth/login",
                               json={"email": "tea@recflow.example.com", "password": "teacher-long-pass"},
                               headers={"X-Tenant-Slug": SLUG})
        th = {"Authorization": f"Bearer {tlogin.json()['access_token']}", "X-Tenant-Slug": SLUG}
        assert (await ac.get(f"/api/fees/receipt/{pid}", headers=th)).status_code == 404

        # An unknown receipt is a 404 for staff too, not an empty receipt.
        assert (await ac.get("/api/fees/receipt/999999", headers=h)).status_code == 404
