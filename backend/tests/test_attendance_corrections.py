"""Attendance corrections: a wrong mark is fixed through a request that leaves a trail."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "attcorr"
EMAIL = f"admin@{SLUG}.example.com"
PASSWORD = "a-long-enough-pass"
DAY = "2030-08-12"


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
        "school_name": "Correction School", "admin_name": "Corr Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 7", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Corr Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    assert (await ac.post("/api/attendance/batch", json={
        "class_id": cid, "date": DAY,
        "attendances": [{"student_id": sid, "status": "absent"}]}, headers=h)).status_code == 200
    rows = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=h)).json()
    return h, cid, sid, rows[0]["id"]


@pytest.mark.asyncio
async def test_a_correction_changes_nothing_until_it_is_approved():
    async with _client() as ac:
        h, cid, sid, mark_id = await _setup(ac)

        asked = await ac.post("/api/attendance/corrections", json={
            "attendance_id": mark_id, "new_status": "present",
            "reason": "The child was in class; the bus register was wrong."}, headers=h)
        assert asked.status_code == 200, asked.text
        corr = asked.json()
        assert corr["status"] == "pending" and corr["old_status"] == "absent"

        # Still absent until someone approves it.
        still = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=h)).json()
        assert still[0]["status"] == "absent"

        # A second request for the same record is refused while one is pending.
        again = await ac.post("/api/attendance/corrections", json={
            "attendance_id": mark_id, "new_status": "late", "reason": "another try"}, headers=h)
        assert again.status_code == 409

        # Asking for the status it already has is refused.
        other = await ac.post("/api/attendance/corrections", json={
            "attendance_id": mark_id, "new_status": "absent", "reason": "same again"}, headers=h)
        assert other.status_code == 422

        pending = (await ac.get("/api/attendance/corrections?status=pending", headers=h)).json()
        assert [p["id"] for p in pending] == [corr["id"]]

        approved = await ac.post(f"/api/attendance/corrections/{corr['id']}/approve",
                                 json={"note": "Confirmed with the class teacher"}, headers=h)
        assert approved.status_code == 200, approved.text
        assert approved.json()["status"] == "approved"

        after = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=h)).json()
        assert after[0]["status"] == "present"

        # Approving twice is refused.
        assert (await ac.post(f"/api/attendance/corrections/{corr['id']}/approve",
                              json={}, headers=h)).status_code == 409

        audit = (await ac.get("/api/reports/audit-trail?action=attendance.corrected", headers=h)).json()
        assert audit and audit[0]["details"]["from"] == "absent"
        assert audit[0]["details"]["to"] == "present"


@pytest.mark.asyncio
async def test_a_rejected_request_leaves_the_mark_alone():
    async with _client() as ac:
        h, cid, sid, mark_id = await _setup(ac)
        corr = (await ac.post("/api/attendance/corrections", json={
            "attendance_id": mark_id, "new_status": "present", "reason": "asked nicely"},
            headers=h)).json()

        rejected = await ac.post(f"/api/attendance/corrections/{corr['id']}/reject",
                                 json={"note": "No evidence of attendance"}, headers=h)
        assert rejected.status_code == 200
        assert rejected.json()["status"] == "rejected"

        after = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=h)).json()
        assert after[0]["status"] == "absent"
        assert (await ac.post(f"/api/attendance/corrections/{corr['id']}/approve",
                              json={}, headers=h)).status_code == 409

        # Another school cannot see or touch it.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Corr School", "admin_name": "Other Admin",
            "admin_email": "admin@attcorr2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "attcorr2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@attcorr2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "attcorr2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "attcorr2"}
        assert (await ac.get("/api/attendance/corrections", headers=h2)).json() == []
        assert (await ac.post(f"/api/attendance/corrections/{corr['id']}/approve",
                              json={}, headers=h2)).status_code == 404
