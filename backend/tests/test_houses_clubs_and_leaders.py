"""Class leader per section, houses and clubs, and the natural class order."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "houseflow"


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
        "school_name": "House Flow School", "admin_name": "House Admin",
        "admin_email": "admin@houseflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@houseflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 4", "section": "A"}, headers=h)).json()["id"]
    ids = []
    for name, email in (("Leader One", "one@houseflow.example.com"), ("Leader Two", "two@houseflow.example.com")):
        r = await ac.post("/api/students", json={
            "full_name": name, "email": email, "class_id": cid,
            "password": "another-long-pass"}, headers=h)
        ids.append(r.json()["id"])
    return h, cid, ids


@pytest.mark.asyncio
async def test_only_one_class_leader_per_section():
    async with _client() as ac:
        h, cid, (first, second) = await _setup(ac)
        r1 = await ac.post(f"/api/students/{first}/class-leader", json={"is_leader": True}, headers=h)
        assert r1.status_code == 200, r1.text
        assert r1.json()["is_class_leader"] is True and r1.json()["replaced"] == []

        r2 = await ac.post(f"/api/students/{second}/class-leader", json={"is_leader": True}, headers=h)
        assert r2.status_code == 200, r2.text
        assert r2.json()["replaced"] == [first]

        listed = {s["id"]: s for s in (await ac.get("/api/students", headers=h)).json()}
        assert listed[second]["is_class_leader"] is True
        assert listed[first]["is_class_leader"] is False

        cleared = await ac.post(f"/api/students/{second}/class-leader", json={"is_leader": False}, headers=h)
        assert cleared.status_code == 200 and cleared.json()["is_class_leader"] is False
        assert (await ac.post("/api/students/999999/class-leader", json={"is_leader": True}, headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_house_has_an_in_charge_and_members():
    async with _client() as ac:
        h, cid, (first, second) = await _setup(ac)
        me = (await ac.get("/api/auth/me", headers=h)).json()
        house = await ac.post("/api/houses", json={
            "name": "Ruby House", "colour": "red", "in_charge_user_id": me["id"]}, headers=h)
        assert house.status_code == 200, house.text
        hid = house.json()["id"]
        assert house.json()["in_charge_user_id"] == me["id"]

        add = await ac.post(f"/api/houses/{hid}/members", json={"student_id": first}, headers=h)
        assert add.status_code == 200 and add.json()["already_member"] is False
        again = await ac.post(f"/api/houses/{hid}/members", json={"student_id": first}, headers=h)
        assert again.json()["already_member"] is True

        detail = (await ac.get(f"/api/houses/{hid}", headers=h)).json()
        assert [m["student_id"] for m in detail["members"]] == [first]
        listed = (await ac.get("/api/houses", headers=h)).json()
        assert listed[0]["member_count"] == 1 and listed[0]["in_charge_name"]

        removed = await ac.delete(f"/api/houses/{hid}/members/{first}", headers=h)
        assert removed.status_code == 200
        assert (await ac.delete(f"/api/houses/{hid}/members/{first}", headers=h)).status_code == 404
        assert (await ac.post("/api/houses", json={
            "name": "Ghost House", "in_charge_user_id": 999999}, headers=h)).status_code == 422


@pytest.mark.asyncio
async def test_club_members_and_roles():
    async with _client() as ac:
        h, cid, (first, second) = await _setup(ac)
        club = await ac.post("/api/clubs", json={
            "name": "Robotics Club", "description": "Builds things"}, headers=h)
        assert club.status_code == 200, club.text
        cid2 = club.json()["id"]
        a = await ac.post(f"/api/clubs/{cid2}/members", json={
            "student_id": first, "role": "captain"}, headers=h)
        assert a.status_code == 200 and a.json()["role"] == "captain"
        b = await ac.post(f"/api/clubs/{cid2}/members", json={"student_id": second}, headers=h)
        assert b.json()["role"] == "member"
        assert (await ac.post(f"/api/clubs/{cid2}/members", json={
            "student_id": second, "role": "treasurer"}, headers=h)).status_code == 422
        detail = (await ac.get(f"/api/clubs/{cid2}", headers=h)).json()
        assert len(detail["members"]) == 2
        assert (await ac.get("/api/clubs", headers=h)).json()[0]["member_count"] == 2


@pytest.mark.asyncio
async def test_class_list_is_in_natural_order():
    async with _client() as ac:
        h, cid, _ = await _setup(ac)
        for name in ("Grade 10", "Grade 2", "Nursery", "Grade 1", "UKG"):
            assert (await ac.post("/api/classes", json={"name": name, "section": "A"}, headers=h)).status_code == 200
        names = [c["name"] for c in (await ac.get("/api/classes", headers=h)).json()]
        assert names == ["Nursery", "UKG", "Grade 1", "Grade 2", "Grade 4", "Grade 10"]
