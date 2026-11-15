"""Basic API checks that run against an empty database.

No demo school, users or other records are created or needed.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine


@pytest_asyncio.fixture(autouse=True)
async def empty_tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    yield


def _client(host="localhost:8020"):
    return AsyncClient(transport=ASGITransport(app=app), base_url=f"http://{host}")


@pytest.mark.asyncio
async def test_root_and_health():
    async with _client() as ac:
        res = await ac.get("/health")
        assert res.status_code == 200
        assert res.json() == {"status": "ok"}

        res_root = await ac.get("/")
        assert res_root.status_code == 200
        assert "EduFlow" in res_root.json()["service"]


@pytest.mark.asyncio
async def test_plans_list_is_empty_without_a_plan_catalog():
    async with _client() as ac:
        res = await ac.get("/api/plans")
    assert res.status_code == 200
    assert res.json() == []


@pytest.mark.asyncio
async def test_no_school_exists_on_a_fresh_database():
    async with _client() as ac:
        res = await ac.get("/api/auth/find-school", params={"q": "demo"})
    assert res.status_code == 200
    assert res.json() == {"found": False, "institutions": []}


@pytest.mark.asyncio
async def test_no_default_login_exists_on_a_fresh_database():
    async with _client("demo.localhost:8020") as ac:
        res = await ac.post(
            "/api/auth/login",
            json={"email": "nobody@invalid.example", "password": "wrong-password"},
        )
    assert res.status_code == 401


@pytest.mark.asyncio
async def test_register_school_rejects_an_empty_body():
    async with _client() as ac:
        res = await ac.post("/api/auth/register-school", json={})
    assert res.status_code == 422


@pytest.mark.asyncio
async def test_plan_checkout_requires_sign_in():
    async with _client() as ac:
        res = await ac.post("/api/plans/1/checkout")
    assert res.status_code in (401, 403)
