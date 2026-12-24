"""Period attendance comes from the timetable, not from a dropdown of 1 to 8."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "periodsch"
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
        "school_name": "Period School", "admin_name": "Period Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Class 3", "section": "A"}, headers=h)).json()["id"]
    subject = await ac.post("/api/subjects", json={
        "name": "Mathematics", "code": "MTH", "class_id": cid}, headers=h)
    me = (await ac.get("/api/auth/me", headers=h)).json()
    student = await ac.post("/api/students", json={
        "full_name": "Tara Menon", "email": f"tara@{SLUG}.example.com",
        "class_id": cid, "password": PASSWORD}, headers=h)
    assert student.status_code in (200, 201), student.text
    return h, cid, subject.json()["id"], me["id"], student.json()["id"]


@pytest.mark.asyncio
async def test_the_periods_come_from_the_timetable_and_show_what_is_marked():
    async with _client() as ac:
        h, cid, subject_id, teacher_id, student_id = await _school(ac)

        # 2030-05-01 is a Wednesday (day_of_week 2).
        slot = await ac.post("/api/timetable", json={
            "class_id": cid, "subject_id": subject_id, "teacher_id": teacher_id,
            "day_of_week": 2, "period_number": 3,
            "start_time": "10:30", "end_time": "11:15"}, headers=h)
        assert slot.status_code in (200, 201), slot.text

        periods = (await ac.get(
            f"/api/attendance/periods?class_id={cid}&date=2030-05-01", headers=h)).json()
        assert periods["timetable_exists"] is True
        assert periods["students"] == 1
        assert [p["period_number"] for p in periods["periods"]] == [3]
        entry = periods["periods"][0]
        assert entry["subject_name"] == "Mathematics"
        assert entry["start_time"] == "10:30" and entry["end_time"] == "11:15"
        assert entry["marked"] == 0 and entry["complete"] is False

        # A day with no timetable is an honest empty answer, not eight fake periods.
        empty = (await ac.get(
            f"/api/attendance/periods?class_id={cid}&date=2030-05-02", headers=h)).json()
        assert empty["timetable_exists"] is False and empty["periods"] == []

        # A class from another school is refused.
        assert (await ac.get(
            "/api/attendance/periods?class_id=999999&date=2030-05-01",
            headers=h)).status_code == 404
