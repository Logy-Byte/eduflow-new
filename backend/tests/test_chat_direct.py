"""One-to-one messaging: the directory a parent can use, and read receipts."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "chatdir"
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
        "school_name": "Chat Directory School", "admin_name": "Chat Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 4", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Chat Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    return h, cid, sid


@pytest.mark.asyncio
async def test_the_directory_lists_people_you_may_message_and_receipts_work():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)

        directory = await ac.get("/api/chat/directory", headers=h)
        assert directory.status_code == 200, directory.text
        names = [p["name"] for p in directory.json()]
        assert "Chat Child" in names  # staff can reach a student
        assert all(p["user_type"] in ("owner", "principal", "teacher", "staff", "admin",
                                      "parent", "student") for p in directory.json())

        searched = (await ac.get("/api/chat/directory?search=Chat Child", headers=h)).json()
        assert [p["name"] for p in searched] == ["Chat Child"]

        # The student's own login sees staff, not other children.
        login = await ac.post("/api/auth/login",
                              json={"email": f"child@{SLUG}.example.com",
                                    "password": "another-long-pass"},
                              headers={"X-Tenant-Slug": SLUG})
        hs = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        child_view = (await ac.get("/api/chat/directory", headers=hs)).json()
        assert all(p["user_type"] in ("owner", "principal", "teacher", "staff", "admin")
                   for p in child_view)
        assert "Chat Admin" in [p["name"] for p in child_view]

        # The admin writes to the student, the student reads it, the sender sees the receipt.
        child_user_id = next(p["id"] for p in directory.json() if p["name"] == "Chat Child")

        sent = await ac.post("/api/chat/messages", json={
            "recipient_id": child_user_id, "message": "Please collect the report card"}, headers=h)
        assert sent.status_code == 200, sent.text
        message_id = sent.json()["id"]

        before = (await ac.get(f"/api/chat/messages/{message_id}/receipt", headers=h)).json()
        assert before["read"] is False

        read = await ac.post("/api/chat/messages/read", json={"message_ids": [message_id]}, headers=hs)
        assert read.status_code == 200, read.text
        assert read.json()["marked"] == [message_id]

        after = (await ac.get(f"/api/chat/messages/{message_id}/receipt", headers=h)).json()
        assert after["read"] is True and after["read_at"]

        # Only the sender sees the receipt.
        assert (await ac.get(f"/api/chat/messages/{message_id}/receipt", headers=hs)).status_code == 403

        # A message not addressed to you cannot be marked read.
        assert (await ac.post("/api/chat/messages/read", json={"message_ids": [message_id]},
                              headers=h)).status_code == 404
