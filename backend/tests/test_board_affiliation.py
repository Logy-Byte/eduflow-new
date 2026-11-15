"""The board is typed by the school, never defaulted. Throwaway test database only."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _register(ac, slug, board=None):
    body = {
        "school_name": "Board School", "admin_name": "Board Admin",
        "admin_email": f"admin@{slug}.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": slug,
    }
    if board is not None:
        body["board_affiliation"] = board
    assert (await ac.post("/api/auth/register-school", json=body)).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": f"admin@{slug}.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": slug})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": slug}


@pytest.mark.asyncio
async def test_board_blank_stays_blank_and_can_be_edited():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _register(ac, "boardblank")
        assert (await ac.get("/api/organization", headers=h)).json()["board_affiliation"] is None
        r = await ac.put("/api/organization", json={"board_affiliation": "State Board"}, headers=h)
        assert r.status_code == 200, r.text
        assert (await ac.get("/api/organization", headers=h)).json()["board_affiliation"] == "State Board"


@pytest.mark.asyncio
async def test_board_chosen_at_signup_is_kept():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _register(ac, "boardicse", board="  ICSE ")
        assert (await ac.get("/api/organization", headers=h)).json()["board_affiliation"] == "ICSE"
