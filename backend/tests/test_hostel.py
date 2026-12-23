"""Hostel: blocks, rooms and beds, out-passes and mess plans."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "hostelflow"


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
        "school_name": "Hostel Flow School", "admin_name": "Hostel Admin",
        "admin_email": "admin@hostelflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@hostelflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 9", "section": "A"}, headers=h)).json()["id"]
    ids = []
    for name, email in (("Boarder One", "one@hostelflow.example.com"), ("Boarder Two", "two@hostelflow.example.com")):
        ids.append((await ac.post("/api/students", json={
            "full_name": name, "email": email, "class_id": cid,
            "password": "another-long-pass"}, headers=h)).json()["id"])
    block = await ac.post("/api/hostel/blocks", json={
        "name": "Ganga Block", "gender": "boys"}, headers=h)
    assert block.status_code == 200, block.text
    return h, ids, block.json()["id"]


@pytest.mark.asyncio
async def test_room_creates_its_beds_and_a_bed_holds_one_student():
    async with _client() as ac:
        h, (first, second), bid = await _setup(ac)
        room = await ac.post(f"/api/hostel/blocks/{bid}/rooms", json={
            "room_number": "101", "floor": "1", "capacity": 2}, headers=h)
        assert room.status_code == 200, room.text
        assert room.json()["beds_created"] == 2

        detail = (await ac.get(f"/api/hostel/blocks/{bid}", headers=h)).json()
        beds = detail["rooms"][0]["beds"]
        assert len(beds) == 2 and all(b["status"] == "free" for b in beds)

        alloc = await ac.post(f"/api/hostel/beds/{beds[0]['id']}/allocate?student_id={first}", headers=h)
        assert alloc.status_code == 200, alloc.text
        taken = await ac.post(f"/api/hostel/beds/{beds[0]['id']}/allocate?student_id={second}", headers=h)
        assert taken.status_code == 409

        # The same student moving to the second bed frees the first.
        moved = await ac.post(f"/api/hostel/beds/{beds[1]['id']}/allocate?student_id={first}", headers=h)
        assert moved.status_code == 200 and moved.json()["moved_from"] == [beds[0]["id"]]
        after = (await ac.get(f"/api/hostel/blocks/{bid}", headers=h)).json()
        statuses = {b["bed_number"]: b["status"] for b in after["rooms"][0]["beds"]}
        assert sorted(statuses.values()) == ["free", "occupied"]

        vacate = await ac.post(f"/api/hostel/beds/{beds[1]['id']}/vacate", headers=h)
        assert vacate.status_code == 200 and vacate.json()["status"] == "free"


@pytest.mark.asyncio
async def test_out_pass_is_requested_then_approved():
    async with _client() as ac:
        h, (first, second), bid = await _setup(ac)
        bad = await ac.post("/api/hostel/out-passes", json={
            "student_id": first, "from_date": "2030-02-10", "to_date": "2030-02-01"}, headers=h)
        assert bad.status_code == 422

        req = await ac.post("/api/hostel/out-passes", json={
            "student_id": first, "from_date": "2030-02-01", "to_date": "2030-02-05",
            "reason": "Family function"}, headers=h)
        assert req.status_code == 200, req.text
        assert req.json()["status"] == "requested"
        pid = req.json()["id"]

        approved = await ac.put(f"/api/hostel/out-passes/{pid}", json={"status": "approved"}, headers=h)
        assert approved.status_code == 200 and approved.json()["status"] == "approved"
        assert (await ac.put(f"/api/hostel/out-passes/{pid}", json={"status": "maybe"}, headers=h)).status_code == 422

        listed = (await ac.get("/api/hostel/out-passes?status=approved", headers=h)).json()
        assert [r["id"] for r in listed] == [pid]


@pytest.mark.asyncio
async def test_mess_plan_and_subscription():
    async with _client() as ac:
        h, (first, second), bid = await _setup(ac)
        plan = await ac.post("/api/hostel/mess-plans", json={
            "name": "Vegetarian full board", "monthly_amount": 4500,
            "meals": "breakfast,lunch,dinner"}, headers=h)
        assert plan.status_code == 200, plan.text
        pid = plan.json()["id"]
        sub = await ac.post("/api/hostel/mess-plans/subscribe", json={
            "student_id": first, "plan_id": pid}, headers=h)
        assert sub.status_code == 200 and sub.json()["replaced"] == 0
        again = await ac.post("/api/hostel/mess-plans/subscribe", json={
            "student_id": first, "plan_id": pid}, headers=h)
        assert again.json()["replaced"] == 1
        listed = (await ac.get("/api/hostel/mess-plans", headers=h)).json()
        assert listed[0]["subscriber_count"] == 1
        assert (await ac.post("/api/hostel/mess-plans/subscribe", json={
            "student_id": first, "plan_id": 999999}, headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_a_block_and_a_room_can_be_corrected_and_the_list_shows_occupancy():
    """The screen edits in place, and needs beds_total to say how full a block is."""
    async with _client() as ac:
        h, (first, second), bid = await _setup(ac)
        room = (await ac.post(f"/api/hostel/blocks/{bid}/rooms", json={
            "room_number": "101", "floor": "1", "capacity": 3}, headers=h)).json()

        renamed = await ac.patch(f"/api/hostel/blocks/{bid}",
                                 json={"name": "Yamuna Block", "gender": "mixed"}, headers=h)
        assert renamed.status_code == 200, renamed.text
        assert renamed.json()["name"] == "Yamuna Block"

        fixed = await ac.patch(f"/api/hostel/rooms/{room['id']}",
                               json={"room_number": "201", "floor": "Second floor"}, headers=h)
        assert fixed.status_code == 200, fixed.text
        assert fixed.json()["room_number"] == "201"

        detail = (await ac.get(f"/api/hostel/blocks/{bid}", headers=h)).json()
        assert detail["name"] == "Yamuna Block"
        assert detail["rooms"][0]["room_number"] == "201"
        assert len(detail["rooms"][0]["beds"]) == 3

        bed_id = detail["rooms"][0]["beds"][0]["id"]
        assert (await ac.post(f"/api/hostel/beds/{bed_id}/allocate?student_id={first}",
                              headers=h)).status_code == 200

        listed = (await ac.get("/api/hostel/blocks", headers=h)).json()[0]
        assert listed["beds_total"] == 3 and listed["beds_occupied"] == 1
        assert listed["room_count"] == 1

        assert (await ac.patch("/api/hostel/blocks/999999",
                               json={"name": "Ghost"}, headers=h)).status_code == 404
        assert (await ac.patch("/api/hostel/rooms/999999",
                               json={"room_number": "9"}, headers=h)).status_code == 404
