"""Backup runs are the platform's record, not a school's.

`BackupRun` says so in its own docstring: the dump is of the whole database. A school
admin could list it, fabricate a row and delete a real one, because the routes were
guarded by a school-level permission and the delete looked the row up by id alone.
"""
import os

# The platform-admin dependency wants the address on the configured list as well as
# the flag, so say who the platform admin is before the app reads its settings.
os.environ["PLATFORM_ADMIN_EMAILS"] = "admin@bplatform.example.com"

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy import update

from app.core.config import settings
from app.core.db import AsyncSessionLocal, Base, engine
from app.models import User
from app.seed import ensure_default_plans
from main import app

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


async def _admin(ac, slug, platform=False):
    r = await ac.post("/api/auth/register-school", json={
        "school_name": f"{slug} school", "admin_name": f"{slug} admin",
        "admin_email": f"admin@{slug}.example.com", "admin_password": PASSWORD,
        "desired_subdomain": slug,
    })
    assert r.status_code == 200, r.text
    if platform:
        async with AsyncSessionLocal() as s:
            await s.execute(update(User).where(User.email == f"admin@{slug}.example.com").values(is_platform_admin=True))
            await s.commit()
    login = await ac.post("/api/auth/login", json={"email": f"admin@{slug}.example.com", "password": PASSWORD},
                          headers={"X-Tenant-Slug": slug})
    assert login.status_code == 200, login.text
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": slug}


@pytest.mark.asyncio
async def test_a_school_admin_cannot_touch_the_platforms_backups():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8022") as ac:
        school = await _admin(ac, "bschool")
        boss = await _admin(ac, "bplatform", platform=True)

        # The platform admin records one, and can read it back.
        made = await ac.post("/api/ops/backups", json={"kind": "manual", "status": "ok"}, headers=boss)
        assert made.status_code in (200, 201), made.text
        run_id = made.json()["id"]
        assert (await ac.get("/api/ops/backups", headers=boss)).status_code == 200

        # A school admin, inside their own school, is refused all three.
        assert (await ac.get("/api/ops/backups", headers=school)).status_code == 403
        assert (await ac.post("/api/ops/backups", json={"kind": "manual", "status": "ok"},
                              headers=school)).status_code == 403
        assert (await ac.delete(f"/api/ops/backups/{run_id}", headers=school)).status_code == 403

        # And the record is still there for the platform admin.
        assert (await ac.delete(f"/api/ops/backups/{run_id}", headers=boss)).status_code == 200
