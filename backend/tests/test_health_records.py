"""Health and counselling records, and who may see a confidential note."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "health"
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
        "school_name": "Health School", "admin_name": "Health Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 2", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Health Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    return h, cid, sid


@pytest.mark.asyncio
async def test_records_are_kept_and_counselling_notes_are_restricted():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)

        allergy = await ac.post(f"/api/health/students/{sid}", json={
            "kind": "allergy", "title": "Peanut allergy", "details": "Carries an auto-injector",
            "recorded_on": "2026-04-01"}, headers=h)
        assert allergy.status_code == 200, allergy.text
        assert allergy.json()["confidential"] is False

        visit = await ac.post(f"/api/health/students/{sid}", json={
            "kind": "clinic_visit", "title": "Fever, sent home",
            "follow_up_on": "2020-01-01"}, headers=h)
        assert visit.status_code == 200

        # A counselling note is confidential by default.
        note = await ac.post(f"/api/health/students/{sid}", json={
            "kind": "counselling", "title": "Session 1",
            "details": "Discussed exam stress"}, headers=h)
        assert note.status_code == 200
        assert note.json()["confidential"] is True

        listed = (await ac.get(f"/api/health/students/{sid}", headers=h)).json()
        assert {r["kind"] for r in listed} == {"allergy", "clinic_visit", "counselling"}

        only_allergies = (await ac.get(f"/api/health/students/{sid}?kind=allergy", headers=h)).json()
        assert [r["title"] for r in only_allergies] == ["Peanut allergy"]

        summary = (await ac.get("/api/health/summary", headers=h)).json()
        assert summary["records"] == 3
        assert summary["students_with_allergies"] == 1
        assert any(f["title"] == "Fever, sent home" for f in summary["follow_ups_due"])

        # An unknown kind is refused rather than stored.
        assert (await ac.post(f"/api/health/students/{sid}", json={
            "kind": "gossip", "title": "nope"}, headers=h)).status_code == 422

        assert (await ac.delete(f"/api/health/records/{allergy.json()['id']}", headers=h)).status_code == 200

        # Another school sees nothing.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Health School", "admin_name": "Other Admin",
            "admin_email": "admin@health2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "health2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@health2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "health2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "health2"}
        assert (await ac.get(f"/api/health/students/{sid}", headers=h2)).status_code == 404
        assert (await ac.get("/api/health/summary", headers=h2)).json()["records"] == 0
