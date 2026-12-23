"""The transport fee head: a rider's monthly fee, previewed and then billed once."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "tranfee"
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
        "school_name": "Transport Fee School", "admin_name": "Tf Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 8", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Rider Child", "email": f"rider@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    route = (await ac.post("/api/transport/routes", json={
        "name": "North Loop", "monthly_fee": 1200}, headers=h)).json()
    stop = (await ac.post(f"/api/transport/routes/{route['id']}/stops", json={
        "name": "Market Gate", "sequence": 1}, headers=h)).json()
    assert (await ac.post("/api/transport/assignments", json={
        "student_id": sid, "route_id": route["id"], "stop_id": stop["id"]}, headers=h)).status_code == 200
    return h, cid, sid, route, stop


@pytest.mark.asyncio
async def test_route_fee_is_previewed_and_billed_once():
    async with _client() as ac:
        h, cid, sid, route, stop = await _setup(ac)

        preview = await ac.get("/api/transport-billing/preview?month=2027-01", headers=h)
        assert preview.status_code == 200, preview.text
        body = preview.json()
        assert body["riders"] == 1 and body["to_bill"] == 1
        assert body["total"] == 1200
        assert body["rows"][0]["amount"] == 1200
        # The screen shows a name, not an id.
        assert body["rows"][0]["student_name"] == "Rider Child"
        assert body["rows"][0]["route_name"] == "North Loop"

        dry = await ac.post("/api/transport-billing/run", json={"month": "2027-01", "dry_run": True}, headers=h)
        assert dry.status_code == 200 and dry.json()["would_create"] == 1
        assert (await ac.get("/api/fees/invoices", headers=h)).json() == []

        run = await ac.post("/api/transport-billing/run", json={"month": "2027-01"}, headers=h)
        assert run.status_code == 200, run.text
        assert run.json()["created"] == 1 and run.json()["total"] == 1200
        assert run.json()["invoices"][0]["student_name"] == "Rider Child"

        invoices = (await ac.get("/api/fees/invoices", headers=h)).json()
        assert len(invoices) == 1
        assert invoices[0]["title"] == "Transport fee 2027-01"
        assert invoices[0]["total_amount"] == 1200
        assert invoices[0]["due_date"] == "2027-01-31"

        # Running it again bills nobody twice.
        again = await ac.post("/api/transport-billing/run", json={"month": "2027-01"}, headers=h)
        assert again.json()["created"] == 0
        assert len((await ac.get("/api/fees/invoices", headers=h)).json()) == 1

        after = (await ac.get("/api/transport-billing/preview?month=2027-01", headers=h)).json()
        assert after["already_billed"] == 1 and after["to_bill"] == 0

        audit = (await ac.get("/api/reports/audit-trail?action=transport_billed", headers=h)).json()
        # Newest first: the second run billed nobody, so look for the run that did.
        assert audit and any(row["details"]["invoices"] == 1 for row in audit)


@pytest.mark.asyncio
async def test_a_stop_fee_overrides_the_route_and_a_zero_fee_is_not_billed():
    async with _client() as ac:
        h, cid, sid, route, stop = await _setup(ac)

        # A stop with its own fee overrides the route's.
        second = await ac.post(f"/api/transport/routes/{route['id']}/stops", json={
            "name": "Hill View", "sequence": 2, "monthly_fee": 1500}, headers=h)
        assert second.json()["monthly_fee"] == 1500

        sid2 = (await ac.post("/api/students", json={
            "full_name": "Hill Child", "email": f"hill@{SLUG}.example.com", "class_id": cid,
            "password": "another-long-pass"}, headers=h)).json()["id"]
        assert (await ac.post("/api/transport/assignments", json={
            "student_id": sid2, "route_id": route["id"], "stop_id": second.json()["id"]},
            headers=h)).status_code == 200

        preview = (await ac.get("/api/transport-billing/preview?month=2027-02", headers=h)).json()
        amounts = {row["student_id"]: row["amount"] for row in preview["rows"]}
        assert amounts[sid] == 1200 and amounts[sid2] == 1500
        assert preview["total"] == 2700

        # A route with no fee set bills nobody for it.
        free_route = (await ac.post("/api/transport/routes", json={"name": "Walkers"}, headers=h)).json()
        assert (await ac.post("/api/transport/assignments", json={
            "student_id": sid, "route_id": free_route["id"]}, headers=h)).status_code == 200
        zero = (await ac.get("/api/transport-billing/preview?month=2027-03", headers=h)).json()
        assert zero["zero_fee"] >= 1
        # The walker owes nothing; the child still on the paid stop owes 1500.
        walker = [row for row in zero["rows"] if row["student_id"] == sid][0]
        assert walker["amount"] == 0 and walker["will_bill"] is False
        assert zero["total"] == 1500
        march = (await ac.post("/api/transport-billing/run", json={"month": "2027-03"}, headers=h)).json()
        # Only the child on the paid stop is billed; the walker is left alone.
        assert march["created"] == 1 and march["total"] == 1500
        assert march["invoices"][0]["student_id"] == sid2

        bad = await ac.get("/api/transport-billing/preview?month=2027-13", headers=h)
        assert bad.status_code == 422
