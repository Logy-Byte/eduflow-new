"""Staff archive: a staff account retires without losing its history, and a class teacher
cannot be archived until the section is handed on."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.models.models import ActivityLog
from app.seed import ensure_default_plans

SLUG = "staffarc"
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
        "school_name": "Staff School", "admin_name": "Staff Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    made = await ac.post("/api/teachers", json={
        "full_name": "Leaving Person", "email": f"leaving@{SLUG}.example.com",
        "password": "teacher-long-pass"}, headers=h)
    assert made.status_code == 200, made.text
    return h, made.json()["id"], made.json()["user_id"]


@pytest.mark.asyncio
async def test_archiving_closes_the_sign_in_and_hides_the_person_but_keeps_the_profile():
    async with _client() as ac:
        h, profile_id, user_id = await _setup(ac)

        before = (await ac.get("/api/teachers", headers=h)).json()
        assert any(t["email"] == f"leaving@{SLUG}.example.com" for t in before)

        gone = await ac.delete(f"/api/teachers/{profile_id}", headers=h)
        assert gone.status_code == 200, gone.text
        assert gone.json()["archived"] is True

        after = (await ac.get("/api/teachers", headers=h)).json()
        assert not any(t["email"] == f"leaving@{SLUG}.example.com" for t in after)

        archived = (await ac.get("/api/teachers?status=archived", headers=h)).json()
        assert any(t["email"] == f"leaving@{SLUG}.example.com" for t in archived)
        everyone = (await ac.get("/api/teachers?status=all", headers=h)).json()
        assert any(t["email"] == f"leaving@{SLUG}.example.com" for t in everyone)

        # The profile still exists and its records are intact.
        assert (await ac.get(f"/api/teachers/{profile_id}/overview", headers=h)).status_code == 200

        # The sign-in is closed.
        login = await ac.post("/api/auth/login", json={
            "email": f"leaving@{SLUG}.example.com", "password": "teacher-long-pass"},
            headers={"X-Tenant-Slug": SLUG})
        assert login.status_code in (401, 403), login.text

        # Archiving again says so instead of failing.
        again = await ac.delete(f"/api/teachers/{profile_id}", headers=h)
        assert again.status_code == 200 and again.json()["already_archived"] is True

        async with AsyncSessionLocal() as db:
            actions = (await db.execute(select(ActivityLog.action))).scalars().all()
        assert "staff.archived" in actions
        assert (await ac.delete("/api/teachers/9999", headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_a_class_teacher_is_refused_until_the_section_is_reassigned():
    async with _client() as ac:
        h, profile_id, user_id = await _setup(ac)

        made = await ac.post("/api/classes", json={
            "name": "Grade 6", "section": "A", "class_teacher_id": user_id}, headers=h)
        assert made.status_code == 200, made.text
        class_id = made.json()["id"]

        refused = await ac.delete(f"/api/teachers/{profile_id}", headers=h)
        assert refused.status_code == 409, refused.text
        assert "class teacher" in refused.json()["detail"]

        moved = await ac.put(f"/api/classes/{class_id}", json={"class_teacher_id": None}, headers=h)
        assert moved.status_code == 200, moved.text
        assert (await ac.delete(f"/api/teachers/{profile_id}", headers=h)).status_code == 200
