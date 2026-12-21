"""Grade scales a school sets itself: bands, points, pass mark and overlap refusal."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "grades"
EMAIL = f"admin@{SLUG}.example.com"
PASSWORD = "a-long-enough-pass"

BANDS = [
    {"min_percent": 90, "max_percent": 100, "grade": "A1", "points": 10},
    {"min_percent": 80, "max_percent": 89.99, "grade": "A2", "points": 9},
    {"min_percent": 60, "max_percent": 79.99, "grade": "B1", "points": 8},
    {"min_percent": 35, "max_percent": 59.99, "grade": "C1", "points": 6},
    {"min_percent": 0, "max_percent": 34.99, "grade": "E", "points": 0},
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
        "school_name": "Grade Scale School", "admin_name": "Scale Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_a_school_sets_its_own_bands_and_reads_a_grade_off_them():
    async with _client() as ac:
        h = await _school(ac)

        made = await ac.post("/api/grade-scales", json={
            "name": "CBSE senior", "board": "CBSE", "pass_percent": 35,
            "bands": BANDS, "is_default": True}, headers=h)
        assert made.status_code == 200, made.text
        scale_id = made.json()["id"]
        assert made.json()["is_default"] is True

        # Percentages map to the band the school chose, not a mapping in code.
        for pct, grade in ((95, "A1"), (85, "A2"), (72.5, "B1"), (35, "C1"), (12, "E")):
            got = await ac.get(f"/api/grade-scales/{scale_id}/grade?percentage={pct}", headers=h)
            assert got.status_code == 200, got.text
            assert got.json()["grade"] == grade, (pct, got.json())

        fail = await ac.get(f"/api/grade-scales/{scale_id}/grade?percentage=30", headers=h)
        assert fail.json()["passed"] is False
        passing = await ac.get(f"/api/grade-scales/{scale_id}/grade?percentage=40", headers=h)
        assert passing.json()["passed"] is True and passing.json()["points"] == 6

        # The default scale answers without naming an id.
        default = await ac.get("/api/grade-scales/default/grade?percentage=91", headers=h)
        assert default.status_code == 200, default.text
        assert default.json()["grade"] == "A1"

        # Bands that overlap are refused rather than silently picking one.
        overlap = await ac.post("/api/grade-scales", json={
            "name": "Overlapping", "bands": [
                {"min_percent": 0, "max_percent": 60, "grade": "P"},
                {"min_percent": 50, "max_percent": 100, "grade": "Q"}]}, headers=h)
        assert overlap.status_code == 422

        # A band that ends before it starts is refused too.
        backwards = await ac.post("/api/grade-scales", json={
            "name": "Backwards", "bands": [
                {"min_percent": 70, "max_percent": 50, "grade": "X"}]}, headers=h)
        assert backwards.status_code == 422

        # A second default replaces the first.
        second = await ac.post("/api/grade-scales", json={
            "name": "ICSE", "pass_percent": 40, "is_default": True,
            "bands": [{"min_percent": 0, "max_percent": 100, "grade": "P", "points": 1}]}, headers=h)
        assert second.status_code == 200
        scales = {s["name"]: s for s in (await ac.get("/api/grade-scales", headers=h)).json()}
        assert scales["ICSE"]["is_default"] is True
        assert scales["CBSE senior"]["is_default"] is False
        assert (await ac.get("/api/grade-scales/default/grade?percentage=91", headers=h)).json()["grade"] == "P"

        assert (await ac.delete(f"/api/grade-scales/{scale_id}", headers=h)).status_code == 200
        assert len((await ac.get("/api/grade-scales", headers=h)).json()) == 1
