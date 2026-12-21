"""CSV exports for the report areas, and the audit-trail read side."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "exportflow"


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
        "school_name": "Export Flow School", "admin_name": "Export Admin",
        "admin_email": "admin@exportflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@exportflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 6", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Export Student", "email": "stu@exportflow.example.com", "class_id": cid,
        "roll_number": "7", "password": "another-long-pass"}, headers=h)).json()["id"]
    inv = (await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 1", "total_amount": 900, "due_date": "2030-01-31"},
        headers=h)).json()
    pay = await ac.post("/api/fees/payments", json={
        "invoice_id": inv["id"], "amount": 300, "payment_method": "cash"}, headers=h)
    assert pay.status_code == 200
    return h, sid, inv["id"]


@pytest.mark.asyncio
async def test_students_and_invoices_export_as_csv():
    async with _client() as ac:
        h, sid, iid = await _setup(ac)
        students = await ac.get("/api/reports/export?report=students", headers=h)
        assert students.status_code == 200, students.text
        assert "text/csv" in students.headers["content-type"]
        assert "attachment" in students.headers["content-disposition"]
        body = students.text
        assert body.splitlines()[0].startswith("Admission no,Name,Email")
        assert "Export Student" in body

        invoices = await ac.get("/api/reports/export?report=invoices", headers=h)
        assert invoices.status_code == 200
        assert "Invoice,Student id,Title" in invoices.text.splitlines()[0]
        assert "900" in invoices.text

        payments = await ac.get("/api/reports/export?report=payments", headers=h)
        assert payments.status_code == 200 and "Receipt,Invoice id,Amount" in payments.text

        bad = await ac.get("/api/reports/export?report=nonsense", headers=h)
        assert bad.status_code == 422


@pytest.mark.asyncio
async def test_audit_trail_reads_the_activity_log():
    async with _client() as ac:
        h, sid, iid = await _setup(ac)
        # Recording a payment is one of the actions written to the activity log.
        r = await ac.get("/api/reports/audit-trail", headers=h)
        assert r.status_code == 200, r.text
        assert isinstance(r.json(), list)
        filtered = await ac.get("/api/reports/audit-trail?action=fees", headers=h)
        assert filtered.status_code == 200
        assert all("fees" in (row["action"] or "") for row in filtered.json())
        assert (await ac.get("/api/reports/audit-trail?limit=5", headers=h)).status_code == 200
