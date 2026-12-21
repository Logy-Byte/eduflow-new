"""API keys for a school's own integrations, and the webhook a payment fires."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "apikeyschool"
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
        "school_name": "API Key School", "admin_name": "Key Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 3", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Key Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    inv = (await ac.post("/api/fees/invoices", json={
        "student_id": sid, "title": "Term 1", "total_amount": 500,
        "due_date": "2030-05-31"}, headers=h)).json()
    return h, cid, sid, inv


@pytest.mark.asyncio
async def test_an_api_key_acts_as_its_creator_and_stops_when_revoked():
    async with _client() as ac:
        h, cid, sid, inv = await _setup(ac)

        made = await ac.post("/api/api-keys", json={"name": "Report robot"}, headers=h)
        assert made.status_code == 200, made.text
        raw = made.json()["api_key"]
        key_id = made.json()["id"]
        assert raw.startswith("ef_live_")

        # The list never returns the key itself.
        listed = (await ac.get("/api/api-keys", headers=h)).json()
        assert [r["name"] for r in listed] == ["Report robot"]
        assert "api_key" not in listed[0] and raw not in str(listed)

        # The key works as the creator's session, on the routes that person can use.
        as_key = {"X-API-Key": raw, "X-Tenant-Slug": SLUG}
        assert (await ac.get("/api/students", headers=as_key)).status_code == 200
        assert (await ac.get("/api/fees/payments", headers=as_key)).status_code == 200
        assert (await ac.get("/api/students", headers={"X-API-Key": "ef_live_wrong",
                                                       "X-Tenant-Slug": SLUG})).status_code == 401

        assert (await ac.delete(f"/api/api-keys/{key_id}", headers=h)).status_code == 200
        assert (await ac.get("/api/students", headers=as_key)).status_code == 401

        audit = (await ac.get("/api/reports/audit-trail?action=api_key", headers=h)).json()
        actions = {row["action"] for row in audit}
        assert any("created" in a for a in actions) and any("revoked" in a for a in actions)


@pytest.mark.asyncio
async def test_a_webhook_is_created_with_a_secret_and_unknown_events_are_refused():
    async with _client() as ac:
        h, cid, sid, inv = await _setup(ac)

        bad = await ac.post("/api/webhooks", json={"url": "https://example.com/hook",
                                                   "events": ["fees.payment"]}, headers=h)
        assert bad.status_code == 422
        assert (await ac.post("/api/webhooks", json={"url": "example.com/hook",
                                                     "events": []}, headers=h)).status_code == 422

        made = await ac.post("/api/webhooks", json={
            "url": "https://example.com/eduflow", "events": ["fees.payment_recorded"]}, headers=h)
        assert made.status_code == 200, made.text
        assert made.json()["secret"]
        hook_id = made.json()["id"]

        listed = (await ac.get("/api/webhooks", headers=h)).json()
        assert listed[0]["events"] == ["fees.payment_recorded"]
        assert "secret" not in listed[0]

        # A dead endpoint is reported, not raised: the test call comes back with its error.
        tested = await ac.post(f"/api/webhooks/{hook_id}/test", headers=h)
        assert tested.status_code == 200
        assert tested.json()["status"] in (None, 404, 405, 403)

        assert (await ac.delete(f"/api/webhooks/{hook_id}", headers=h)).status_code == 200
        assert (await ac.get("/api/webhooks", headers=h)).json() == []


@pytest.mark.asyncio
async def test_a_payment_still_lands_when_the_webhook_endpoint_is_dead():
    async with _client() as ac:
        h, cid, sid, inv = await _setup(ac)
        await ac.post("/api/webhooks", json={
            "url": "http://127.0.0.1:9/nothing-listens-here",
            "events": ["fees.payment_recorded"]}, headers=h)

        pay = await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 100, "payment_method": "cash"}, headers=h)
        assert pay.status_code == 200, pay.text

        # The payment is the thing that mattered; the delivery failure is recorded beside it.
        hooks = (await ac.get("/api/webhooks", headers=h)).json()
        assert hooks[0]["last_error"] is not None
        assert (await ac.get("/api/fees/payments", headers=h)).json()[0]["id"] == pay.json()["id"]
