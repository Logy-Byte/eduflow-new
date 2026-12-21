"""Revaluation: a mark changes only through a request, even after results are published."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "reval"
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


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Revaluation School", "admin_name": "Rv Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 11", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Reval Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    exam = (await ac.post("/api/exams", json={
        "name": "Unit 1", "start_date": "2030-07-10", "end_date": "2030-07-11",
        "class_id": cid}, headers=h)).json()
    subject = (await ac.post("/api/subjects", json={
        "name": "Physics", "code": "PHY", "class_id": cid}, headers=h)).json()["id"]
    sched = (await ac.post("/api/exams/schedules", json={
        "exam_id": exam["id"], "class_id": cid, "subject_id": subject,
        "exam_date": "2030-07-10", "start_time": "09:00", "end_time": "11:00",
        "max_marks": 100, "passing_marks": 35}, headers=h)).json()
    assert (await ac.post("/api/exams/grades/batch", json={
        "exam_schedule_id": sched["id"],
        "grades": [{"student_id": sid, "marks_obtained": 40}]}, headers=h)).status_code == 200
    await ac.post(f"/api/exams/{exam['id']}/publish", headers=h)
    return h, cid, sid, exam, sched


@pytest.mark.asyncio
async def test_a_published_mark_is_corrected_through_a_request():
    async with _client() as ac:
        h, cid, sid, exam, sched = await _setup(ac)

        asked = await ac.post("/api/exams/revaluations", json={
            "exam_schedule_id": sched["id"], "student_id": sid,
            "reason": "Question 4 was marked against the wrong key."}, headers=h)
        assert asked.status_code == 200, asked.text
        req = asked.json()
        assert req["status"] == "pending" and req["old_marks"] == 40

        # The mark is unchanged while the request is open.
        sheet = (await ac.get(f"/api/exams/{exam['id']}/results", headers=h)).json()
        row = next(r for r in sheet["results"] if r["student_id"] == sid)
        assert row["total_obtained"] == 40

        # A second request for the same paper is refused while one is pending.
        assert (await ac.post("/api/exams/revaluations", json={
            "exam_schedule_id": sched["id"], "student_id": sid, "reason": "again"},
            headers=h)).status_code == 409

        # More than the paper's maximum is refused.
        assert (await ac.post(f"/api/exams/revaluations/{req['id']}/decide",
                              json={"new_marks": 120}, headers=h)).status_code == 422

        decided = await ac.post(f"/api/exams/revaluations/{req['id']}/decide",
                                json={"new_marks": 52, "note": "Key corrected"}, headers=h)
        assert decided.status_code == 200, decided.text
        assert decided.json()["status"] == "approved" and decided.json()["new_marks"] == 52

        sheet = (await ac.get(f"/api/exams/{exam['id']}/results", headers=h)).json()
        row = next(r for r in sheet["results"] if r["student_id"] == sid)
        assert row["total_obtained"] == 52

        # Deciding twice is refused.
        assert (await ac.post(f"/api/exams/revaluations/{req['id']}/decide",
                              json={"new_marks": 60}, headers=h)).status_code == 409

        audit = (await ac.get("/api/reports/audit-trail?action=revaluated", headers=h)).json()
        entry = audit[0]
        assert entry["details"]["from"] == 40 and entry["details"]["to"] == 52
        assert entry["details"]["after_publication"] is True


@pytest.mark.asyncio
async def test_a_rejected_request_leaves_the_mark_and_another_school_sees_nothing():
    async with _client() as ac:
        h, cid, sid, exam, sched = await _setup(ac)
        req = (await ac.post("/api/exams/revaluations", json={
            "exam_schedule_id": sched["id"], "student_id": sid, "reason": "please check"},
            headers=h)).json()
        rejected = await ac.post(f"/api/exams/revaluations/{req['id']}/reject",
                                 json={"note": "Checked, marks are right"}, headers=h)
        assert rejected.status_code == 200 and rejected.json()["status"] == "rejected"

        sheet = (await ac.get(f"/api/exams/{exam['id']}/results", headers=h)).json()
        row = next(r for r in sheet["results"] if r["student_id"] == sid)
        assert row["total_obtained"] == 40

        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Reval School", "admin_name": "Other Admin",
            "admin_email": "admin@reval2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "reval2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@reval2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "reval2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "reval2"}
        assert (await ac.get("/api/exams/revaluations", headers=h2)).json() == []
        assert (await ac.post(f"/api/exams/revaluations/{req['id']}/decide",
                              json={"new_marks": 90}, headers=h2)).status_code == 404
