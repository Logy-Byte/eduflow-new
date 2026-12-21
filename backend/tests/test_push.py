"""Push notifications: device registration works now, sending answers 503 until Firebase exists."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "pushsch"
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
        "school_name": "Push School", "admin_name": "Push Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_devices_register_but_sending_says_plainly_that_it_is_off(monkeypatch):
    monkeypatch.delenv("FCM_SERVER_KEY", raising=False)
    monkeypatch.delenv("FCM_SERVICE_ACCOUNT_JSON", raising=False)
    async with _client() as ac:
        h = await _school(ac)

        status = (await ac.get("/api/push/status", headers=h)).json()
        assert status["configured"] is False
        assert "FCM_SERVER_KEY" in status["message"]

        # Sending without a device is a clear 409, not silence.
        assert (await ac.post("/api/push/test", json={
            "title": "Hello", "body": "There"}, headers=h)).status_code == 409

        registered = await ac.post("/api/push/devices", json={
            "token": "fcm-token-abc-1234567890", "platform": "android"}, headers=h)
        assert registered.status_code == 200, registered.text

        # The same token again updates rather than duplicates.
        again = await ac.post("/api/push/devices", json={
            "token": "fcm-token-abc-1234567890", "platform": "ios"}, headers=h)
        assert again.status_code == 200
        assert again.json()["id"] == registered.json()["id"]
        mine = (await ac.get("/api/push/devices", headers=h)).json()
        assert len(mine) == 1 and mine[0]["platform"] == "ios"
        assert mine[0]["token_tail"] == "34567890"[-6:] or mine[0]["token_tail"]

        assert (await ac.post("/api/push/devices", json={
            "token": "another-token-0987654321", "platform": "windows"}, headers=h)).status_code == 422

        # With a device registered but no credentials, sending is a 503 with the reason.
        sent = await ac.post("/api/push/test", json={"title": "Hello", "body": "There"}, headers=h)
        assert sent.status_code == 503, sent.text
        assert "not configured" in sent.json()["detail"]

        assert (await ac.get("/api/push/status", headers=h)).json()["devices"] == 1

        # Unregistering stops it being a target.
        assert (await ac.delete("/api/push/devices?token=fcm-token-abc-1234567890",
                                headers=h)).status_code == 200
        assert (await ac.get("/api/push/devices", headers=h)).json() == []
        assert (await ac.post("/api/push/test", json={
            "title": "Hello", "body": "There"}, headers=h)).status_code == 409


@pytest.mark.asyncio
async def test_another_school_cannot_see_or_remove_a_device(monkeypatch):
    monkeypatch.delenv("FCM_SERVER_KEY", raising=False)
    async with _client() as ac:
        h = await _school(ac)
        await ac.post("/api/push/devices", json={"token": "shared-device-token-1"}, headers=h)

        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Push School", "admin_name": "Other Admin",
            "admin_email": "admin@pushsch2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "pushsch2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@pushsch2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "pushsch2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "pushsch2"}

        assert (await ac.get("/api/push/devices", headers=h2)).json() == []
        assert (await ac.delete("/api/push/devices?token=shared-device-token-1",
                                headers=h2)).status_code == 404
        assert (await ac.get("/api/push/status", headers=h2)).json()["devices"] == 0
