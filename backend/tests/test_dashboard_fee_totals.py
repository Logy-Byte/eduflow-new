"""Dashboard fee totals: school-wide money is only returned to roles that may see it."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "dashflow"
ADMIN = "admin@dashflow.example.com"
APASS = "a-long-enough-pass"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


@pytest.mark.asyncio
async def test_owner_gets_fee_totals():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Dash Flow School", "admin_name": "Dash Admin",
            "admin_email": ADMIN, "admin_password": APASS, "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login", json={"email": ADMIN, "password": APASS}, headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        r = await ac.get("/api/dashboard/overview", headers=h)
        assert r.status_code == 200, r.text
        k = r.json()["kpis"]
        assert k["total_billed"] == 0.0 and k["total_collected"] == 0.0
