"""Recruitment: a vacancy, the people who apply, and a hire that cannot sign in yet."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "recruitsch"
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
        "school_name": "Recruit School", "admin_name": "Recruit Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_a_vacancy_runs_from_applicants_to_a_hire_that_cannot_sign_in():
    async with _client() as ac:
        h = await _school(ac)

        vacancy = await ac.post("/api/recruitment/vacancies", json={
            "title": "Mathematics Teacher", "subjects": "Mathematics",
            "qualification": "M.Sc, B.Ed", "positions": 2,
            "closes_on": "2030-06-30"}, headers=h)
        assert vacancy.status_code == 200, vacancy.text
        vacancy_id = vacancy.json()["id"]
        assert vacancy.json()["status"] == "open"

        applicant = await ac.post("/api/recruitment/applicants", json={
            "vacancy_id": vacancy_id, "full_name": "Meera Sundar",
            "phone": "9876543210", "email": f"meera@{SLUG}.example.com",
            "qualification": "M.Sc, B.Ed", "experience_years": 4}, headers=h)
        assert applicant.status_code == 200, applicant.text
        applicant_id = applicant.json()["id"]
        assert applicant.json()["status"] == "applied"

        # The pipeline moves, but only through the real actions.
        shortlisted = await ac.patch(f"/api/recruitment/applicants/{applicant_id}",
                                     json={"status": "shortlisted"}, headers=h)
        assert shortlisted.status_code == 200, shortlisted.text
        assert (await ac.patch(f"/api/recruitment/applicants/{applicant_id}",
                               json={"status": "hired"}, headers=h)).status_code == 422

        listed = (await ac.get(f"/api/recruitment/applicants?vacancy_id={vacancy_id}",
                               headers=h)).json()
        assert len(listed) == 1 and listed[0]["vacancy_title"] == "Mathematics Teacher"

        hired = await ac.post(f"/api/recruitment/applicants/{applicant_id}/hire", json={
            "designation": "Mathematics Teacher", "employee_code": "EMP-77"}, headers=h)
        assert hired.status_code == 200, hired.text
        assert hired.json()["account_active"] is False
        user_id = hired.json()["user_id"]

        # The hire is a staff account, but inactive: it cannot sign in.
        assert (await ac.post("/api/auth/login", json={
            "email": f"meera@{SLUG}.example.com", "password": "anything"},
            headers={"X-Tenant-Slug": SLUG})).status_code == 401

        # Hiring twice is refused, and a closed vacancy takes no new applicants.
        assert (await ac.post(f"/api/recruitment/applicants/{applicant_id}/hire",
                              json={}, headers=h)).status_code == 409
        await ac.patch(f"/api/recruitment/vacancies/{vacancy_id}",
                       json={"status": "closed"}, headers=h)
        assert (await ac.post("/api/recruitment/applicants", json={
            "vacancy_id": vacancy_id, "full_name": "Late Applicant",
            "phone": "9000000000"}, headers=h)).status_code == 409
