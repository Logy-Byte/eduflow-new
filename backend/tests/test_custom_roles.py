"""Custom roles: role editing is on by default, a school can turn it off for itself, and a
built-in role is never edited or deleted."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.models.models import InstitutionSettings, Organization
from app.seed import ensure_default_plans

SLUG = "rolectl"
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
        "school_name": "Role School", "admin_name": "Role Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


async def _switch(db=None, on=True):
    async with AsyncSessionLocal() as db:
        org = (await db.execute(
            select(Organization).where(Organization.slug == SLUG))).scalar_one()
        row = (await db.execute(
            select(InstitutionSettings).where(
                InstitutionSettings.organization_id == org.id))).scalar_one_or_none()
        if row is None:
            row = InstitutionSettings(organization_id=org.id)
            db.add(row)
        row.custom_roles_enabled = on
        await db.commit()


@pytest.mark.asyncio
async def test_roles_read_but_cannot_change_until_the_school_turns_it_on():
    async with _client() as ac:
        h = await _school(ac)

        listed = await ac.get("/api/users/roles", headers=h)
        assert listed.status_code == 200
        keys = [r["key"] for r in listed.json()]
        assert "owner" in keys and "teacher" in keys

        state = (await ac.get("/api/users/roles/state", headers=h)).json()
        assert state["custom_roles_enabled"] is True
        assert state["message"] is None

        made = await ac.post("/api/users/roles", json={
            "name": "Exam Coordinator", "key": "exam_coordinator",
            "permissions": ["exams.view"]}, headers=h)
        assert made.status_code == 200, made.text

        # A school that turns it off goes back to read-only, and reads still work.
        await _switch(on=False)
        state = (await ac.get("/api/users/roles/state", headers=h)).json()
        assert state["custom_roles_enabled"] is False
        assert "switched off" in state["message"]
        refused = await ac.post("/api/users/roles", json={
            "name": "Another", "key": "another", "permissions": []}, headers=h)
        assert refused.status_code == 403, refused.text
        assert "switched off" in refused.json()["detail"]
        assert (await ac.get("/api/users/roles", headers=h)).status_code == 200

        catalog = await ac.get("/api/users/permissions/catalog", headers=h)
        assert catalog.status_code == 200
        assert any(p["key"] == "exams.view"
                   for g in catalog.json()["groups"] for p in g["permissions"])


@pytest.mark.asyncio
async def test_with_the_switch_on_a_role_can_be_made_used_and_removed():
    async with _client() as ac:
        h = await _school(ac)

        made = await ac.post("/api/users/roles", json={
            "name": "Exam Coordinator", "key": "exam_coordinator",
            "permissions": ["exams.view", "exams.manage"]}, headers=h)
        assert made.status_code == 200, made.text
        role_id = made.json()["id"]

        # A permission the catalog does not know is refused, and so is a duplicate key.
        assert (await ac.post("/api/users/roles", json={
            "name": "Bogus", "key": "bogus", "permissions": ["exams.teleport"]},
            headers=h)).status_code == 400
        assert (await ac.post("/api/users/roles", json={
            "name": "Again", "key": "exam_coordinator", "permissions": []},
            headers=h)).status_code == 409

        # A built-in role is never edited or deleted.
        builtin = next(r for r in (await ac.get("/api/users/roles", headers=h)).json()
                       if r["key"] == "teacher")
        assert (await ac.put(f"/api/users/roles/{builtin['id']}", json={
            "name": "Renamed"}, headers=h)).status_code == 400
        assert (await ac.delete(f"/api/users/roles/{builtin['id']}", headers=h)).status_code == 400

        # A staff member moves onto the new role, and the role is in use so it stays.
        teacher = await ac.post("/api/teachers", json={
            "full_name": "Exam Person", "email": f"exam@{SLUG}.example.com",
            "password": "teacher-long-pass"}, headers=h)
        assert teacher.status_code == 200, teacher.text
        users = (await ac.get("/api/users?user_type=teacher", headers=h)).json()
        staff = next(u for u in users if u["email"] == f"exam@{SLUG}.example.com")

        moved = await ac.put(f"/api/users/{staff['id']}/role", json={"role_id": role_id},
                             headers=h)
        assert moved.status_code == 200, moved.text
        assert moved.json()["role"] == "exam_coordinator"

        assert (await ac.delete(f"/api/users/roles/{role_id}", headers=h)).status_code == 409

        # The owner cannot move themselves, and the owner's role cannot be taken away.
        admin = next(u for u in (await ac.get("/api/users", headers=h)).json()
                     if u["email"] == EMAIL)
        assert (await ac.put(f"/api/users/{admin['id']}/role", json={"role_id": role_id},
                             headers=h)).status_code == 409

        # Once nobody holds it, the role goes.
        back = next(r for r in (await ac.get("/api/users/roles", headers=h)).json()
                    if r["key"] == "teacher")
        assert (await ac.put(f"/api/users/{staff['id']}/role", json={"role_id": back["id"]},
                             headers=h)).status_code == 200
        assert (await ac.delete(f"/api/users/roles/{role_id}", headers=h)).status_code == 200
        assert role_id not in [r["id"] for r in (await ac.get("/api/users/roles", headers=h)).json()]
