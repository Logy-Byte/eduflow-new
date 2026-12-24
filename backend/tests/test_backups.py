"""Backup visibility: the app can say how old the last proved copy is."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "backupsch"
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
        "school_name": "Backup School", "admin_name": "Backup Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_no_record_is_reported_as_stale_and_a_proved_copy_clears_it():
    async with _client() as ac:
        h = await _school(ac)

        empty = (await ac.get("/api/ops/backups", headers=h)).json()
        assert empty["runs"] == []
        assert empty["stale"] is True
        assert empty["restore_proved"] is False
        assert empty["days_since_proved"] is None

        # A copy that was taken but never restored does not count as proved.
        taken = await ac.post("/api/ops/backups", json={
            "kind": "manual", "status": "ok", "size_bytes": 48213,
            "location": "/home/deploy/eduflow-backups/eduflow-20261224T120000Z.dump"},
            headers=h)
        assert taken.status_code == 200, taken.text
        after = (await ac.get("/api/ops/backups", headers=h)).json()
        assert after["last_ok_at"] is not None
        assert after["restore_proved"] is False
        assert after["days_since_proved"] == 0

        proved = await ac.post("/api/ops/backups", json={
            "kind": "scheduled", "status": "ok", "restore_checked": True,
            "sha256": "a" * 64, "note": "row counts matched"}, headers=h)
        assert proved.status_code == 200, proved.text
        latest = (await ac.get("/api/ops/backups", headers=h)).json()
        assert latest["restore_proved"] is True
        assert latest["stale"] is False
        assert latest["runs"][0]["restore_checked"] is True

        # A failed run is kept on record, and does not become the last good copy.
        failed = await ac.post("/api/ops/backups", json={
            "kind": "scheduled", "status": "failed", "note": "disk full"}, headers=h)
        assert failed.status_code == 200
        latest = (await ac.get("/api/ops/backups", headers=h)).json()
        assert latest["runs"][0]["status"] == "failed"
        assert latest["restore_proved"] is True

        # Bad input is refused.
        assert (await ac.post("/api/ops/backups", json={
            "kind": "weekly", "status": "ok"}, headers=h)).status_code == 422
        assert (await ac.post("/api/ops/backups", json={
            "kind": "manual", "status": "maybe"}, headers=h)).status_code == 422
