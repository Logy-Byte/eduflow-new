"""Positive controls: records from the SAME school (and optional ids left out) still work.

These sit next to the cross-school tests so the new checks are shown to refuse only other schools' ids.
Everything exists only inside this test run.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans
from tests.test_tenant_isolation import _school, PASSWORD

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


@pytest.mark.asyncio
async def test_same_school_references_and_optional_ids_work():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _school(ac, "ctla")
        campus = (await ac.get("/api/campuses", headers=h)).json()[0]["id"]
        cid = (await ac.post("/api/classes", json={"name": "Ctl-Class", "section": "A"}, headers=h)).json()["id"]
        subj = (await ac.post("/api/subjects", json={"name": "Ctl-Maths", "class_id": cid}, headers=h)).json()["id"]

        # Shifts: with the school's own campus, and with no campus at all.
        s1 = await ac.post("/api/shifts", json={"name": "Ctl-S1", "start_time": "08:00", "end_time": "13:00", "campus_id": campus}, headers=h)
        assert s1.status_code == 201, s1.text
        s2 = await ac.post("/api/shifts", json={"name": "Ctl-S2", "start_time": "14:00", "end_time": "18:00"}, headers=h)
        assert s2.status_code == 201, s2.text
        shift = s1.json()["id"]

        # Teachers: with and without the school's own shift.
        t1 = await ac.post("/api/teachers", json={"full_name": "Ctl T1", "email": "t1@ctla.example.com",
                                                   "password": "teacher-long-pass", "shift_id": shift}, headers=h)
        assert t1.status_code == 200, t1.text
        t2 = await ac.post("/api/teachers", json={"full_name": "Ctl T2", "email": "t2@ctla.example.com",
                                                   "password": "teacher-long-pass"}, headers=h)
        assert t2.status_code == 200, t2.text
        teacher_user = t1.json()["user_id"]

        # Students: own class + own shift, own class with no shift, and moving one between own classes.
        st1 = await ac.post("/api/students", json={"full_name": "Ctl S1", "email": "s1@ctla.example.com", "class_id": cid,
                                                    "shift_id": shift, "password": "another-long-pass"}, headers=h)
        assert st1.status_code == 200, st1.text
        st2 = await ac.post("/api/students", json={"full_name": "Ctl S2", "email": "s2@ctla.example.com", "class_id": cid,
                                                    "password": "another-long-pass"}, headers=h)
        assert st2.status_code == 200, st2.text
        cid2 = (await ac.post("/api/classes", json={"name": "Ctl-Class2", "section": "B"}, headers=h)).json()["id"]
        moved = await ac.put(f"/api/students/{st2.json()['id']}", json={"class_id": cid2, "shift_id": shift}, headers=h)
        assert moved.status_code == 200 and moved.json()["class_id"] == cid2, moved.text
        renamed = await ac.put(f"/api/students/{st2.json()['id']}", json={"full_name": "Ctl S2 renamed"}, headers=h)
        assert renamed.status_code == 200 and renamed.json()["class_id"] == cid2

        # Timetable: all-own references, then only the required ids.
        room = await ac.post("/api/classes/rooms", json={"room_number": "Ctl-R1"}, headers=h)
        assert room.status_code in (200, 201), room.text
        full = await ac.post("/api/timetable", json={"class_id": cid, "subject_id": subj, "shift_id": shift,
                                                      "teacher_id": teacher_user, "room_id": room.json()["id"],
                                                      "day_of_week": 0, "period_number": 1,
                                                      "start_time": "09:00", "end_time": "09:45"}, headers=h)
        assert full.status_code == 201, full.text
        assert full.json()["subject_name"] == "Ctl-Maths"
        minimal = await ac.post("/api/timetable", json={"class_id": cid2, "subject_id": subj, "day_of_week": 1,
                                                         "period_number": 1, "start_time": "09:00", "end_time": "09:45"}, headers=h)
        assert minimal.status_code == 201, minimal.text
        # Existing conflict rule still applies inside the school.
        clash = await ac.post("/api/timetable", json={"class_id": cid, "subject_id": subj, "day_of_week": 0,
                                                       "period_number": 2, "start_time": "09:15", "end_time": "10:00"}, headers=h)
        assert clash.status_code == 409, clash.text

        # Attendance: own students, several in one batch, plus an empty batch.
        batch = await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": [
            {"student_id": st1.json()["id"], "status": "present"}]}, headers=h)
        assert batch.status_code == 200, batch.text
        assert (await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": []}, headers=h)).status_code == 200


@pytest.mark.asyncio
async def test_student_login_cannot_mark_attendance_or_manage_records():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _school(ac, "ctlb")
        cid = (await ac.post("/api/classes", json={"name": "Ctl-Class", "section": "A"}, headers=h)).json()["id"]
        stu = await ac.post("/api/students", json={"full_name": "Ctl S", "email": "s@ctlb.example.com", "class_id": cid,
                                                    "password": "another-long-pass"}, headers=h)
        assert stu.status_code == 200, stu.text
        login = await ac.post("/api/auth/login", json={"email": "s@ctlb.example.com", "password": "another-long-pass"},
                              headers={"X-Tenant-Slug": "ctlb"})
        assert login.status_code == 200, login.text
        sh = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "ctlb"}
        r = await ac.post("/api/attendance/batch", json={"class_id": cid, "date": DAY, "attendances": [
            {"student_id": stu.json()["id"], "status": "present"}]}, headers=sh)
        assert r.status_code == 403, r.text
        r = await ac.post("/api/timetable", json={"class_id": cid, "subject_id": 1, "day_of_week": 0, "period_number": 1,
                                                   "start_time": "09:00", "end_time": "09:45"}, headers=sh)
        assert r.status_code == 403, r.text
        r = await ac.post("/api/students", json={"full_name": "x", "email": "x@ctlb.example.com", "class_id": cid,
                                                  "password": "another-long-pass"}, headers=sh)
        assert r.status_code == 403, r.text
        r = await ac.post("/api/shifts", json={"name": "x", "start_time": "08:00", "end_time": "13:00"}, headers=sh)
        assert r.status_code == 403, r.text
        # Reading is still allowed for the student's own school.
        assert (await ac.get("/api/attendance/summary", headers=sh)).status_code == 200
