"""Removing a message: the sender can take back their own, a manager can remove any."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "chatdel"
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
        "school_name": "Chat Delete School", "admin_name": "Del Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    made = await ac.post("/api/students", json={
        "full_name": "Del Child", "email": f"child@{SLUG}.example.com",
        "password": "another-long-pass"}, headers=h)
    assert made.status_code == 200, made.text
    child_login = await ac.post("/api/auth/login",
                                json={"email": f"child@{SLUG}.example.com",
                                      "password": "another-long-pass"},
                                headers={"X-Tenant-Slug": SLUG})
    hs = {"Authorization": f"Bearer {child_login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    return h, hs


@pytest.mark.asyncio
async def test_the_sender_can_withdraw_a_message_and_a_stranger_cannot():
    async with _client() as ac:
        h, hs = await _setup(ac)

        directory = (await ac.get("/api/chat/directory", headers=h)).json()
        child_user = next(p for p in directory if p["name"] == "Del Child")

        sent = await ac.post("/api/chat/messages", json={
            "recipient_id": child_user["id"], "message": "Sent by mistake"}, headers=h)
        assert sent.status_code == 200, sent.text
        msg_id = sent.json()["id"]

        # The recipient cannot delete a message they did not send.
        assert (await ac.delete(f"/api/chat/messages/{msg_id}", headers=hs)).status_code == 403

        # The sender can, once.
        assert (await ac.delete(f"/api/chat/messages/{msg_id}", headers=h)).status_code == 200
        assert (await ac.delete(f"/api/chat/messages/{msg_id}", headers=h)).status_code == 404

        audit = (await ac.get("/api/reports/audit-trail?action=chat.message_deleted", headers=h)).json()
        assert audit and audit[0]["entity_id"] == msg_id

        # Another school cannot touch this school's messages.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Chat School", "admin_name": "Other Admin",
            "admin_email": "admin@chatdel2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "chatdel2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@chatdel2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "chatdel2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "chatdel2"}
        leftover = await ac.post("/api/chat/messages", json={"message": "Stays put"}, headers=h)
        assert (await ac.delete(f"/api/chat/messages/{leftover.json()['id']}", headers=h2)).status_code == 404


@pytest.mark.asyncio
async def test_a_message_that_was_read_can_still_be_withdrawn():
    async with _client() as ac:
        h, hs = await _setup(ac)
        directory = (await ac.get("/api/chat/directory", headers=h)).json()
        child_user = next(p for p in directory if p["name"] == "Del Child")
        sent = await ac.post("/api/chat/messages", json={
            "recipient_id": child_user["id"], "message": "Read then withdrawn"}, headers=h)
        msg_id = sent.json()["id"]
        assert (await ac.post("/api/chat/messages/read", json={"message_ids": [msg_id]},
                              headers=hs)).status_code == 200
        assert (await ac.delete(f"/api/chat/messages/{msg_id}", headers=h)).status_code == 200
