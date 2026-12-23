"""Transport: routes with stops, vehicles, and who rides where."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "busflow"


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
        "school_name": "Bus Flow School", "admin_name": "Bus Admin",
        "admin_email": "admin@busflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@busflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 7", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Bus Child", "email": "child@busflow.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    route = await ac.post("/api/transport/routes", json={
        "name": "Route 4 - Kukatpally", "code": "R4",
        "start_point": "Kukatpally", "end_point": "Campus"}, headers=h)
    assert route.status_code == 200, route.text
    return h, sid, route.json()["id"]


@pytest.mark.asyncio
async def test_route_with_stops_and_a_vehicle():
    async with _client() as ac:
        h, sid, rid = await _setup(ac)
        stop = await ac.post(f"/api/transport/routes/{rid}/stops", json={
            "name": "KPHB Colony", "sequence": 1, "pickup_time": "07:15", "drop_time": "16:30"},
            headers=h)
        assert stop.status_code == 200, stop.text
        bus = await ac.post("/api/transport/vehicles", json={
            "registration": "ts09 ua 1234", "capacity": 2, "route_id": rid,
            "driver_name": "Ramesh", "driver_phone": "9990001111"}, headers=h)
        assert bus.status_code == 200, bus.text
        assert bus.json()["registration"] == "TS09 UA 1234"

        detail = (await ac.get(f"/api/transport/routes/{rid}", headers=h)).json()
        assert detail["stop_count"] == 1 and detail["vehicles"][0]["driver_name"] == "Ramesh"
        listed = (await ac.get("/api/transport/routes", headers=h)).json()
        assert listed[0]["stop_count"] == 1


@pytest.mark.asyncio
async def test_a_student_rides_one_route_and_a_full_bus_is_refused():
    async with _client() as ac:
        h, sid, rid = await _setup(ac)
        stop = (await ac.post(f"/api/transport/routes/{rid}/stops", json={
            "name": "KPHB", "sequence": 1}, headers=h)).json()
        bus = (await ac.post("/api/transport/vehicles", json={
            "registration": "TS09 AB 0001", "capacity": 1, "route_id": rid}, headers=h)).json()

        first = await ac.post("/api/transport/assignments", json={
            "student_id": sid, "route_id": rid, "stop_id": stop["id"],
            "vehicle_id": bus["id"], "direction": "both"}, headers=h)
        assert first.status_code == 200, first.text
        assert first.json()["replaced"] == 0

        # The same student moved to another stop replaces the old assignment.
        again = await ac.post("/api/transport/assignments", json={
            "student_id": sid, "route_id": rid, "stop_id": stop["id"],
            "vehicle_id": bus["id"], "direction": "pickup"}, headers=h)
        assert again.status_code == 200
        assert again.json()["replaced"] == 1
        assert len((await ac.get(f"/api/transport/assignments?student_id={sid}", headers=h)).json()) == 1

        # A second student cannot take the last seat on a one-seat bus.
        cid = (await ac.get("/api/classes", headers=h)).json()[0]["id"]
        other = (await ac.post("/api/students", json={
            "full_name": "Second Child", "email": "two@busflow.example.com", "class_id": cid,
            "password": "another-long-pass"}, headers=h)).json()["id"]
        full = await ac.post("/api/transport/assignments", json={
            "student_id": other, "route_id": rid, "vehicle_id": bus["id"]}, headers=h)
        assert full.status_code == 409
        assert "full" in full.json()["detail"]

        assert (await ac.post("/api/transport/assignments", json={
            "student_id": other, "route_id": rid, "direction": "sideways"}, headers=h)).status_code == 422
        assert (await ac.post("/api/transport/assignments", json={
            "student_id": other, "route_id": 999999}, headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_a_stop_in_use_cannot_be_removed():
    async with _client() as ac:
        h, sid, rid = await _setup(ac)
        stop = (await ac.post(f"/api/transport/routes/{rid}/stops", json={
            "name": "KPHB", "sequence": 1}, headers=h)).json()
        assert (await ac.post("/api/transport/assignments", json={
            "student_id": sid, "route_id": rid, "stop_id": stop["id"]}, headers=h)).status_code == 200
        blocked = await ac.delete(f"/api/transport/routes/{rid}/stops/{stop['id']}", headers=h)
        assert blocked.status_code == 409
        assert "Move them" in blocked.json()["detail"]


@pytest.mark.asyncio
async def test_a_route_stop_and_bus_can_be_edited():
    """The screen edits in place: rename, re-time, re-fee, re-seat."""
    async with _client() as ac:
        h, sid, rid = await _setup(ac)
        stop = (await ac.post(f"/api/transport/routes/{rid}/stops", json={
            "name": "KPHB", "sequence": 1, "pickup_time": "07:15"}, headers=h)).json()
        bus = (await ac.post("/api/transport/vehicles", json={
            "registration": "TS09 AB 0002", "capacity": 20, "route_id": rid},
            headers=h)).json()

        route = await ac.patch(f"/api/transport/routes/{rid}", json={
            "name": "Route 4 - Nizampet", "monthly_fee": 1800,
            "start_point": "Nizampet"}, headers=h)
        assert route.status_code == 200, route.text
        assert route.json()["name"] == "Route 4 - Nizampet"
        assert route.json()["monthly_fee"] == 1800

        edited_stop = await ac.patch(
            f"/api/transport/routes/{rid}/stops/{stop['id']}",
            json={"name": "Nizampet X Roads", "sequence": 2,
                  "pickup_time": "07:25", "drop_time": "16:40"}, headers=h)
        assert edited_stop.status_code == 200, edited_stop.text
        assert edited_stop.json()["sequence"] == 2

        edited_bus = await ac.patch(f"/api/transport/vehicles/{bus['id']}", json={
            "capacity": 24, "driver_name": "Suresh"}, headers=h)
        assert edited_bus.status_code == 200, edited_bus.text
        assert edited_bus.json()["capacity"] == 24

        detail = (await ac.get(f"/api/transport/routes/{rid}", headers=h)).json()
        assert detail["name"] == "Route 4 - Nizampet"
        assert detail["stops"][0]["name"] == "Nizampet X Roads"
        assert detail["stops"][0]["drop_time"] == "16:40"
        assert detail["vehicles"][0]["driver_name"] == "Suresh"

        # Nothing is invented: an unknown id is a 404, not a silent create.
        assert (await ac.patch("/api/transport/routes/999999",
                               json={"name": "Ghost"}, headers=h)).status_code == 404
        assert (await ac.patch(f"/api/transport/routes/{rid}/stops/999999",
                               json={"name": "Ghost"}, headers=h)).status_code == 404
        assert (await ac.patch("/api/transport/vehicles/999999",
                               json={"capacity": 10}, headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_rider_list_carries_the_names_a_screen_shows():
    async with _client() as ac:
        h, sid, rid = await _setup(ac)
        stop = (await ac.post(f"/api/transport/routes/{rid}/stops", json={
            "name": "KPHB 9th Phase", "sequence": 1}, headers=h)).json()
        assert (await ac.post("/api/transport/assignments", json={
            "student_id": sid, "route_id": rid, "stop_id": stop["id"],
            "direction": "drop"}, headers=h)).status_code == 200

        rows = (await ac.get("/api/transport/assignments", headers=h)).json()
        assert len(rows) == 1
        row = rows[0]
        assert row["student_name"] == "Bus Child"
        assert row["route_name"] == "Route 4 - Kukatpally"
        assert row["stop_name"] == "KPHB 9th Phase"
        assert row["direction"] == "drop"
