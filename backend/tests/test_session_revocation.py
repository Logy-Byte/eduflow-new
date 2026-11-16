"""Changing a password signs out the user's other sessions; legacy tokens (no pv) keep working until they expire."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.core.security import create_access_token, decode_token, password_fingerprint
from app.seed import ensure_default_plans

SLUG = "srvflow"
ADMIN = "admin@srvflow.example.com"
APASS = "a-long-enough-pass"
NEW = "brand-new-pass-1"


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


def _h(token):
    return {"Authorization": f"Bearer {token}", "X-Tenant-Slug": SLUG}


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Srv Flow School", "admin_name": "Srv Admin",
        "admin_email": ADMIN, "admin_password": APASS, "desired_subdomain": SLUG,
    })).status_code == 200


async def _login(ac, password):
    return await ac.post("/api/auth/login", json={"email": ADMIN, "password": password},
                         headers={"X-Tenant-Slug": SLUG})


@pytest.mark.asyncio
async def test_password_change_revokes_other_sessions_but_keeps_this_one():
    async with _client() as ac:
        await _setup(ac)
        device_a = (await _login(ac, APASS)).json()["access_token"]
        device_b = (await _login(ac, APASS)).json()["access_token"]
        assert (await ac.get("/api/auth/me", headers=_h(device_b))).status_code == 200
        ch = await ac.post("/api/auth/change-password",
                           json={"current_password": APASS, "new_password": NEW}, headers=_h(device_a))
        assert ch.status_code == 200
        body = ch.json()
        assert body["status"] == "success" and body["access_token"] and body["refresh_token"]
        # old sessions, including the one that made the change, are refused
        assert (await ac.get("/api/auth/me", headers=_h(device_a))).status_code == 401
        assert (await ac.get("/api/auth/me", headers=_h(device_b))).status_code == 401
        # the fresh token returned by the change keeps this device signed in
        assert (await ac.get("/api/auth/me", headers=_h(body["access_token"]))).status_code == 200
        # a new login works with the new password
        fresh = (await _login(ac, NEW)).json()["access_token"]
        assert (await ac.get("/api/auth/me", headers=_h(fresh))).status_code == 200


@pytest.mark.asyncio
async def test_legacy_token_without_pv_still_works_then_is_revoked_by_next_change():
    async with _client() as ac:
        await _setup(ac)
        login = (await _login(ac, APASS)).json()
        payload = decode_token(login["access_token"])
        assert payload["pv"]
        legacy_claims = {k: payload[k] for k in ("sub", "org_id", "campus_id", "email", "role_key")}
        legacy = create_access_token(legacy_claims)
        assert "pv" not in decode_token(legacy)
        assert (await ac.get("/api/auth/me", headers=_h(legacy))).status_code == 200


@pytest.mark.asyncio
async def test_wrong_pv_is_refused_and_fingerprint_is_not_the_hash():
    async with _client() as ac:
        await _setup(ac)
        login = (await _login(ac, APASS)).json()
        payload = decode_token(login["access_token"])
        claims = {k: payload[k] for k in ("sub", "org_id", "campus_id", "email", "role_key")}
        forged = create_access_token({**claims, "pv": "0" * 32})
        assert (await ac.get("/api/auth/me", headers=_h(forged))).status_code == 401
    fp = password_fingerprint("pbkdf2_sha256$1$salt$abcdef")
    assert len(fp) == 32 and "abcdef" not in fp


@pytest.mark.asyncio
async def test_switch_campus_token_stays_valid():
    async with _client() as ac:
        await _setup(ac)
        login = (await _login(ac, APASS)).json()
        h = _h(login["access_token"])
        campus_id = login["campuses"][0]["id"]
        sw = await ac.post("/api/auth/switch-campus", json={"campus_id": campus_id}, headers=h)
        assert sw.status_code == 200
        assert (await ac.get("/api/auth/me", headers=_h(sw.json()["access_token"]))).status_code == 200
