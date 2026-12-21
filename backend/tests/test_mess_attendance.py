"""Mess meal attendance: staff mark the meal by hand, and a counter reader can post the
same rows later with its own token."""
from datetime import date

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.models.models import ActivityLog
from app.seed import ensure_default_plans

SLUG = "messmeal"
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
        "school_name": "Mess School", "admin_name": "Mess Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}

    plan = await ac.post("/api/hostel/mess-plans", json={
        "name": "Full board", "monthly_amount": 3500, "meals": "breakfast, lunch, dinner"},
        headers=h)
    assert plan.status_code == 200, plan.text
    plan_id = plan.json()["id"]
    child = await ac.post("/api/students", json={
        "full_name": "Boarder One", "email": f"boarder@{SLUG}.example.com",
        "password": "another-long-pass"}, headers=h)
    assert child.status_code == 200, child.text
    student_id = child.json()["id"]
    sub = await ac.post("/api/hostel/mess-plans/subscribe", json={
        "plan_id": plan_id, "student_id": student_id}, headers=h)
    assert sub.status_code == 200, sub.text
    return h, plan_id, student_id


@pytest.mark.asyncio
async def test_staff_mark_a_meal_and_the_sheet_counts_it():
    async with _client() as ac:
        h, plan_id, student_id = await _setup(ac)

        sheet = (await ac.get(f"/api/hostel/mess-attendance?plan_id={plan_id}&meal=lunch",
                              headers=h)).json()
        assert sheet["counts"]["unmarked"] == 1
        assert sheet["students"][0]["student_name"] == "Boarder One"

        marked = await ac.post("/api/hostel/mess-attendance", json={
            "plan_id": plan_id, "meal": "lunch",
            "entries": [{"student_id": student_id, "status": "served"}]}, headers=h)
        assert marked.status_code == 200, marked.text

        sheet = (await ac.get(f"/api/hostel/mess-attendance?plan_id={plan_id}&meal=lunch",
                              headers=h)).json()
        assert sheet["counts"]["served"] == 1 and sheet["students"][0]["source"] == "staff"

        # A correction replaces the status instead of adding a second row.
        await ac.post("/api/hostel/mess-attendance", json={
            "plan_id": plan_id, "meal": "lunch",
            "entries": [{"student_id": student_id, "status": "absent"}]}, headers=h)
        sheet = (await ac.get(f"/api/hostel/mess-attendance?plan_id={plan_id}&meal=lunch",
                              headers=h)).json()
        assert sheet["counts"]["absent"] == 1 and sheet["counts"]["served"] == 0

        # Breakfast is a separate meal, so it is still unmarked.
        breakfast = (await ac.get(f"/api/hostel/mess-attendance?plan_id={plan_id}&meal=breakfast",
                                  headers=h)).json()
        assert breakfast["counts"]["unmarked"] == 1

        assert (await ac.post("/api/hostel/mess-attendance", json={
            "plan_id": plan_id, "meal": "lunch", "entries": []}, headers=h)).status_code == 422
        assert (await ac.post("/api/hostel/mess-attendance", json={
            "plan_id": 9999, "meal": "lunch",
            "entries": [{"student_id": student_id, "status": "served"}]},
            headers=h)).status_code == 404

        async with AsyncSessionLocal() as db:
            actions = (await db.execute(select(ActivityLog.action))).scalars().all()
        assert "hostel.mess_meal_marked" in actions


@pytest.mark.asyncio
async def test_a_reader_posts_a_scan_with_its_token_and_nothing_works_without_one():
    async with _client() as ac:
        h, plan_id, student_id = await _setup(ac)

        # No reader registered: the route says what is missing.
        assert (await ac.post("/api/hostel/mess-attendance/reader", json={
            "student_id": student_id, "meal": "lunch"})).status_code == 401
        assert (await ac.get(f"/api/hostel/mess-plans/{plan_id}/readers", headers=h)).json() == []

        made = await ac.post(f"/api/hostel/mess-plans/{plan_id}/readers",
                             json={"label": "Counter reader"}, headers=h)
        assert made.status_code == 201, made.text
        token = made.json()["token"]
        assert token.startswith("efm_")
        listed = (await ac.get(f"/api/hostel/mess-plans/{plan_id}/readers", headers=h)).json()
        assert "token" not in listed[0] and listed[0]["token_hint"] == token[-4:]

        assert (await ac.post("/api/hostel/mess-attendance/reader",
                              json={"student_id": student_id, "meal": "dinner"},
                              headers={"X-Mess-Token": "efm_wrong"})).status_code == 401

        scan = await ac.post("/api/hostel/mess-attendance/reader",
                             json={"student_id": student_id, "meal": "dinner"},
                             headers={"X-Mess-Token": token})
        assert scan.status_code == 200, scan.text
        assert scan.json()["status"] == "served"

        sheet = (await ac.get(f"/api/hostel/mess-attendance?plan_id={plan_id}&meal=dinner",
                              headers=h)).json()
        assert sheet["students"][0]["source"] == "reader"
