"""Compliance: the UDISE+ profile, its roll-ups and the exports a school files."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "compliancesch"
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


async def _school(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Compliance School", "admin_name": "Compliance Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_the_udise_profile_is_saved_partly_and_read_back():
    async with _client() as ac:
        h = await _school(ac)

        empty = (await ac.get("/api/compliance/udise/profile", headers=h)).json()
        assert empty["udise_code"] is None
        assert empty["school_name"] == "Compliance School"

        saved = await ac.put("/api/compliance/udise/profile", json={
            "udise_code": "29280100101", "state": "Tamil Nadu", "district": "Chennai",
            "block": "Ambattur", "location_type": "urban", "pin_code": "600053",
            "management_group": "private_unaided", "school_category": 3,
            "classrooms_total": 24, "classrooms_good": 20, "classrooms_minor_repair": 4,
            "toilets_boys": 6, "toilets_boys_functional": 5,
            "electricity": "yes", "library": True,
        }, headers=h)
        assert saved.status_code == 200, saved.text
        assert saved.json()["udise_code"] == "29280100101"

        # A second save of one field leaves everything else alone.
        again = await ac.put("/api/compliance/udise/profile",
                             json={"crc_name": "Ambattur CRC 2"}, headers=h)
        assert again.status_code == 200, again.text
        assert again.json()["udise_code"] == "29280100101"
        assert again.json()["crc_name"] == "Ambattur CRC 2"

        # Values the DCF does not allow are refused rather than stored.
        assert (await ac.put("/api/compliance/udise/profile",
                             json={"location_type": "suburban"}, headers=h)).status_code == 422
        assert (await ac.put("/api/compliance/udise/profile",
                             json={"school_category": 9}, headers=h)).status_code == 422
        assert (await ac.put("/api/compliance/udise/profile",
                             json={"pin_code": "6000"}, headers=h)).status_code == 422
        # Classrooms by condition must add up to the total, or the export lies.
        assert (await ac.put("/api/compliance/udise/profile", json={
            "classrooms_total": 10, "classrooms_good": 4}, headers=h)).status_code == 422
        # Functional toilets cannot exceed the seats that exist.
        assert (await ac.put("/api/compliance/udise/profile", json={
            "toilets_boys": 2, "toilets_boys_functional": 3}, headers=h)).status_code == 422


@pytest.mark.asyncio
async def test_rollups_count_the_schools_own_records():
    async with _client() as ac:
        h = await _school(ac)

        made = await ac.post("/api/classes", json={
            "name": "Class 6", "section": "A", "capacity": 40}, headers=h)
        assert made.status_code in (200, 201), made.text
        class_id = made.json()["id"]

        for index, (name, gender) in enumerate(
            [("Asha R", "female"), ("Ravi K", "male"), ("Meera S", "female")]
        ):
            student = await ac.post("/api/students", json={
                "full_name": name, "email": f"s{index}@{SLUG}.example.com",
                "password": PASSWORD, "class_id": class_id, "gender": gender,
                "roll_number": str(index + 1)}, headers=h)
            assert student.status_code in (200, 201), student.text

        rollup = (await ac.get("/api/compliance/udise/rollup", headers=h)).json()
        assert rollup["enrolment"]["totals"]["total"] == 3
        assert rollup["enrolment"]["by_gender"]["female"] == 2
        assert rollup["enrolment"]["by_gender"]["male"] == 1
        assert rollup["enrolment"]["classes"][0]["class_name"] == "Class 6 - A"


@pytest.mark.asyncio
async def test_the_exports_are_csv_in_the_dcf_order_and_say_what_is_missing():
    async with _client() as ac:
        h = await _school(ac)
        await ac.put("/api/compliance/udise/profile", json={
            "udise_code": "29280100101", "district": "Chennai", "pin_code": "600053",
            "location_type": "urban"}, headers=h)

        exported = await ac.get("/api/compliance/udise/export", headers=h)
        assert exported.status_code == 200
        assert exported.headers["content-type"].startswith("text/csv")
        body = exported.text
        assert body.splitlines()[0] == "Section,DCF question,Field,Value"
        assert "29280100101" in body
        assert "1.1,School name,Compliance School" in body

        coverage = (await ac.get("/api/compliance/udise/coverage", headers=h)).json()
        assert "2025-26" in coverage["specification"]
        assert any("1A" in entry["section"] for entry in coverage["implemented"])
        assert any("per-student" in item for item in coverage["not_implemented"])

        school = await ac.get("/api/compliance/board/return?part=school", headers=h)
        assert school.status_code == 200 and "Compliance School" in school.text
        staff = await ac.get("/api/compliance/board/return?part=staff", headers=h)
        assert staff.status_code == 200 and staff.text.splitlines()[0].startswith("Name")
        enrolment = await ac.get("/api/compliance/board/return?part=enrolment", headers=h)
        assert enrolment.status_code == 200 and "Total" in enrolment.text
        assert (await ac.get("/api/compliance/board/return?part=nonsense",
                             headers=h)).status_code == 422
