"""The transcript: every published exam across years, with totals, percentage and grade."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "transcr"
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
        "school_name": "Transcript School", "admin_name": "Tr Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 10", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Transcript Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    return h, cid, sid


async def _exam_with_marks(ac, h, cid, sid, name, start, end, marks, publish=True):
    exam = (await ac.post("/api/exams", json={
        "name": name, "start_date": start, "end_date": end, "class_id": cid}, headers=h)).json()
    subject = (await ac.post("/api/subjects", json={
        "name": "Maths", "code": "MTH", "class_id": cid}, headers=h)).json()["id"]
    sched = await ac.post("/api/exams/schedules", json={
        "exam_id": exam["id"], "class_id": cid, "subject_id": subject,
        "exam_date": start, "start_time": "09:00", "end_time": "11:00",
        "max_marks": 100, "passing_marks": 35}, headers=h)
    assert sched.status_code == 200, sched.text
    batch = await ac.post("/api/exams/grades/batch", json={
        "exam_schedule_id": sched.json()["id"],
        "grades": [{"student_id": sid, "marks_obtained": marks}]}, headers=h)
    assert batch.status_code == 200, batch.text
    if publish:
        await ac.post(f"/api/exams/{exam['id']}/publish", headers=h)
    return exam


@pytest.mark.asyncio
async def test_the_transcript_covers_every_year_and_hides_unpublished_work():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        await _exam_with_marks(ac, h, cid, sid, "Midterm 2030", "2030-09-10", "2030-09-12", 82)
        await _exam_with_marks(ac, h, cid, sid, "Final 2031", "2031-03-10", "2031-03-12", 64)
        await _exam_with_marks(ac, h, cid, sid, "Draft 2032", "2032-01-05", "2032-01-06", 90, publish=False)

        tr = await ac.get(f"/api/exams/students/{sid}/transcript", headers=h)
        assert tr.status_code == 200, tr.text
        body = tr.json()
        names = [e["exam"] for e in body["exams"]]
        assert names == ["Midterm 2030", "Final 2031"]
        assert [y["year"] for y in body["years"]] == [2030, 2031]

        first = body["exams"][0]
        assert first["total_obtained"] == 82 and first["total_max"] == 100
        assert first["percentage"] == 82.0
        assert first["result"] == "pass"
        assert first["subjects"][0]["subject"] == "Maths"

        # A year filter narrows it.
        only_2031 = (await ac.get(f"/api/exams/students/{sid}/transcript?year=2031", headers=h)).json()
        assert [e["exam"] for e in only_2031["exams"]] == ["Final 2031"]

        # Staff can ask for the unpublished one; it is off by default.
        everything = (await ac.get(
            f"/api/exams/students/{sid}/transcript?include_unpublished=true", headers=h)).json()
        assert "Draft 2032" in [e["exam"] for e in everything["exams"]]

        assert (await ac.get("/api/exams/students/99999/transcript", headers=h)).status_code == 404

        # Another school cannot read it.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Transcript School", "admin_name": "Other Admin",
            "admin_email": "admin@transcr2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "transcr2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@transcr2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "transcr2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "transcr2"}
        assert (await ac.get(f"/api/exams/students/{sid}/transcript", headers=h2)).status_code == 404
