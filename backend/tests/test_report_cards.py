"""Report cards: one PDF per student per term, from the marks the school holds."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "cardsch"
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
        "school_name": "Report Card School", "admin_name": "Card Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


async def _with_marks(ac, h):
    """A class, a student, a published exam with two subjects and marks."""
    made = await ac.post("/api/classes", json={"name": "Class 8", "section": "B", "capacity": 40}, headers=h)
    assert made.status_code in (200, 201), made.text
    class_id = made.json()["id"]
    student = await ac.post("/api/students", json={
        "full_name": "Asha Raman", "email": f"asha@{SLUG}.example.com",
        "password": PASSWORD, "class_id": class_id, "gender": "female",
        "roll_number": "7"}, headers=h)
    assert student.status_code in (200, 201), student.text
    student_id = student.json()["id"]

    exam = await ac.post("/api/exams", json={
        "name": "Term 1 Examination", "exam_type": "term", "start_date": "2030-09-01",
        "end_date": "2030-09-10", "class_id": class_id}, headers=h)
    assert exam.status_code in (200, 201), exam.text
    exam_id = exam.json()["id"]

    for subject, code, max_marks, passing, marks in (
        ("Mathematics", "MTH", 100, 33, 88),
        ("Science", "SCI", 50, 16, 41),
    ):
        made_subject = await ac.post("/api/subjects", json={
            "name": subject, "code": code, "class_id": class_id}, headers=h)
        assert made_subject.status_code in (200, 201), made_subject.text
        schedule = await ac.post("/api/exams/schedules", json={
            "exam_id": exam_id, "class_id": class_id,
            "subject_id": made_subject.json()["id"],
            "exam_date": "2030-09-02", "start_time": "09:00", "end_time": "11:00",
            "max_marks": max_marks, "passing_marks": passing}, headers=h)
        assert schedule.status_code in (200, 201), schedule.text
        batch = await ac.post("/api/exams/grades/batch", json={
            "exam_schedule_id": schedule.json()["id"],
            "grades": [{"student_id": student_id, "marks_obtained": marks}]}, headers=h)
        assert batch.status_code in (200, 201), batch.text

    published = await ac.post(f"/api/exams/{exam_id}/publish", headers=h)
    assert published.status_code in (200, 201), published.text
    return student_id, exam_id


@pytest.mark.asyncio
async def test_a_report_card_is_generated_as_a_real_pdf():
    async with _client() as ac:
        h = await _school(ac)
        student_id, exam_id = await _with_marks(ac, h)

        terms = (await ac.get(f"/api/report-cards/students/{student_id}", headers=h)).json()
        assert [t["exam_id"] for t in terms["terms"]] == [exam_id]

        card = await ac.get(
            f"/api/report-cards/students/{student_id}/data?exam_id={exam_id}", headers=h)
        assert card.status_code == 200, card.text
        body = card.json()
        assert body["student"]["name"] == "Asha Raman"
        assert body["student"]["class_name"] == "Class 8 - B"
        assert body["result"] == "pass"
        assert body["total_obtained"] == 129.0 and body["total_max"] == 150.0
        assert round(body["percentage"], 2) == 86.0
        assert len(body["subjects"]) == 2
        assert body["school"]["name"] == "Report Card School"

        pdf = await ac.get(
            f"/api/report-cards/students/{student_id}/pdf?exam_id={exam_id}", headers=h)
        assert pdf.status_code == 200
        assert pdf.headers["content-type"] == "application/pdf"
        assert pdf.content.startswith(b"%PDF")
        assert len(pdf.content) > 2000
        assert "report-card" in pdf.headers["content-disposition"]


@pytest.mark.asyncio
async def test_another_school_cannot_read_a_report_card():
    async with _client() as ac:
        h = await _school(ac)
        student_id, exam_id = await _with_marks(ac, h)

        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Card School", "admin_name": "Other Admin",
            "admin_email": "admin@cards2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "cards2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@cards2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "cards2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "cards2"}
        assert (await ac.get(
            f"/api/report-cards/students/{student_id}/pdf?exam_id={exam_id}",
            headers=h2)).status_code == 404
        assert (await ac.get(f"/api/report-cards/students/{student_id}",
                             headers=h2)).status_code == 404
