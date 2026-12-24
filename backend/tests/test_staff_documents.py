"""Staff documents: what is on file for each person, and what is about to lapse."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import AsyncSessionLocal, Base, engine
from app.seed import ensure_default_plans

SLUG = "staffdocsch"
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
        "school_name": "Staff Doc School", "admin_name": "Doc Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_documents_are_kept_with_expiry_and_the_lapsing_ones_listed():
    async with _client() as ac:
        h = await _school(ac)
        me = (await ac.get("/api/auth/me", headers=h)).json()
        admin_id = me["id"]

        contract = await ac.post("/api/staff-documents", json={
            "user_id": admin_id, "kind": "contract", "title": "Appointment letter",
            "issued_on": "2024-06-01"}, headers=h)
        assert contract.status_code == 200, contract.text
        assert contract.json()["status"] == "no_expiry"

        police = await ac.post("/api/staff-documents", json={
            "user_id": admin_id, "kind": "police_verification",
            "title": "Police verification", "issued_on": "2024-06-01",
            "expires_on": "2026-12-31"}, headers=h)
        assert police.status_code == 200, police.text

        listed = (await ac.get("/api/staff-documents", headers=h)).json()
        assert len(listed) == 2
        assert {row["kind"] for row in listed} == {"contract", "police_verification"}
        assert all(row["staff_name"] for row in listed)

        # The police verification expires inside 60 days from today, so it is a reminder.
        expiring = (await ac.get("/api/staff-documents?expiring_days=60", headers=h)).json()
        assert [row["kind"] for row in expiring] == ["police_verification"]
        assert expiring[0]["status"] in ("expiring", "expired")

        # An expiry before the issue date is refused.
        assert (await ac.post("/api/staff-documents", json={
            "user_id": admin_id, "kind": "degree", "title": "B.Ed",
            "issued_on": "2020-01-01", "expires_on": "2019-01-01"},
            headers=h)).status_code == 422

        # A person from nowhere is refused.
        assert (await ac.post("/api/staff-documents", json={
            "user_id": 999999, "kind": "contract", "title": "Ghost"},
            headers=h)).status_code == 404

        # The expiry can be extended, and that clears the reminder.
        patched = await ac.patch(f"/api/staff-documents/{police.json()['id']}",
                                 json={"expires_on": "2032-12-31"}, headers=h)
        assert patched.status_code == 200, patched.text
        assert patched.json()["status"] == "valid"
        assert (await ac.get("/api/staff-documents?expiring_days=60", headers=h)).json() == []

        # Deleting takes it off file.
        assert (await ac.delete(
            f"/api/staff-documents/{contract.json()['id']}", headers=h)).status_code == 200
        assert len((await ac.get("/api/staff-documents", headers=h)).json()) == 1
