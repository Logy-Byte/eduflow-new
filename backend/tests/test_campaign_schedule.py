"""Scheduled and recurring campaigns: queue it, dispatch what is due, repeat safely."""
import pytest
import pytest_asyncio
from datetime import datetime, timedelta, timezone
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "camp"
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


async def _make_due(campaign_id):
    """Move a campaign's send_at into the past. The API refuses this by design, so a test
    that needs something already due writes the clock directly."""
    from app.core.db import AsyncSessionLocal
    from app.models import CommunicationCampaign
    from sqlalchemy import select

    async with AsyncSessionLocal() as db:
        row = (await db.execute(
            select(CommunicationCampaign).where(CommunicationCampaign.id == campaign_id)
        )).scalar_one()
        row.send_at = datetime.now(timezone.utc) - timedelta(minutes=1)
        await db.commit()


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Campaign School", "admin_name": "Camp Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    made = await ac.post("/api/communications/campaigns", json={
        "name": "Fee reminder blast", "channel": "email", "category": "fees",
        "audience": "parents", "message_text": "Fees are due"}, headers=h)
    assert made.status_code in (200, 201), made.text
    return h, made.json()["id"]


@pytest.mark.asyncio
async def test_a_campaign_is_queued_and_a_repeat_moves_to_the_next_date():
    async with _client() as ac:
        h, cid = await _setup(ac)

        # A date in the past is refused.
        past = (datetime.now(timezone.utc) - timedelta(hours=2)).isoformat()
        assert (await ac.put(f"/api/communications/campaigns/{cid}/schedule",
                             json={"send_at": past, "repeat": "none"}, headers=h)).status_code == 422
        assert (await ac.put(f"/api/communications/campaigns/{cid}/schedule",
                             json={"send_at": datetime.now(timezone.utc).isoformat(),
                                   "repeat": "yearly"}, headers=h)).status_code == 422

        soon = (datetime.now(timezone.utc) + timedelta(minutes=1)).isoformat()
        queued = await ac.put(f"/api/communications/campaigns/{cid}/schedule",
                              json={"send_at": soon, "repeat": "monthly"}, headers=h)
        assert queued.status_code == 200, queued.text
        assert queued.json()["repeat"] == "monthly"

        # Nothing is due yet.
        assert (await ac.get("/api/communications/campaigns/due", headers=h)).json() == []
        assert (await ac.post("/api/communications/campaigns/dispatch-due", headers=h)).json()["dispatched"] == 0

        # Bring the date forward so it is due, then dispatch. The API refuses a past
        # send_at by design, so the clock is moved in the database instead.
        await _make_due(cid)
        due = (await ac.get("/api/communications/campaigns/due", headers=h)).json()
        assert [d["id"] for d in due] == [cid]

        first = await ac.post("/api/communications/campaigns/dispatch-due", headers=h)
        assert first.json()["dispatched"] == 1

        # A repeating campaign is now scheduled a month on, so it is no longer due.
        assert (await ac.get("/api/communications/campaigns/due", headers=h)).json() == []
        assert (await ac.post("/api/communications/campaigns/dispatch-due", headers=h)).json()["dispatched"] == 0

        listed = (await ac.get("/api/communications/campaigns", headers=h)).json()
        row = next(c for c in (listed if isinstance(listed, list) else listed.get("campaigns", []))
                   if c["id"] == cid)
        assert row["status"] == "active"

        audit = (await ac.get("/api/reports/audit-trail?action=campaign", headers=h)).json()
        actions = {a["action"] for a in audit}
        assert any("scheduled" in a for a in actions) and any("dispatched" in a for a in actions)


@pytest.mark.asyncio
async def test_a_one_off_completes_and_clearing_the_schedule_unschedules_it():
    async with _client() as ac:
        h, cid = await _setup(ac)
        soon = (datetime.now(timezone.utc) + timedelta(minutes=5)).isoformat()
        await ac.put(f"/api/communications/campaigns/{cid}/schedule",
                     json={"send_at": soon, "repeat": "none"}, headers=h)
        await _make_due(cid)
        assert (await ac.post("/api/communications/campaigns/dispatch-due", headers=h)).json()["dispatched"] == 1

        listed = (await ac.get("/api/communications/campaigns", headers=h)).json()
        rows = listed if isinstance(listed, list) else listed.get("campaigns", [])
        row = next(c for c in rows if c["id"] == cid)
        assert row["status"] == "completed"

        # Clearing the schedule takes a campaign out of the queue.
        soon = (datetime.now(timezone.utc) + timedelta(hours=1)).isoformat()
        await ac.put(f"/api/communications/campaigns/{cid}/schedule",
                     json={"send_at": soon, "repeat": "daily"}, headers=h)
        cleared = await ac.put(f"/api/communications/campaigns/{cid}/schedule",
                               json={"send_at": None, "repeat": "none"}, headers=h)
        assert cleared.status_code == 200
        assert cleared.json()["send_at"] is None and cleared.json()["repeat"] == "none"
