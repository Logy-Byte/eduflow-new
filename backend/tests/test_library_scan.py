"""Library scan desk: one scanned code resolves to a book or a person."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "scansch"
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
        "school_name": "Scan School", "admin_name": "Scan Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Class 9", "section": "B"}, headers=h)).json()["id"]
    student = await ac.post("/api/students", json={
        "full_name": "Nila Kumar", "email": f"nila@{SLUG}.example.com", "class_id": cid,
        "password": PASSWORD, "admission_number": "ADM-9001"}, headers=h)
    assert student.status_code in (200, 201), student.text
    book = await ac.post("/api/library/books", json={
        "title": "A Brief History of Time", "author": "Stephen Hawking",
        "isbn": "9780553380163", "total_copies": 2, "available_copies": 2}, headers=h)
    assert book.status_code in (200, 201), book.text
    return h, student.json(), book.json()


@pytest.mark.asyncio
async def test_a_scan_resolves_the_book_the_student_and_the_loan():
    async with _client() as ac:
        h, student, book = await _school(ac)

        by_isbn = (await ac.get("/api/library/scan?code=9780553380163", headers=h)).json()
        assert by_isbn["book"]["id"] == book["id"]
        assert by_isbn["person"] is None

        by_label = (await ac.get(f"/api/library/scan?code=BK-{book['id']}", headers=h)).json()
        assert by_label["book"]["title"] == "A Brief History of Time"

        person = (await ac.get("/api/library/scan?code=ADM-9001", headers=h)).json()
        assert person["person"]["name"] == "Nila Kumar"
        assert person["person"]["kind"] == "student"
        assert person["person"]["class_name"] == "Class 9 - B"
        assert person["open_issues"] == []

        issued = await ac.post("/api/library/issue", json={
            "book_id": book["id"], "user_id": person["person"]["user_id"],
            "due_date": "2030-01-20"}, headers=h)
        assert issued.status_code == 200, issued.text

        after = (await ac.get("/api/library/scan?code=ADM-9001", headers=h)).json()
        assert len(after["open_issues"]) == 1
        assert after["open_issues"][0]["title"] == "A Brief History of Time"

        by_book = (await ac.get(f"/api/library/scan?code=BK-{book['id']}", headers=h)).json()
        assert by_book["book"]["available_copies"] == 1
        assert by_book["open_issues"][0]["issue_id"] == issued.json()["issue_id"]

        # A code that matches nothing says what a code looks like.
        missing = await ac.get("/api/library/scan?code=NOPE-1", headers=h)
        assert missing.status_code == 404
        assert "admission number" in missing.json()["detail"]
