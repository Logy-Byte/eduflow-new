"""Guarded deletes: a route, a bus, a tracker, a mess plan and a reader can be removed, but
never while something still depends on them."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "delguard"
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
        "school_name": "Delete School", "admin_name": "Del Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_a_route_bus_and_tracker_can_be_removed_once_nothing_uses_them():
    async with _client() as ac:
        h = await _setup(ac)
        route = (await ac.post("/api/transport/routes", json={"name": "South Run"}, headers=h)).json()
        rid = route["id"]
        stop = (await ac.post(f"/api/transport/routes/{rid}/stops",
                              json={"name": "Gate", "sequence": 1}, headers=h)).json()
        bus = (await ac.post("/api/transport/vehicles",
                             json={"registration": "TS00ZZ0001", "route_id": rid}, headers=h)).json()
        device = (await ac.post("/api/transport/devices",
                                json={"label": "Tracker", "vehicle_id": bus["id"],
                                      "kind": "tracker"}, headers=h)).json()

        # A bus is on the route, so the route stays.
        busy = await ac.delete(f"/api/transport/routes/{rid}", headers=h)
        assert busy.status_code == 409 and "bus" in busy.json()["detail"]

        # The tracker goes first, and its token stops working.
        assert (await ac.delete(f"/api/transport/devices/{device['id']}", headers=h)).status_code == 200
        assert (await ac.post("/api/transport/positions", json={
            "vehicle_id": bus["id"], "latitude": 1.0, "longitude": 1.0},
            headers={"X-Transport-Token": device["token"]})).status_code == 401

        # Then the bus, which takes its fixes with it.
        gone_bus = await ac.delete(f"/api/transport/vehicles/{bus['id']}", headers=h)
        assert gone_bus.status_code == 200, gone_bus.text
        assert gone_bus.json()["positions_removed"] == 0
        assert (await ac.get(f"/api/transport/vehicles/{bus['id']}/position", headers=h)).status_code == 404

        # And the route, with its stop.
        gone_route = await ac.delete(f"/api/transport/routes/{rid}", headers=h)
        assert gone_route.status_code == 200, gone_route.text
        assert gone_route.json()["stops_removed"] == 1
        assert (await ac.get(f"/api/transport/routes/{rid}", headers=h)).status_code == 404
        assert (await ac.delete(f"/api/transport/routes/{rid}", headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_a_route_with_a_rider_is_refused():
    async with _client() as ac:
        h = await _setup(ac)
        rid = (await ac.post("/api/transport/routes", json={"name": "East Run"}, headers=h)).json()["id"]
        child = (await ac.post("/api/students", json={
            "full_name": "Rider Two", "email": f"rider2@{SLUG}.example.com",
            "password": "another-long-pass"}, headers=h)).json()
        assert (await ac.post("/api/transport/assignments", json={
            "student_id": child["id"], "route_id": rid}, headers=h)).status_code == 200
        refused = await ac.delete(f"/api/transport/routes/{rid}", headers=h)
        assert refused.status_code == 409 and "ride this route" in refused.json()["detail"]


@pytest.mark.asyncio
async def test_a_mess_plan_and_its_reader_can_be_removed_but_not_with_a_boarder_on_it():
    async with _client() as ac:
        h = await _setup(ac)
        plan = (await ac.post("/api/hostel/mess-plans", json={
            "name": "Day board", "monthly_amount": 2500, "meals": "lunch"}, headers=h)).json()
        pid = plan["id"]
        reader = (await ac.post(f"/api/hostel/mess-plans/{pid}/readers",
                                json={"label": "Counter"}, headers=h)).json()
        assert (await ac.delete(f"/api/hostel/mess-plans/{pid}/readers/{reader['id']}",
                                headers=h)).status_code == 200
        assert (await ac.get(f"/api/hostel/mess-plans/{pid}/readers", headers=h)).json() == []

        child = (await ac.post("/api/students", json={
            "full_name": "Boarder Two", "email": f"boarder2@{SLUG}.example.com",
            "password": "another-long-pass"}, headers=h)).json()
        assert (await ac.post("/api/hostel/mess-plans/subscribe", json={
            "plan_id": pid, "student_id": child["id"]}, headers=h)).status_code == 200
        refused = await ac.delete(f"/api/hostel/mess-plans/{pid}", headers=h)
        assert refused.status_code == 409 and "boarder" in refused.json()["detail"]

        # With the boarder moved off, the plan goes.
        await ac.post("/api/hostel/mess-plans/subscribe", json={
            "plan_id": pid, "student_id": child["id"]}, headers=h)
        plan2 = (await ac.post("/api/hostel/mess-plans", json={
            "name": "Empty plan", "monthly_amount": 0, "meals": "dinner"}, headers=h)).json()
        assert (await ac.delete(f"/api/hostel/mess-plans/{plan2['id']}", headers=h)).status_code == 200
