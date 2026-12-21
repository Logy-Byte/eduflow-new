"""Enquiries, applications and the merit list, through the real routes."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "admflow"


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
        "school_name": "Admissions Flow School", "admin_name": "Adm Admin",
        "admin_email": "admin@admflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@admflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 1", "section": "A"}, headers=h)).json()["id"]
    return h, cid


@pytest.mark.asyncio
async def test_enquiry_is_kept_with_an_owner_and_follow_up():
    async with _client() as ac:
        h, cid = await _setup(ac)
        r = await ac.post("/api/admissions/enquiries", json={
            "student_name": "Aarav Rao", "guardian_name": "R Rao", "phone": "9990001111",
            "source": "phone", "interested_class_id": cid, "next_follow_up": "2030-02-01",
            "notes": "asked about bus route"}, headers=h)
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["status"] == "new" and body["owner_user_id"] and body["next_follow_up"] == "2030-02-01"
        upd = await ac.put(f"/api/admissions/enquiries/{body['id']}", json={
            "status": "contacted", "notes": "called back"}, headers=h)
        assert upd.status_code == 200 and upd.json()["status"] == "contacted"
        assert (await ac.put(f"/api/admissions/enquiries/{body['id']}", json={"status": "nonsense"}, headers=h)).status_code == 422
        listed = (await ac.get("/api/admissions/enquiries", headers=h)).json()
        assert len(listed) == 1


@pytest.mark.asyncio
async def test_application_gets_a_number_and_the_enquiry_moves_to_applied():
    async with _client() as ac:
        h, cid = await _setup(ac)
        enq = (await ac.post("/api/admissions/enquiries", json={
            "student_name": "Ira Shah", "source": "web"}, headers=h)).json()
        app_row = await ac.post("/api/admissions/applications", json={
            "student_name": "Ira Shah", "class_applied_id": cid, "quota": "general",
            "enquiry_id": enq["id"], "academic_year": "2027-28"}, headers=h)
        assert app_row.status_code == 200, app_row.text
        body = app_row.json()
        assert body["application_number"].startswith("APP-")
        assert body["status"] == "submitted" and body["seat_status"] == "none"
        enq_now = (await ac.get("/api/admissions/enquiries", headers=h)).json()[0]
        assert enq_now["status"] == "applied"
        assert (await ac.post("/api/admissions/applications", json={
            "student_name": "Bad Quota", "quota": "bribe"}, headers=h)).status_code == 422


@pytest.mark.asyncio
async def test_merit_list_ranks_scored_applicants_and_seats_are_recorded():
    async with _client() as ac:
        h, cid = await _setup(ac)
        ids = {}
        for name, score in (("Low", 40), ("High", 92), ("Mid", 71)):
            r = await ac.post("/api/admissions/applications", json={
                "student_name": name, "class_applied_id": cid}, headers=h)
            ids[name] = r.json()["id"]
            if score:
                d = await ac.put(f"/api/admissions/applications/{ids[name]}", json={
                    "score": score, "status": "test"}, headers=h)
                assert d.status_code == 200
        unscored = (await ac.post("/api/admissions/applications", json={
            "student_name": "Unscored", "class_applied_id": cid}, headers=h)).json()["id"]

        merit = (await ac.get(f"/api/admissions/merit?class_applied_id={cid}", headers=h)).json()
        assert [m["student_name"] for m in merit] == ["High", "Mid", "Low", "Unscored"]
        assert [m["rank"] for m in merit] == [1, 2, 3, 4]

        seat = await ac.put(f"/api/admissions/applications/{ids['High']}", json={
            "status": "offered", "seat_status": "allotted", "decision_note": "seat 12"}, headers=h)
        assert seat.status_code == 200
        assert seat.json()["seat_status"] == "allotted" and seat.json()["status"] == "offered"
        assert (await ac.put(f"/api/admissions/applications/{ids['Low']}", json={
            "seat_status": "maybe"}, headers=h)).status_code == 422
        assert (await ac.put("/api/admissions/applications/999999", json={"status": "admitted"}, headers=h)).status_code == 404
