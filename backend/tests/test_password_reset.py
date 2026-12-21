"""Self-service password reset: request a link, use it once, and nothing leaks about who has an account."""
import re

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.core.notifications.email_service import email_service as email_service_instance
from app.seed import ensure_default_plans

SLUG = "resetflow"
ADMIN = "admin@resetflow.example.com"
APASS = "a-long-enough-pass"
NEWPASS = "another-long-pass"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


@pytest.fixture
def sent(monkeypatch):
    """Record the reset mail instead of sending it."""
    calls = []

    async def fake_send(template_key, to_email, context, idempotency_key=None):
        calls.append({"template_key": template_key, "to": to_email, "context": context})
        return True

    monkeypatch.setattr(email_service_instance, "send_email", fake_send, raising=True)
    return calls


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Reset Flow School", "admin_name": "Reset Admin",
        "admin_email": ADMIN, "admin_password": APASS, "desired_subdomain": SLUG,
    })).status_code == 200


async def _login(ac, email, password):
    return await ac.post("/api/auth/login", json={"email": email, "password": password},
                         headers={"X-Tenant-Slug": SLUG})


def _reset_calls(sent):
    """Registering the school sends its own mail; only count the reset ones."""
    return [c for c in sent if c["template_key"] == "password_reset"]


def _token_from(call):
    link = call["context"]["reset_url"]
    assert "/reset-password?token=" in link
    return link.split("token=", 1)[1]


@pytest.mark.asyncio
async def test_known_address_gets_a_link_and_the_link_changes_the_password(sent):
    async with _client() as ac:
        await _setup(ac)
        r = await ac.post("/api/auth/forgot-password", json={"email": ADMIN},
                          headers={"X-Tenant-Slug": SLUG})
        assert r.status_code == 200, r.text
        assert r.json()["status"] == "sent"
        calls = _reset_calls(sent)
        assert len(calls) == 1
        assert calls[0]["to"] == ADMIN
        assert calls[0]["context"]["school_name"] == "Reset Flow School"
        assert calls[0]["context"]["valid_minutes"] == 30

        token = _token_from(calls[0])
        done = await ac.post("/api/auth/reset-password", json={"token": token, "new_password": NEWPASS})
        assert done.status_code == 200, done.text

        assert (await _login(ac, ADMIN, NEWPASS)).status_code == 200
        assert (await _login(ac, ADMIN, APASS)).status_code == 401


@pytest.mark.asyncio
async def test_the_same_link_cannot_be_used_twice(sent):
    async with _client() as ac:
        await _setup(ac)
        await ac.post("/api/auth/forgot-password", json={"email": ADMIN}, headers={"X-Tenant-Slug": SLUG})
        token = _token_from(_reset_calls(sent)[0])
        assert (await ac.post("/api/auth/reset-password", json={"token": token, "new_password": NEWPASS})).status_code == 200
        again = await ac.post("/api/auth/reset-password", json={"token": token, "new_password": "third-long-pass"})
        assert again.status_code == 400
        assert "already been used" in again.json()["detail"]


@pytest.mark.asyncio
async def test_unknown_address_answers_the_same_and_sends_nothing(sent):
    async with _client() as ac:
        await _setup(ac)
        r = await ac.post("/api/auth/forgot-password", json={"email": "nobody@resetflow.example.com"},
                          headers={"X-Tenant-Slug": SLUG})
        assert r.status_code == 200
        assert r.json()["status"] == "sent"
        assert _reset_calls(sent) == []


@pytest.mark.asyncio
async def test_a_bad_token_is_refused(sent):
    async with _client() as ac:
        await _setup(ac)
        r = await ac.post("/api/auth/reset-password", json={"token": "not-a-real-token-value", "new_password": NEWPASS})
        assert r.status_code == 400
        assert (await _login(ac, ADMIN, APASS)).status_code == 200
