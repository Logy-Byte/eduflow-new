"""Schedule a paper and enter marks through the real routes, on the throwaway test database.

Everything here exists only inside this test run.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "examflow"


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
async def test_schedule_and_enter_marks():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Exam Flow School", "admin_name": "Exam Admin",
            "admin_email": "admin@examflow.example.com", "admin_password": "a-long-enough-pass",
            "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@examflow.example.com", "password": "a-long-enough-pass"},
                              headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}

        cls = await ac.post("/api/classes", json={"name": "Class", "section": "A"}, headers=h)
        assert cls.status_code == 200, cls.text
        cid = cls.json()["id"]
        sub = await ac.post("/api/subjects", json={"name": "Maths", "class_id": cid}, headers=h)
        assert sub.status_code == 200, sub.text
        stu = await ac.post("/api/students", json={
            "full_name": "Stu One", "email": "stu@examflow.example.com", "class_id": cid,
            "password": "another-long-pass",
        }, headers=h)
        assert stu.status_code == 200, stu.text
        sid = stu.json()["id"]

        exam = await ac.post("/api/exams", json={"name": "Term", "start_date": "2030-03-01", "end_date": "2030-03-10"}, headers=h)
        assert exam.status_code == 200, exam.text
        eid = exam.json()["id"]

        assert (await ac.get(f"/api/exams/{eid}/schedules", headers=h)).json() == []
        sch = await ac.post("/api/exams/schedules", json={
            "exam_id": eid, "class_id": cid, "subject_id": sub.json()["id"], "exam_date": "2030-03-02",
            "start_time": "09:00", "end_time": "12:00", "max_marks": 50, "passing_marks": 20,
        }, headers=h)
        assert sch.status_code == 200, sch.text
        schedules = (await ac.get(f"/api/exams/{eid}/schedules", headers=h)).json()
        assert len(schedules) == 1 and schedules[0]["max_marks"] == 50

        batch = await ac.post("/api/exams/grades/batch", json={
            "exam_schedule_id": schedules[0]["id"],
            "grades": [{"student_id": sid, "marks_obtained": 41.5, "grade_letter": "B"}],
        }, headers=h)
        assert batch.status_code == 200, batch.text
        grades = (await ac.get(f"/api/exams/{eid}/grades?class_id={cid}", headers=h)).json()
        assert len(grades) == 1
        assert grades[0]["marks_obtained"] == 41.5 and grades[0]["grade_letter"] == "B"
        assert grades[0]["student_id"] == sid

        # entering again updates the same row, it does not add one
        await ac.post("/api/exams/grades/batch", json={
            "exam_schedule_id": schedules[0]["id"],
            "grades": [{"student_id": sid, "marks_obtained": 45, "grade_letter": "A"}],
        }, headers=h)
        grades = (await ac.get(f"/api/exams/{eid}/grades", headers=h)).json()
        assert len(grades) == 1 and grades[0]["marks_obtained"] == 45
