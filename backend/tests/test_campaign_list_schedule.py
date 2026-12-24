"""The campaigns list carries the schedule, so the screen can show it."""
import pytest
import pytest_asyncio
from datetime import datetime, timedelta, timezone
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "camplist"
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


@pytest.mark.asyncio
async def test_a_scheduled_campaign_shows_its_date_in_the_list():
    async with _client() as ac:
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Camp List School", "admin_name": "List Admin",
            "admin_email": EMAIL, "admin_password": PASSWORD,
            "desired_subdomain": SLUG,
        })).status_code == 200
        login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                              headers={"X-Tenant-Slug": SLUG})
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        made = await ac.post("/api/communications/campaigns", json={
            "name": "Monthly fee note", "channel": "email", "category": "fees",
            "audience": "parents", "message_text": "Fees are due"}, headers=h)
        assert made.status_code in (200, 201), made.text
        cid = made.json()["id"]

        before = (await ac.get("/api/communications/campaigns", headers=h)).json()
        row = next(c for c in before if c["id"] == cid)
        assert row["send_at"] is None
        assert row["repeat"] == "none"

        soon = (datetime.now(timezone.utc) + timedelta(days=2)).replace(microsecond=0)
        queued = await ac.put(f"/api/communications/campaigns/{cid}/schedule",
                              json={"send_at": soon.isoformat(), "repeat": "monthly"},
                              headers=h)
        assert queued.status_code == 200, queued.text

        after = (await ac.get("/api/communications/campaigns", headers=h)).json()
        row = next(c for c in after if c["id"] == cid)
        assert row["send_at"] is not None
        assert datetime.fromisoformat(row["send_at"]).date() == soon.date()
        assert row["repeat"] == "monthly"
        assert row["run_count"] == 0
        assert row["last_run_at"] is None
