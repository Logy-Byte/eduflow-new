"""Awards and matches behind the Clubs and Awards screen."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "awards"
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
        "school_name": "Awards School", "admin_name": "Aw Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 3", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Award Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    return h, cid, sid


@pytest.mark.asyncio
async def test_awards_and_matches_behind_the_screen():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)

        award = await ac.post("/api/achievements/awards", json={
            "student_id": sid, "title": "First in district quiz", "category": "academic",
            "level": "district", "awarded_on": "2030-02-11"}, headers=h)
        assert award.status_code == 200, award.text
        assert award.json()["level"] == "district"

        assert (await ac.post("/api/achievements/awards", json={
            "student_id": sid, "title": "bad", "category": "nonsense"}, headers=h)).status_code == 422
        assert (await ac.post("/api/achievements/awards", json={
            "student_id": 99999, "title": "Nobody"}, headers=h)).status_code == 404

        listed = (await ac.get(f"/api/achievements/awards?student_id={sid}", headers=h)).json()
        assert [a["title"] for a in listed] == ["First in district quiz"]
        assert (await ac.get("/api/achievements/awards?category=sports", headers=h)).json() == []

        match = await ac.post("/api/achievements/matches", json={
            "sport": "Football", "team": "Under 14", "opponent": "St Xavier",
            "played_on": "2030-03-01", "result": "won", "score_for": 3, "score_against": 1},
            headers=h)
        assert match.status_code == 200, match.text
        match_id = match.json()["id"]

        squad = await ac.put(f"/api/achievements/matches/{match_id}/squad",
                             json={"student_ids": [sid]}, headers=h)
        assert squad.status_code == 200, squad.text
        assert squad.json()["squad"] == [sid]
        # The reply carries names, so a screen never shows a bare id.
        assert squad.json()["squad_students"][0]["id"] == sid
        assert squad.json()["squad_students"][0]["full_name"]

        # A student from nowhere is refused rather than quietly dropped.
        assert (await ac.put(f"/api/achievements/matches/{match_id}/squad",
                             json={"student_ids": [99999]}, headers=h)).status_code == 422

        # The list endpoint names the squad too, so the row reads as people.
        listed_matches = (await ac.get("/api/achievements/matches", headers=h)).json()
        assert listed_matches[0]["squad"] == [sid]
        assert listed_matches[0]["squad_students"][0]["id"] == sid
        assert listed_matches[0]["squad_students"][0]["class_name"]

        summary = (await ac.get("/api/achievements/summary", headers=h)).json()
        assert summary["awards"] == 1
        assert summary["awards_by_level"] == {"district": 1}
        assert summary["matches"] == 1 and summary["record"]["won"] == 1

        assert (await ac.delete(f"/api/achievements/awards/{award.json()['id']}", headers=h)).status_code == 200
        assert (await ac.get("/api/achievements/awards", headers=h)).json() == []

        # Another school sees none of it.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Awards School", "admin_name": "Other Admin",
            "admin_email": "admin@awards2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "awards2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@awards2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "awards2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "awards2"}
        assert (await ac.get("/api/achievements/matches", headers=h2)).json() == []
        assert (await ac.get("/api/achievements/summary", headers=h2)).json()["matches"] == 0


@pytest.mark.asyncio
async def test_a_match_can_be_removed():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        made = await ac.post("/api/achievements/matches", json={
            "sport": "Chess", "opponent": "City School", "result": "drawn"}, headers=h)
        mid = made.json()["id"]
        assert (await ac.delete(f"/api/achievements/matches/{mid}", headers=h)).status_code == 200
        assert (await ac.get("/api/achievements/matches", headers=h)).json() == []
        assert (await ac.delete(f"/api/achievements/matches/{mid}", headers=h)).status_code == 404
