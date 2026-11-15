"""A newly registered institution has no classes until the admin adds them.

Runs the real registration route against the throwaway test database.
"""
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


@pytest.mark.asyncio
async def test_new_institution_has_no_classes():
    slug = "emptystart"
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        reg = await ac.post("/api/auth/register-school", json={
            "school_name": "Empty Start School",
            "admin_name": "Test Admin",
            "admin_email": "admin@emptystart.example.com",
            "admin_password": "a-long-enough-pass",
            "desired_subdomain": slug,
        })
        assert reg.status_code == 200, reg.text
        login = await ac.post(
            "/api/auth/login",
            json={"email": "admin@emptystart.example.com", "password": "a-long-enough-pass"},
            headers={"X-Tenant-Slug": slug},
        )
        assert login.status_code == 200, login.text
        token = login.json()["access_token"]
        classes = await ac.get("/api/classes", headers={"Authorization": f"Bearer {token}", "X-Tenant-Slug": slug})
    assert classes.status_code == 200, classes.text
    assert classes.json() == []
