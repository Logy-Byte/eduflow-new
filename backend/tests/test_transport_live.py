"""Transport live: a tracker posts fixes with its token, staff post by hand, and boarding
is marked by staff now and by a gate reader later."""
from datetime import date

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.models.models import ActivityLog
from app.seed import ensure_default_plans

SLUG = "buslive"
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
        "school_name": "Bus School", "admin_name": "Bus Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}

    route = await ac.post("/api/transport/routes", json={"name": "North Run"}, headers=h)
    assert route.status_code == 200, route.text
    route_id = route.json()["id"]
    stop = await ac.post(f"/api/transport/routes/{route_id}/stops",
                         json={"name": "Market Gate", "sequence": 1}, headers=h)
    assert stop.status_code == 200, stop.text
    vehicle = await ac.post("/api/transport/vehicles",
                            json={"registration": "TS09AB1234", "route_id": route_id}, headers=h)
    assert vehicle.status_code == 200, vehicle.text
    child = await ac.post("/api/students", json={
        "full_name": "Rider One", "email": f"rider@{SLUG}.example.com",
        "password": "another-long-pass"}, headers=h)
    assert child.status_code == 200, child.text
    student_id = child.json()["id"]
    assigned = await ac.post("/api/transport/assignments", json={
        "student_id": student_id, "route_id": route_id,
        "stop_id": stop.json()["id"], "vehicle_id": vehicle.json()["id"]}, headers=h)
    assert assigned.status_code == 200, assigned.text
    return h, route_id, vehicle.json()["id"], student_id


@pytest.mark.asyncio
async def test_a_tracker_posts_fixes_with_its_own_token_and_the_map_reads_them():
    async with _client() as ac:
        h, route_id, vehicle_id, _ = await _setup(ac)

        # Nothing has reported yet: the map says so plainly.
        empty = (await ac.get("/api/transport/live", headers=h)).json()
        assert empty["vehicles"][0]["position"] is None
        assert "No bus has reported" in empty["message"]
        assert (await ac.get(f"/api/transport/vehicles/{vehicle_id}/position",
                             headers=h)).status_code == 404

        made = await ac.post("/api/transport/devices", json={
            "label": "Bus 1 tracker", "vehicle_id": vehicle_id, "kind": "tracker"}, headers=h)
        assert made.status_code == 201, made.text
        token = made.json()["token"]
        assert token.startswith("eft_")

        listed = (await ac.get("/api/transport/devices", headers=h)).json()
        assert "token" not in listed[0] and listed[0]["token_hint"] == token[-4:]

        # No token, a wrong token, and a right token.
        body = {"vehicle_id": vehicle_id, "latitude": 17.44, "longitude": 78.35, "speed_kph": 32}
        assert (await ac.post("/api/transport/positions", json=body)).status_code == 401
        assert (await ac.post("/api/transport/positions", json=body,
                              headers={"X-Transport-Token": "eft_wrong"})).status_code == 401
        posted = await ac.post("/api/transport/positions", json=body,
                               headers={"X-Transport-Token": token})
        assert posted.status_code == 200, posted.text

        last = (await ac.get(f"/api/transport/vehicles/{vehicle_id}/position", headers=h)).json()
        assert last["latitude"] == 17.44 and last["source"] == "tracker"
        assert last["stale"] is False

        live = (await ac.get("/api/transport/live", headers=h)).json()
        assert live["vehicles"][0]["position"]["longitude"] == 78.35
        # The board names the run, so a reader does not need a second list.
        assert live["vehicles"][0]["route_name"] == "North Run"

        # Staff can post a fix by hand while no tracker is fitted.
        manual = await ac.post("/api/transport/positions/manual", json={
            "vehicle_id": vehicle_id, "latitude": 17.45, "longitude": 78.36}, headers=h)
        assert manual.status_code == 200, manual.text
        after = (await ac.get(f"/api/transport/vehicles/{vehicle_id}/position", headers=h)).json()
        assert after["source"] == "staff" and after["latitude"] == 17.45


@pytest.mark.asyncio
async def test_staff_mark_boarding_and_the_trip_sheet_says_who_is_accounted_for():
    async with _client() as ac:
        h, route_id, vehicle_id, student_id = await _setup(ac)

        sheet = (await ac.get(f"/api/transport/routes/{route_id}/trip", headers=h)).json()
        assert sheet["counts"]["unmarked"] == 1
        assert sheet["riders"][0]["student_name"] == "Rider One"

        marked = await ac.post("/api/transport/boarding", json={
            "direction": "pickup", "vehicle_id": vehicle_id,
            "entries": [{"student_id": student_id, "status": "boarded"}]}, headers=h)
        assert marked.status_code == 200, marked.text

        sheet = (await ac.get(f"/api/transport/routes/{route_id}/trip?direction=pickup",
                             headers=h)).json()
        assert sheet["counts"]["boarded"] == 1 and sheet["riders"][0]["source"] == "staff"

        # Marking again the same trip replaces the status rather than adding a row.
        again = await ac.post("/api/transport/boarding", json={
            "direction": "pickup",
            "entries": [{"student_id": student_id, "status": "absent"}]}, headers=h)
        assert again.status_code == 200
        sheet = (await ac.get(f"/api/transport/routes/{route_id}/trip?direction=pickup",
                             headers=h)).json()
        assert sheet["counts"]["absent"] == 1 and sheet["counts"]["boarded"] == 0

        # A reader can post a scan later; until one is registered the route says so.
        assert (await ac.post("/api/transport/boarding/beacon", json={
            "student_id": student_id, "direction": "pickup"})).status_code == 401
        reader = await ac.post("/api/transport/devices", json={
            "label": "Gate reader", "vehicle_id": vehicle_id, "kind": "gate_reader"}, headers=h)
        assert reader.status_code == 201
        scan = await ac.post("/api/transport/boarding/beacon", json={
            "student_id": student_id, "direction": "pickup"},
            headers={"X-Transport-Token": reader.json()["token"]})
        assert scan.status_code == 200, scan.text
        assert scan.json()["status"] == "boarded"
        sheet = (await ac.get(f"/api/transport/routes/{route_id}/trip?direction=pickup",
                             headers=h)).json()
        assert sheet["riders"][0]["source"] == "reader"

        async with AsyncSessionLocal() as db:
            actions = (await db.execute(select(ActivityLog.action))).scalars().all()
        assert "transport.device_created" in actions
        assert "transport.boarding_marked" in actions


@pytest.mark.asyncio
async def test_boarding_refuses_a_student_who_is_not_on_a_route():
    async with _client() as ac:
        h, route_id, _, _ = await _setup(ac)
        other = await ac.post("/api/students", json={
            "full_name": "No Bus", "email": f"nobus@{SLUG}.example.com",
            "password": "another-long-pass"}, headers=h)
        r = await ac.post("/api/transport/boarding", json={
            "direction": "pickup",
            "entries": [{"student_id": other.json()["id"], "status": "boarded"}]}, headers=h)
        assert r.status_code == 422
        assert "not on a route" in r.json()["detail"]
        assert (await ac.post("/api/transport/boarding", json={
            "direction": "pickup", "entries": []}, headers=h)).status_code == 422
