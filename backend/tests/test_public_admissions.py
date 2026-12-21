"""The public admission form: a family with no account can apply, and the school sees it."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "pubadm"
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
        "school_name": "Public Admission School", "admin_name": "Pub Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 1", "section": "A"}, headers=h)).json()["id"]
    return h, cid


@pytest.mark.asyncio
async def test_a_family_can_apply_without_a_login_and_the_school_sees_it():
    async with _client() as ac:
        h, cid = await _school(ac)

        info = await ac.get(f"/api/public/admissions/{SLUG}")
        assert info.status_code == 200, info.text
        assert info.json()["school"] == "Public Admission School"
        assert [c["name"] for c in info.json()["classes"]] == ["Grade 1"]
        assert (await ac.get("/api/public/admissions/no-such-school")).status_code == 404

        sent = await ac.post(f"/api/public/admissions/{SLUG}", json={
            "student_name": "Aarav Sharma", "date_of_birth": "2019-06-12",
            "guardian_name": "Meera Sharma", "phone": "+91 98765 43210",
            "email": "meera@example.com", "class_applied_id": cid,
            "previous_school": "Little Steps", "message": "Please consider.",
        })
        assert sent.status_code == 200, sent.text
        number = sent.json()["application_number"]
        assert number.startswith("APP-")

        # A second application gets its own number.
        second = await ac.post(f"/api/public/admissions/{SLUG}", json={
            "student_name": "Diya Sharma", "phone": "9876500000"})
        assert second.status_code == 200
        assert second.json()["application_number"] != number

        # A class from another school is refused rather than accepted silently.
        bad = await ac.post(f"/api/public/admissions/{SLUG}", json={
            "student_name": "Wrong Class", "phone": "9876511111", "class_applied_id": 99999})
        assert bad.status_code == 422

        # A missing phone is refused: the school has to be able to call back.
        assert (await ac.post(f"/api/public/admissions/{SLUG}", json={
            "student_name": "No Phone"})).status_code == 422

        # It shows up in the school's admissions pipeline.
        apps = await ac.get("/api/admissions/applications", headers=h)
        assert apps.status_code == 200, apps.text
        rows = apps.json()
        rows = rows if isinstance(rows, list) else rows.get("applications", [])
        assert any(r["application_number"] == number for r in rows)

        enquiries = await ac.get("/api/admissions/enquiries", headers=h)
        if enquiries.status_code == 200:
            erows = enquiries.json()
            erows = erows if isinstance(erows, list) else erows.get("enquiries", [])
            assert any(e["student_name"] == "Aarav Sharma" and e.get("source") == "web" for e in erows)
