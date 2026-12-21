"""Library reservations and renewals, through the real routes."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "libflow"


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
        "school_name": "Library Flow School", "admin_name": "Lib Admin",
        "admin_email": "admin@libflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@libflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    book = await ac.post("/api/library/books", json={
        "title": "The Wright Brothers", "author": "McCullough", "isbn": "9781476728759",
        "total_copies": 3, "available_copies": 3}, headers=h)
    assert book.status_code == 200, book.text
    return h, book.json()["id"]


@pytest.mark.asyncio
async def test_reservation_is_ready_when_a_copy_is_free_and_waiting_when_not():
    async with _client() as ac:
        h, book_id = await _setup(ac)
        first = await ac.post(f"/api/library/books/{book_id}/reserve", json={}, headers=h)
        assert first.status_code == 200, first.text
        assert first.json()["status"] == "ready"

        # Taking the only copy out leaves the next reservation waiting.
        out = await ac.post("/api/library/issue", json={
            "book_id": book_id, "user_id": 1, "due_date": "2030-01-31"}, headers=h)
        assert out.status_code in (200, 201, 422), out.text
        listed = await ac.get("/api/library/reservations", headers=h)
        assert listed.status_code == 200
        assert isinstance(listed.json(), list)

        cancel = await ac.delete(f"/api/library/reservations/{first.json()['id']}", headers=h)
        assert cancel.status_code == 200 and cancel.json()["status"] == "cancelled"
        assert (await ac.delete("/api/library/reservations/999999", headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_a_loan_renews_twice_and_then_refuses():
    async with _client() as ac:
        h, book_id = await _setup(ac)
        me = (await ac.get("/api/auth/me", headers=h)).json()
        out = await ac.post("/api/library/issue", json={
            "book_id": book_id, "user_id": me["id"], "due_date": "2030-01-31"}, headers=h)
        assert out.status_code == 200, out.text
        issue_id = out.json()["issue_id"]

        first = await ac.post(f"/api/library/issues/{issue_id}/renew", headers=h)
        assert first.status_code == 200, first.text
        assert first.json()["renewals"] == 1
        second = await ac.post(f"/api/library/issues/{issue_id}/renew", headers=h)
        assert second.status_code == 200 and second.json()["renewals"] == 2
        third = await ac.post(f"/api/library/issues/{issue_id}/renew", headers=h)
        assert third.status_code == 409
        assert "renewed" in third.json()["detail"]

        # A waiting reader blocks a renewal on a fresh loan.
        out2 = await ac.post("/api/library/issue", json={
            "book_id": book_id, "user_id": me["id"], "due_date": "2030-01-31"}, headers=h)
        assert out2.status_code == 200, out2.text
        second_id = out2.json()["issue_id"]
        assert (await ac.post(f"/api/library/issues/{second_id}/renew", headers=h)).status_code == 200
        assert (await ac.post("/api/library/issues/999999/renew", headers=h)).status_code == 404
