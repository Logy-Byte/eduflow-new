"""Mark and read class attendance through the real routes on the throwaway test database.

Covers the read route (it used to fail with a server error) and keeps school B away from school A's
class and students. Everything exists only inside this test run.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

PASSWORD = "a-long-enough-pass"
DAY = "2030-01-07"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _school(ac, slug):
    r = await ac.post("/api/auth/register-school", json={
        "school_name": f"{slug} school", "admin_name": f"{slug} admin",
        "admin_email": f"admin@{slug}.example.com", "admin_password": PASSWORD,
        "desired_subdomain": slug,
    })
    assert r.status_code == 200, r.text
    login = await ac.post("/api/auth/login", json={"email": f"admin@{slug}.example.com", "password": PASSWORD},
                          headers={"X-Tenant-Slug": slug})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": slug}


async def _class_with_student(ac, h, slug):
    cid = (await ac.post("/api/classes", json={"name": f"{slug}-Class", "section": "A"}, headers=h)).json()["id"]
    stu = await ac.post("/api/students", json={"full_name": f"{slug} Student", "email": f"stu@{slug}.example.com",
                                                "class_id": cid, "password": "another-long-pass"}, headers=h)
    assert stu.status_code == 200, stu.text
    return cid, stu.json()["id"]


@pytest.mark.asyncio
async def test_attendance_mark_and_read():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _school(ac, "atta")
        cid, sid = await _class_with_student(ac, h, "atta")
        empty = await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=h)
        assert empty.status_code == 200 and empty.json() == []
        mark = await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": [
            {"student_id": sid, "status": "present"}]}, headers=h)
        assert mark.status_code == 200, mark.text
        rows = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=h)).json()
        assert len(rows) == 1 and rows[0]["student_id"] == sid and rows[0]["status"] == "present"
        assert rows[0]["student_name"] == "atta Student"
        # Marking again the same day updates the record instead of adding one.
        assert (await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": [
            {"student_id": sid, "status": "absent", "remarks": "sick"}]}, headers=h)).status_code == 200
        rows = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=h)).json()
        assert len(rows) == 1 and rows[0]["status"] == "absent" and rows[0]["remarks"] == "sick"
        assert (await ac.get("/api/attendance/summary", headers=h)).status_code == 200


@pytest.mark.asyncio
async def test_attendance_is_isolated_between_schools():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "attb")
        b = await _school(ac, "attc")
        cid, sid = await _class_with_student(ac, a, "attb")
        bcid, bsid = await _class_with_student(ac, b, "attc")
        assert (await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": [
            {"student_id": sid, "status": "present"}]}, headers=a)).status_code == 200

        # B cannot read A's class attendance, or mark A's students or class.
        r = await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=b)
        assert r.status_code in (403, 404), r.text
        r = await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": [
            {"student_id": sid, "status": "absent"}]}, headers=b)
        assert r.status_code in (403, 404), r.text
        r = await ac.post("/api/attendance/batch", json={"class_id": bcid, "date": DAY, "attendances": [
            {"student_id": sid, "status": "absent"}]}, headers=b)
        assert r.status_code in (403, 404), r.text

        # A's record is unchanged, and A can still mark the same day.
        rows = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date={DAY}", headers=a)).json()
        assert len(rows) == 1 and rows[0]["status"] == "present"
        assert (await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": [
            {"student_id": sid, "status": "late"}]}, headers=a)).status_code == 200

        # B's own class and student work normally.
        assert (await ac.post("/api/attendance/batch", json={"class_id": bcid, "date": DAY, "attendances": [
            {"student_id": bsid, "status": "present"}]}, headers=b)).status_code == 200
        assert len((await ac.get(f"/api/attendance/class?class_id={bcid}&att_date={DAY}", headers=b)).json()) == 1


@pytest.mark.asyncio
async def test_class_attendance_accepts_date_and_refuses_two_different_dates():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _school(ac, "attb")
        cid, sid = await _class_with_student(ac, h, "attb")
        marked = await ac.post("/api/attendance/batch", json={
            "class_id": cid, "date": DAY,
            "attendances": [{"student_id": sid, "status": "present"}]}, headers=h)
        assert marked.status_code == 200, marked.text

        # `date` is the name a caller reaches for; it must be honoured, not ignored.
        by_alias = await ac.get(f"/api/attendance/class?class_id={cid}&date={DAY}", headers=h)
        assert by_alias.status_code == 200, by_alias.text
        assert [r["student_id"] for r in by_alias.json()] == [sid]

        # A day with nothing marked stays empty rather than falling back to today.
        other = await ac.get(f"/api/attendance/class?class_id={cid}&date=2029-05-05", headers=h)
        assert other.status_code == 200
        assert other.json() == []

        # Two different dates in one request is refused instead of silently picking one.
        both = await ac.get(
            f"/api/attendance/class?class_id={cid}&att_date={DAY}&date=2029-05-05", headers=h)
        assert both.status_code == 422
