"""Two-factor sign-in: set up, enforced at login, recovery codes work once, turning it off."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.core.totp import code_at
from app.seed import ensure_default_plans

SLUG = "mfaschool"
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
        "school_name": "MFA School", "admin_name": "MFA Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_setup_then_login_needs_the_code_and_recovery_codes_work_once():
    async with _client() as ac:
        h = await _school(ac)

        status = (await ac.get("/api/mfa/status", headers=h)).json()
        assert status == {"enabled": False, "enabled_at": None, "recovery_codes_left": 0}

        setup = await ac.post("/api/mfa/setup", headers=h)
        assert setup.status_code == 200, setup.text
        secret = setup.json()["secret"]
        assert setup.json()["otpauth_url"].startswith("otpauth://totp/")

        # Nothing is enforced until the first code is confirmed.
        assert (await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                              headers={"X-Tenant-Slug": SLUG})).status_code == 200

        wrong = await ac.post("/api/mfa/enable", json={"code": "000000"}, headers=h)
        assert wrong.status_code == 422

        enabled = await ac.post("/api/mfa/enable", json={"code": code_at(secret)}, headers=h)
        assert enabled.status_code == 200, enabled.text
        recovery = enabled.json()["recovery_codes"]
        assert len(recovery) == 8

        # A correct password alone no longer gets a session.
        first = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                              headers={"X-Tenant-Slug": SLUG})
        assert first.status_code == 401
        assert first.json()["detail"] == "mfa_required"

        bad = await ac.post("/api/auth/login", json={
            "email": EMAIL, "password": PASSWORD, "mfa_code": "123456"},
            headers={"X-Tenant-Slug": SLUG})
        assert bad.status_code == 401

        ok = await ac.post("/api/auth/login", json={
            "email": EMAIL, "password": PASSWORD, "mfa_code": code_at(secret)},
            headers={"X-Tenant-Slug": SLUG})
        assert ok.status_code == 200, ok.text
        assert ok.json()["access_token"]

        # A recovery code signs in once, then is spent.
        once = await ac.post("/api/auth/login", json={
            "email": EMAIL, "password": PASSWORD, "mfa_code": recovery[0]},
            headers={"X-Tenant-Slug": SLUG})
        assert once.status_code == 200, once.text
        twice = await ac.post("/api/auth/login", json={
            "email": EMAIL, "password": PASSWORD, "mfa_code": recovery[0]},
            headers={"X-Tenant-Slug": SLUG})
        assert twice.status_code == 401

        assert (await ac.get("/api/mfa/status", headers=h)).json()["recovery_codes_left"] == 7

        # Turning it off needs a live code.
        assert (await ac.post("/api/mfa/disable", json={"code": "000000"}, headers=h)).status_code == 422
        assert (await ac.post("/api/mfa/disable", json={"code": code_at(secret)}, headers=h)).status_code == 200
        assert (await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                              headers={"X-Tenant-Slug": SLUG})).status_code == 200

        audit = (await ac.get("/api/reports/audit-trail?action=mfa_", headers=h)).json()
        actions = {row["action"] for row in audit}
        assert any("mfa_enabled" in a for a in actions)
        assert any("mfa_disabled" in a for a in actions)


@pytest.mark.asyncio
async def test_a_recovery_code_can_turn_it_off_and_new_codes_replace_old():
    async with _client() as ac:
        h = await _school(ac)
        secret = (await ac.post("/api/mfa/setup", headers=h)).json()["secret"]
        codes = (await ac.post("/api/mfa/enable", json={"code": code_at(secret)}, headers=h)).json()["recovery_codes"]

        fresh = await ac.post("/api/mfa/recovery-codes", json={"code": code_at(secret)}, headers=h)
        assert fresh.status_code == 200
        new_codes = fresh.json()["recovery_codes"]
        assert new_codes != codes

        # The old set no longer works; the new one does.
        assert (await ac.post("/api/auth/login", json={
            "email": EMAIL, "password": PASSWORD, "mfa_code": codes[0]},
            headers={"X-Tenant-Slug": SLUG})).status_code == 401

        off = await ac.post("/api/mfa/disable", json={"code": new_codes[0]}, headers=h)
        assert off.status_code == 200, off.text
        assert (await ac.get("/api/mfa/status", headers=h)).json()["enabled"] is False
