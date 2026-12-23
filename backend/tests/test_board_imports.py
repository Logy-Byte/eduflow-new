"""Board result imports: preview says what will happen, import writes a real exam."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "boardsch"
EMAIL = f"admin@{SLUG}.example.com"
PASSWORD = "a-long-enough-pass"

SHEET = """admission_number,student_name,class,subject,max_marks,marks_obtained,grade
ADM-1,Asha Raman,Class 10 - A,Mathematics,80,72,A
ADM-1,Asha Raman,Class 10 - A,Science,80,65,B
"""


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
        "school_name": "Board School", "admin_name": "Board Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Class 10", "section": "A"}, headers=h)).json()["id"]
    student = await ac.post("/api/students", json={
        "full_name": "Asha Raman", "email": f"asha@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass", "admission_number": "ADM-1"}, headers=h)
    assert student.status_code in (200, 201), student.text
    return h, cid, student.json()["id"]


@pytest.mark.asyncio
async def test_preview_writes_nothing_and_import_writes_a_published_exam():
    async with _client() as ac:
        h, _cid, sid = await _school(ac)

        template = await ac.get("/api/board-results/template", headers=h)
        assert template.status_code == 200
        header = template.text.splitlines()[0]
        assert header.startswith("admission_number") and "marks_obtained" in header

        preview = await ac.post("/api/board-results/preview", json={
            "csv": SHEET, "exam_name": "2026", "board": "CBSE"}, headers=h)
        assert preview.status_code == 200, preview.text
        body = preview.json()
        assert body["would_import"] == 2 and body["students"] == 1 and body["subjects"] == 2
        assert body["problems"] == []
        # Preview must not create anything.
        assert (await ac.get("/api/exams", headers=h)).json() == []

        imported = await ac.post("/api/board-results/import", json={
            "csv": SHEET, "exam_name": "2026", "board": "CBSE",
            "exam_date": "2026-05-20"}, headers=h)
        assert imported.status_code == 200, imported.text
        result = imported.json()
        assert result["rows_imported"] == 2 and result["students"] == 1
        assert result["published"] is True

        exams = (await ac.get("/api/exams", headers=h)).json()
        assert len(exams) == 1
        assert "CBSE" in exams[0]["name"] and exams[0]["exam_type"] == "board"

        # The marks are now the student's real transcript.
        transcript = (await ac.get(
            f"/api/exams/students/{sid}/transcript", headers=h)).json()
        assert transcript["counts"]["subjects"] == 2
        maths = [s for s in transcript["exams"][0]["subjects"] if s["subject"] == "Mathematics"][0]
        assert maths["marks_obtained"] == 72 and maths["max_marks"] == 80

        # A second import of the same sheet under the same name is refused.
        again = await ac.post("/api/board-results/import", json={
            "csv": SHEET, "exam_name": "2026", "board": "CBSE"}, headers=h)
        assert again.status_code == 409


@pytest.mark.asyncio
async def test_a_bad_sheet_is_refused_with_the_lines_that_are_wrong():
    async with _client() as ac:
        h, _cid, _sid = await _school(ac)

        bad = """admission_number,subject,max_marks,marks_obtained
ADM-1,Mathematics,80,120
ADM-999,Mathematics,80,60
"""
        preview = await ac.post("/api/board-results/preview", json={
            "csv": bad, "exam_name": "2026"}, headers=h)
        assert preview.status_code == 200, preview.text
        body = preview.json()
        assert body["would_import"] == 0
        problems = " ".join(p["problem"] for p in body["problems"])
        assert "do not fit" in problems and "admission number" in problems

        refused = await ac.post("/api/board-results/import", json={
            "csv": bad, "exam_name": "2026"}, headers=h)
        assert refused.status_code == 422
        assert (await ac.get("/api/exams", headers=h)).json() == []

        # A file without the required columns says which are missing.
        missing = await ac.post("/api/board-results/preview", json={
            "csv": "admission_number,subject\nADM-1,Mathematics\n", "exam_name": "2026"},
            headers=h)
        assert missing.status_code == 422
        assert "max_marks" in missing.json()["detail"]
