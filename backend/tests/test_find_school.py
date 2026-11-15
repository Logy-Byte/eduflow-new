"""find-school by slug and by email, and a miss. Pins the email lookup (no DISTINCT over the JSON theme column)."""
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
async def test_find_school_by_slug_email_and_miss():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Find School", "admin_name": "Admin",
            "admin_email": "admin@findschool.example.com", "admin_password": "a-long-enough-pass",
            "desired_subdomain": "findschool",
        })).status_code == 200
        by_slug = await ac.get("/api/auth/find-school", params={"q": "findschool"})
        assert by_slug.status_code == 200 and by_slug.json()["found"] is True
        by_email = await ac.get("/api/auth/find-school", params={"q": "Admin@FindSchool.example.com"})
        assert by_email.status_code == 200
        assert [i["slug"] for i in by_email.json()["institutions"]] == ["findschool"]
        miss = await ac.get("/api/auth/find-school", params={"q": "nobody@example.com"})
        assert miss.status_code == 200 and miss.json() == {"found": False, "institutions": []}
