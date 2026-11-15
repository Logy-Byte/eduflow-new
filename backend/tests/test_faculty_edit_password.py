"""Faculty edit and self-service password change, through the real routes on the throwaway test database."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "fpwflow"
ADMIN = "admin@fpwflow.example.com"
APASS = "a-long-enough-pass"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _login(ac, email, password):
    return await ac.post("/api/auth/login", json={"email": email, "password": password},
                         headers={"X-Tenant-Slug": SLUG})


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Fpw Flow School", "admin_name": "Fpw Admin",
        "admin_email": ADMIN, "admin_password": APASS, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await _login(ac, ADMIN, APASS)
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


@pytest.mark.asyncio
async def test_faculty_edit_changes_profile_only():
    async with _client() as ac:
        h = await _setup(ac)
        t = await ac.post("/api/teachers", json={
            "full_name": "Tea One", "email": "tea@fpwflow.example.com", "password": "teacher-long-pass",
        }, headers=h)
        assert t.status_code == 200, t.text
        pid = t.json()["id"]
        r = await ac.put(f"/api/teachers/{pid}", json={
            "full_name": "Tea Renamed", "designation": "Head", "phone": "123", "max_weekly_hours": 18,
        }, headers=h)
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["full_name"] == "Tea Renamed" and body["designation"] == "Head"
        assert body["email"] == "tea@fpwflow.example.com"
        assert body["max_weekly_hours"] == 18
        # password still works, so the edit did not touch it
        assert (await _login(ac, "tea@fpwflow.example.com", "teacher-long-pass")).status_code == 200


@pytest.mark.asyncio
async def test_faculty_edit_rejects_unknown_and_bad_values():
    async with _client() as ac:
        h = await _setup(ac)
        assert (await ac.put("/api/teachers/9999", json={"designation": "x"}, headers=h)).status_code == 404
        t = await ac.post("/api/teachers", json={
            "full_name": "Tea One", "email": "tea@fpwflow.example.com", "password": "teacher-long-pass",
        }, headers=h)
        pid = t.json()["id"]
        assert (await ac.put(f"/api/teachers/{pid}", json={"department_id": 9999}, headers=h)).status_code == 400
        assert (await ac.put(f"/api/teachers/{pid}", json={"max_weekly_hours": -1}, headers=h)).status_code == 422


@pytest.mark.asyncio
async def test_faculty_edit_needs_permission():
    async with _client() as ac:
        h = await _setup(ac)
        t = await ac.post("/api/teachers", json={
            "full_name": "Tea One", "email": "tea@fpwflow.example.com", "password": "teacher-long-pass",
        }, headers=h)
        pid = t.json()["id"]
        tl = await _login(ac, "tea@fpwflow.example.com", "teacher-long-pass")
        th = {"Authorization": f"Bearer {tl.json()['access_token']}", "X-Tenant-Slug": SLUG}
        assert (await ac.put(f"/api/teachers/{pid}", json={"designation": "x"}, headers=th)).status_code == 403
        assert (await ac.put(f"/api/teachers/{pid}", json={"designation": "x"})).status_code in (401, 403)


@pytest.mark.asyncio
async def test_change_password_flow():
    async with _client() as ac:
        h = await _setup(ac)
        # wrong current password
        bad = await ac.post("/api/auth/change-password",
                            json={"current_password": "wrong-password", "new_password": "brand-new-pass-1"}, headers=h)
        assert bad.status_code == 400
        # too short
        short = await ac.post("/api/auth/change-password",
                              json={"current_password": APASS, "new_password": "short"}, headers=h)
        assert short.status_code == 422
        # same password
        same = await ac.post("/api/auth/change-password",
                             json={"current_password": APASS, "new_password": APASS}, headers=h)
        assert same.status_code == 400
        # unauthenticated
        assert (await ac.post("/api/auth/change-password",
                              json={"current_password": APASS, "new_password": "brand-new-pass-1"})).status_code in (401, 403)
        # success
        ok = await ac.post("/api/auth/change-password",
                           json={"current_password": APASS, "new_password": "brand-new-pass-1"}, headers=h)
        assert ok.status_code == 200
        assert (await _login(ac, ADMIN, APASS)).status_code in (400, 401)
        assert (await _login(ac, ADMIN, "brand-new-pass-1")).status_code == 200


@pytest.mark.asyncio
async def test_change_password_only_affects_caller():
    async with _client() as ac:
        h = await _setup(ac)
        await ac.post("/api/teachers", json={
            "full_name": "Tea One", "email": "tea@fpwflow.example.com", "password": "teacher-long-pass",
        }, headers=h)
        tl = await _login(ac, "tea@fpwflow.example.com", "teacher-long-pass")
        th = {"Authorization": f"Bearer {tl.json()['access_token']}", "X-Tenant-Slug": SLUG}
        assert (await ac.post("/api/auth/change-password",
                              json={"current_password": "teacher-long-pass", "new_password": "teacher-new-pass-2"},
                              headers=th)).status_code == 200
        assert (await _login(ac, ADMIN, APASS)).status_code == 200
        assert (await _login(ac, "tea@fpwflow.example.com", "teacher-new-pass-2")).status_code == 200
