"""Seat confirmation: the seat, the student and the admission fee in one action."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "seatconfirm"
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
        "school_name": "Seat School", "admin_name": "Seat Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Class 1", "section": "A"}, headers=h)).json()["id"]
    application = await ac.post("/api/admissions/applications", json={
        "student_name": "Kiran Rao", "date_of_birth": "2019-04-11",
        "guardian_name": "Sita Rao", "phone": "9876512345",
        "email": f"kiran@{SLUG}.example.com", "class_applied_id": cid,
        "quota": "general"}, headers=h)
    assert application.status_code == 200, application.text
    return h, cid, application.json()


@pytest.mark.asyncio
async def test_confirming_a_seat_creates_the_student_and_the_first_invoice():
    async with _client() as ac:
        h, cid, application = await _school(ac)
        app_id = application["id"]

        admitted = await ac.post(f"/api/admissions/applications/{app_id}/admit", json={
            "fee_amount": 25000, "fee_title": "Admission fee",
            "admission_number": "ADM-2026-11"}, headers=h)
        assert admitted.status_code == 200, admitted.text
        body = admitted.json()
        assert body["seat_status"] == "allotted" and body["status"] == "admitted"
        assert body["account_active"] is False
        student_id = body["student_id"]

        # The student exists, in the class applied for, with the admission number.
        students = (await ac.get("/api/students", headers=h)).json()
        assert [s["id"] for s in students] == [student_id]
        assert students[0]["class_id"] == cid
        assert students[0]["admission_number"] == "ADM-2026-11"

        # The admission fee is raised against that student, unpaid, with a number.
        invoices = (await ac.get(f"/api/fees/invoices?student_id={student_id}", headers=h)).json()
        assert len(invoices) == 1
        assert invoices[0]["total_amount"] == 25000
        assert invoices[0]["status"] == "unpaid"
        assert invoices[0]["invoice_number"].startswith("INV-")

        # The application now carries the seat and the student.
        listed = (await ac.get("/api/admissions/applications", headers=h)).json()
        row = [a for a in listed if a["id"] == app_id][0]
        assert row["student_id"] == student_id and row["seat_status"] == "allotted"

        # Admitting the same application twice is refused rather than duplicating.
        again = await ac.post(f"/api/admissions/applications/{app_id}/admit",
                              json={"fee_amount": 25000}, headers=h)
        assert again.status_code == 409

        # The student cannot sign in until the office sets a password.
        assert (await ac.post("/api/auth/login", json={
            "email": f"kiran@{SLUG}.example.com", "password": "anything"},
            headers={"X-Tenant-Slug": SLUG})).status_code == 401
