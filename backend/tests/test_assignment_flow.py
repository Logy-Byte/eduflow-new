"""Create an assignment, list submissions and grade one, through the real routes on the throwaway test database.

A student submits through the real submit route. Everything exists only inside this test run.
"""
import datetime

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "asgflow"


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
async def test_grade_a_submission():
    due = (datetime.datetime.now() + datetime.timedelta(days=3)).isoformat()
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Asg Flow School", "admin_name": "Asg Admin",
            "admin_email": "admin@asgflow.example.com", "admin_password": "a-long-enough-pass",
            "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@asgflow.example.com", "password": "a-long-enough-pass"},
                              headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        cid = (await ac.post("/api/classes", json={"name": "Class", "section": "A"}, headers=h)).json()["id"]
        subj = (await ac.post("/api/subjects", json={"name": "Maths", "class_id": cid}, headers=h)).json()["id"]
        assert (await ac.post("/api/students", json={
            "full_name": "Stu Two", "email": "stu2@asgflow.example.com", "class_id": cid,
            "password": "third-long-pass",
        }, headers=h)).status_code == 200
        assert (await ac.post("/api/students", json={
            "full_name": "Stu One", "email": "stu@asgflow.example.com", "class_id": cid,
            "password": "another-long-pass",
        }, headers=h)).status_code == 200
        a = await ac.post("/api/assignments", json={
            "class_id": cid, "subject_id": subj, "title": "HW", "due_date": due, "max_marks": 20,
        }, headers=h)
        assert a.status_code == 200, a.text
        aid = a.json()["id"]

        assert (await ac.get(f"/api/assignments/{aid}/submissions", headers=h)).json() == []

        slogin = await ac.post("/api/auth/login",
                               json={"email": "stu@asgflow.example.com", "password": "another-long-pass"},
                               headers={"X-Tenant-Slug": SLUG})
        assert slogin.status_code == 200, slogin.text
        sh = {"Authorization": f"Bearer {slogin.json()['access_token']}", "X-Tenant-Slug": SLUG}
        sub = await ac.post(f"/api/assignments/{aid}/submit", json={"content": "my answer"}, headers=sh)
        assert sub.status_code == 200, sub.text

        # empty work is refused; resubmitting replaces instead of duplicating
        assert (await ac.post(f"/api/assignments/{aid}/submit", json={}, headers=sh)).status_code == 422
        again = await ac.post(f"/api/assignments/{aid}/submit", json={"content": "better answer"}, headers=sh)
        assert again.status_code == 200 and again.json()["id"] == sub.json()["id"]
        # a student sees only their own work; another student sees none of it
        assert len((await ac.get(f"/api/assignments/{aid}/submissions", headers=sh)).json()) == 1
        s2 = await ac.post("/api/auth/login",
                           json={"email": "stu2@asgflow.example.com", "password": "third-long-pass"},
                           headers={"X-Tenant-Slug": SLUG})
        sh2 = {"Authorization": f"Bearer {s2.json()['access_token']}", "X-Tenant-Slug": SLUG}
        assert (await ac.get(f"/api/assignments/{aid}/submissions", headers=sh2)).json() == []
        # a student cannot grade
        assert (await ac.put("/api/assignments/submissions/1/grade", json={"marks_awarded": 5}, headers=sh)).status_code == 403

        subs = (await ac.get(f"/api/assignments/{aid}/submissions", headers=h)).json()
        assert len(subs) == 1 and subs[0]["student_name"] == "Stu One"

        too_high = await ac.put(f"/api/assignments/submissions/{subs[0]['id']}/grade",
                                json={"marks_awarded": 21, "feedback": "x"}, headers=h)
        assert too_high.status_code == 422
        negative = await ac.put(f"/api/assignments/submissions/{subs[0]['id']}/grade",
                                json={"marks_awarded": -1}, headers=h)
        assert negative.status_code == 422

        ok = await ac.put(f"/api/assignments/submissions/{subs[0]['id']}/grade",
                          json={"marks_awarded": 18, "feedback": "good"}, headers=h)
        assert ok.status_code == 200, ok.text
        graded = (await ac.get(f"/api/assignments/{aid}/submissions", headers=h)).json()[0]
        assert graded["marks_awarded"] == 18 and graded["status"] == "graded" and graded["feedback"] == "good"

        # after grading, the student can no longer change it
        locked = await ac.post(f"/api/assignments/{aid}/submit", json={"content": "late edit"}, headers=sh)
        assert locked.status_code == 409
        mine = (await ac.get(f"/api/assignments/{aid}/submissions", headers=sh)).json()
        assert len(mine) == 1 and mine[0]["marks_awarded"] == 18 and mine[0]["content"] == "better answer"
