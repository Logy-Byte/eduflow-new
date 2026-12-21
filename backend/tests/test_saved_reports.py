"""Saved report views and the filters behind them."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "savedrep"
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
        "school_name": "Saved Report School", "admin_name": "Saved Admin",
        "admin_email": f"admin@{SLUG}.example.com", "admin_password": PASSWORD,
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": f"admin@{SLUG}.example.com", "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 4", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Saved Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    inv = (await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 1", "total_amount": 900,
        "due_date": "2030-04-30"}, headers=h)).json()
    await ac.post("/api/fees/payments", json={
        "invoice_id": inv["id"], "amount": 400, "payment_method": "cash"}, headers=h)
    await ac.post("/api/fees/payments", json={
        "invoice_id": inv["id"], "amount": 100, "payment_method": "upi"}, headers=h)
    return h, cid, sid, inv


@pytest.mark.asyncio
async def test_export_honours_the_filters():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h, cid, sid, inv = await _setup(ac)
        cash = await ac.get("/api/reports/export?report=payments&method=cash", headers=h)
        assert cash.status_code == 200
        lines = cash.text.strip().splitlines()
        assert len(lines) == 2  # header + the one cash payment
        assert "cash" in lines[1]

        upi = await ac.get("/api/reports/export?report=payments&method=upi", headers=h)
        assert len(upi.text.strip().splitlines()) == 2

        none = await ac.get("/api/reports/export?report=payments&method=cheque", headers=h)
        assert len(none.text.strip().splitlines()) == 1

        students = await ac.get(f"/api/reports/export?report=students&class_id={cid}", headers=h)
        assert len(students.text.strip().splitlines()) == 2
        empty_class = await ac.get("/api/reports/export?report=students&class_id=99999", headers=h)
        assert len(empty_class.text.strip().splitlines()) == 1

        bad = await ac.get("/api/reports/export?report=payments&voided=sometimes", headers=h)
        assert bad.status_code == 422


@pytest.mark.asyncio
async def test_saved_report_round_trip_and_run():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h, cid, sid, inv = await _setup(ac)

        made = await ac.post("/api/saved-reports", json={
            "name": "Cash collections",
            "report_type": "payments",
            "filters": {"method": "cash", "voided": "live"},
        }, headers=h)
        assert made.status_code == 200, made.text
        report_id = made.json()["id"]
        assert made.json()["filters"] == {"method": "cash", "voided": "live"}

        listed = (await ac.get("/api/saved-reports", headers=h)).json()
        assert [r["name"] for r in listed] == ["Cash collections"]

        run = await ac.get(f"/api/saved-reports/{report_id}/run", headers=h)
        assert run.status_code == 200, run.text
        assert run.headers["content-type"].startswith("text/csv")
        rows = run.text.strip().splitlines()
        assert len(rows) == 2 and "cash" in rows[1]

        # A filter the export does not know is refused instead of silently widening it.
        bad = await ac.post("/api/saved-reports", json={
            "name": "Odd", "report_type": "payments", "filters": {"section": "A"}}, headers=h)
        assert bad.status_code == 422
        assert (await ac.post("/api/saved-reports", json={
            "name": "Odd type", "report_type": "payroll", "filters": {}}, headers=h)).status_code == 422
        assert (await ac.post("/api/saved-reports", json={
            "name": "Bad date", "report_type": "payments", "filters": {"start": "April"}},
            headers=h)).status_code == 422

        # Editing keeps the filters and re-runs with them.
        upd = await ac.put(f"/api/saved-reports/{report_id}", json={
            "name": "UPI collections", "report_type": "payments",
            "filters": {"method": "upi"}, "is_shared": True}, headers=h)
        assert upd.status_code == 200, upd.text
        run2 = await ac.get(f"/api/saved-reports/{report_id}/run", headers=h)
        assert "upi" in run2.text.splitlines()[1]

        assert (await ac.delete(f"/api/saved-reports/{report_id}", headers=h)).status_code == 200
        assert (await ac.get(f"/api/saved-reports/{report_id}", headers=h)).status_code == 404

        audit = (await ac.get("/api/reports/audit-trail?action=saved_delete", headers=h)).json()
        assert any(row["entity_id"] == report_id for row in audit)


@pytest.mark.asyncio
async def test_a_saved_report_stays_inside_its_school():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h, cid, sid, inv = await _setup(ac)
        report_id = (await ac.post("/api/saved-reports", json={
            "name": "Mine", "report_type": "students", "filters": {}}, headers=h)).json()["id"]

        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Saved School", "admin_name": "Other Admin",
            "admin_email": "admin@savedrep2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "savedrep2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@savedrep2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "savedrep2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "savedrep2"}

        assert (await ac.get("/api/saved-reports", headers=h2)).json() == []
        assert (await ac.get(f"/api/saved-reports/{report_id}", headers=h2)).status_code == 404
        assert (await ac.get(f"/api/saved-reports/{report_id}/run", headers=h2)).status_code == 404
