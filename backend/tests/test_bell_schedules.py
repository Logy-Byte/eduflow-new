"""Bell schedules and the week rotation."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "bells"
EMAIL = f"admin@{SLUG}.example.com"
PASSWORD = "a-long-enough-pass"

PERIODS = [
    {"seq": 1, "label": "Period 1", "start": "09:00", "end": "09:45"},
    {"seq": 2, "label": "Period 2", "start": "09:45", "end": "10:30"},
    {"seq": 3, "label": "Break", "start": "10:30", "end": "10:50"},
    {"seq": 4, "label": "Period 3", "start": "10:50", "end": "11:35"},
]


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
        "school_name": "Bell School", "admin_name": "Bell Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_bell_schedule_and_rotation_week():
    async with _client() as ac:
        h = await _school(ac)

        made = await ac.post("/api/bells/schedules", json={
            "name": "Primary shift", "periods": PERIODS, "is_default": True}, headers=h)
        assert made.status_code == 200, made.text
        assert [p["seq"] for p in made.json()["periods"]] == [1, 2, 3, 4]

        # Periods that overlap, end before they start, or reuse a number are refused.
        assert (await ac.post("/api/bells/schedules", json={
            "name": "Overlap", "periods": [
                {"seq": 1, "start": "09:00", "end": "10:00"},
                {"seq": 2, "start": "09:30", "end": "10:30"}]}, headers=h)).status_code == 422
        assert (await ac.post("/api/bells/schedules", json={
            "name": "Backwards", "periods": [{"seq": 1, "start": "10:00", "end": "09:00"}]},
            headers=h)).status_code == 422
        assert (await ac.post("/api/bells/schedules", json={
            "name": "Twice", "periods": [
                {"seq": 1, "start": "09:00", "end": "09:45"},
                {"seq": 1, "start": "10:00", "end": "10:45"}]}, headers=h)).status_code == 422

        for_date = await ac.get("/api/bells/for-date?day=2030-01-07", headers=h)
        assert for_date.status_code == 200, for_date.text
        assert len(for_date.json()["schedule"]["periods"]) == 4
        assert for_date.json()["rotation"] is None

        rotation = await ac.post("/api/bells/rotations", json={
            "name": "Week A and B", "weeks": ["A", "B"], "starts_on": "2030-01-07",
            "is_default": True}, headers=h)
        assert rotation.status_code == 200, rotation.text

        first = (await ac.get("/api/bells/rotations/week?day=2030-01-07", headers=h)).json()
        assert first["week"] == "A" and first["week_of_cycle"] == 1
        second = (await ac.get("/api/bells/rotations/week?day=2030-01-14", headers=h)).json()
        assert second["week"] == "B"
        third = (await ac.get("/api/bells/rotations/week?day=2030-01-21", headers=h)).json()
        assert third["week"] == "A" and third["cycle_length"] == 2

        # A date before the cycle begins has no week rather than a wrong one.
        before = (await ac.get("/api/bells/rotations/week?day=2029-12-31", headers=h)).json()
        assert before["week"] is None

        assert (await ac.post("/api/bells/rotations", json={
            "name": "Dup", "weeks": ["A", "A"], "starts_on": "2030-01-07"}, headers=h)).status_code == 422

        # The date lookup now carries the rotation too.
        with_rotation = (await ac.get("/api/bells/for-date?day=2030-01-14", headers=h)).json()
        assert with_rotation["rotation"]["week"] == "B"

        # Another school has nothing.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Bell School", "admin_name": "Other Admin",
            "admin_email": "admin@bells2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "bells2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@bells2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "bells2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "bells2"}
        assert (await ac.get("/api/bells/schedules", headers=h2)).json() == []
        assert (await ac.get("/api/bells/for-date?day=2030-01-07", headers=h2)).status_code == 404


@pytest.mark.asyncio
async def test_a_rotation_can_be_deleted():
    async with _client() as ac:
        h = await _school(ac)
        made = await ac.post("/api/bells/rotations", json={
            "name": "Temp", "weeks": ["A", "B"], "starts_on": "2030-01-07"}, headers=h)
        rid = made.json()["id"]
        assert (await ac.delete(f"/api/bells/rotations/{rid}", headers=h)).status_code == 200
        assert (await ac.get("/api/bells/rotations", headers=h)).json() == []
        assert (await ac.delete(f"/api/bells/rotations/{rid}", headers=h)).status_code == 404
