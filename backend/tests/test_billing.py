"""Subscription billing: the catalogue reads, the checkout refuses plainly while the switch
is off, and a signed payment activates the plan. No gateway is contacted in these tests."""
import hashlib
import hmac

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.models.models import ActivityLog, InstitutionSettings, Organization
from app.seed import ensure_default_plans

SLUG = "billing"
EMAIL = f"admin@{SLUG}.example.com"
PASSWORD = "a-long-enough-pass"
SECRET = "test-secret-value"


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


async def _school(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Billing School", "admin_name": "Bill Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


async def _priced_plan(ac):
    plans = (await ac.get("/api/billing/plans")).json()
    assert plans, "the catalogue is empty"
    for plan in plans:
        if plan["monthly_price"] and plan["monthly_price"] > 0:
            return plan
    pytest.fail(f"no plan carries a monthly price: {plans}")


async def _switch_on():
    """Turns the school's payments switch on with test keys, as an administrator would."""
    async with AsyncSessionLocal() as db:
        org = (await db.execute(
            select(Organization).where(Organization.slug == SLUG))).scalar_one()
        row = (await db.execute(
            select(InstitutionSettings).where(
                InstitutionSettings.organization_id == org.id))).scalar_one_or_none()
        if row is None:
            row = InstitutionSettings(organization_id=org.id)
            db.add(row)
        row.payments_enabled = True
        row.razorpay_key_id = "rzp_test_abc123"
        row.razorpay_key_secret = SECRET
        await db.commit()


@pytest.mark.asyncio
async def test_the_catalogue_reads_and_the_checkout_says_it_is_off():
    async with _client() as ac:
        h = await _school(ac)

        plan = await _priced_plan(ac)
        assert {"slug", "name", "monthly_price", "annual_price"} <= set(plan.keys())

        current = (await ac.get("/api/billing/current", headers=h)).json()
        assert current["payments"]["enabled"] is False
        assert "switched off" in current["payments"]["message"]

        checkout = await ac.post("/api/billing/checkout", json={
            "plan_slug": plan["slug"], "cycle": "monthly"}, headers=h)
        assert checkout.status_code == 503, checkout.text
        assert "switched off" in checkout.json()["detail"]

        assert (await ac.post("/api/billing/checkout", json={
            "plan_slug": "no-such-plan", "cycle": "monthly"}, headers=h)).status_code == 404
        assert (await ac.post("/api/billing/checkout", json={
            "plan_slug": plan["slug"], "cycle": "weekly"}, headers=h)).status_code == 422

        # The catalogue is public, the school's own subscription is not.
        assert (await ac.get("/api/billing/current")).status_code == 401


@pytest.mark.asyncio
async def test_a_signed_payment_activates_the_plan_and_a_wrong_signature_does_not():
    async with _client() as ac:
        h = await _school(ac)
        plan = await _priced_plan(ac)
        await _switch_on()

        order_id, payment_id = "order_test_1", "pay_test_1"
        good = hmac.new(SECRET.encode(), f"{order_id}|{payment_id}".encode(),
                        hashlib.sha256).hexdigest()

        wrong = await ac.post("/api/billing/confirm", json={
            "razorpay_order_id": order_id, "razorpay_payment_id": payment_id,
            "razorpay_signature": "0" * 64, "plan_slug": plan["slug"]}, headers=h)
        assert wrong.status_code == 422, wrong.text

        # A refused signature changes nothing: whatever plan the school was on, it is
        # still on, and no payment made it active.
        before = (await ac.get("/api/billing/current", headers=h)).json()
        assert (before["plan"] or {}).get("slug") == "starter"
        assert before["subscription_status"] != "active"

        ok = await ac.post("/api/billing/confirm", json={
            "razorpay_order_id": order_id, "razorpay_payment_id": payment_id,
            "razorpay_signature": good, "plan_slug": plan["slug"], "cycle": "monthly"}, headers=h)
        assert ok.status_code == 200, ok.text
        assert ok.json()["subscription_status"] == "active"

        current = (await ac.get("/api/billing/current", headers=h)).json()
        assert current["plan"]["slug"] == plan["slug"]
        assert current["subscription_status"] == "active"
        assert current["payments"]["enabled"] is True

        async with AsyncSessionLocal() as db:
            actions = (await db.execute(
                select(ActivityLog.action))).scalars().all()
            assert "billing.plan_activated" in actions
