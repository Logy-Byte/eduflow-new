"""Wings (school and college), programmes with semesters, and the promotion rules that
keep failed or debarred students from being moved up."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "wingsflow"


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
        "school_name": "Wings Flow School", "admin_name": "Wings Admin",
        "admin_email": "admin@wingsflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@wingsflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_an_institution_starts_school_only_and_can_turn_the_college_wing_on():
    async with _client() as ac:
        h = await _setup(ac)
        settings = (await ac.get("/api/institution-settings", headers=h)).json()
        assert settings["school_wing_enabled"] is True
        assert settings["college_wing_enabled"] is False
        assert settings["term_model"] == "year"

        off = await ac.patch("/api/institution-settings", json={
            "school_wing_enabled": False, "college_wing_enabled": False}, headers=h)
        assert off.status_code == 422

        both = await ac.patch("/api/institution-settings", json={
            "school_wing_enabled": True, "college_wing_enabled": True}, headers=h)
        assert both.status_code == 200, both.text
        assert both.json()["school_wing_enabled"] is True
        assert both.json()["college_wing_enabled"] is True


@pytest.mark.asyncio
async def test_a_college_programme_carries_semesters_and_a_class_can_sit_in_one():
    async with _client() as ac:
        h = await _setup(ac)
        prog = await ac.post("/api/programmes", json={
            "name": "BSc Computer Science", "code": "BSC-CS", "degree_type": "BSc",
            "duration_semesters": 6}, headers=h)
        assert prog.status_code == 200, prog.text
        pid = prog.json()["id"]

        cls = await ac.post("/api/classes", json={
            "name": "BSc CS - Sem 1", "section": "A", "programme_id": pid,
            "semester_number": 1, "wing": "college"}, headers=h)
        assert cls.status_code == 200, cls.text
        assert cls.json()["programme_id"] == pid and cls.json()["semester_number"] == 1

        # A school class is untouched: no programme, no semester, school wing.
        school_cls = await ac.post("/api/classes", json={"name": "Grade 5", "section": "B"}, headers=h)
        assert school_cls.status_code == 200
        assert school_cls.json()["programme_id"] is None
        assert school_cls.json()["semester_number"] is None
        assert (school_cls.json().get("wing") or "school") == "school"

        sems = (await ac.get(f"/api/programmes/{pid}/semesters", headers=h)).json()
        assert len(sems) == 6
        assert sems[0]["is_set_up"] is True and sems[1]["is_set_up"] is False
        assert (await ac.get("/api/programmes", headers=h)).json()[0]["class_count"] == 1


@pytest.mark.asyncio
async def test_a_failed_student_is_held_back_in_the_preview_and_the_class_run():
    async with _client() as ac:
        h = await _setup(ac)
        y1_resp = await ac.post("/api/academic-years", json={
            "name": "2026-27", "start_date": "2026-06-01", "end_date": "2027-04-30",
            "is_current": True}, headers=h)
        assert y1_resp.status_code == 200, y1_resp.text
        y1 = y1_resp.json()["id"]
        y2_resp = await ac.post("/api/academic-years", json={
            "name": "2027-28", "start_date": "2027-06-01", "end_date": "2028-04-30"}, headers=h)
        assert y2_resp.status_code == 200, y2_resp.text
        y2 = y2_resp.json()["id"]
        from_cls = (await ac.post("/api/classes", json={
            "name": "Grade 5", "section": "A", "academic_year_id": y1}, headers=h)).json()["id"]
        to_cls = (await ac.post("/api/classes", json={
            "name": "Grade 6", "section": "A", "academic_year_id": y2}, headers=h)).json()["id"]

        good = (await ac.post("/api/students", json={
            "full_name": "Passing Child", "email": "pass@wingsflow.example.com",
            "class_id": from_cls, "password": "another-long-pass"}, headers=h)).json()["id"]
        bad = (await ac.post("/api/students", json={
            "full_name": "Failing Child", "email": "fail@wingsflow.example.com",
            "class_id": from_cls, "password": "another-long-pass"}, headers=h)).json()["id"]
        debarred = (await ac.post("/api/students", json={
            "full_name": "Debarred Child", "email": "debar@wingsflow.example.com",
            "class_id": from_cls, "password": "another-long-pass"}, headers=h)).json()["id"]

        r1 = await ac.post("/api/promotions/term-results", json={
            "student_id": good, "academic_year": "2026-27", "result": "pass"}, headers=h)
        assert r1.status_code == 200, r1.text
        assert r1.json()["held_back"] is False
        r2 = await ac.post("/api/promotions/term-results", json={
            "student_id": bad, "academic_year": "2026-27", "result": "fail",
            "reason": "Failed maths and science"}, headers=h)
        assert r2.status_code == 200 and r2.json()["held_back"] is True
        r3 = await ac.post("/api/promotions/term-results", json={
            "student_id": debarred, "academic_year": "2026-27", "result": "debarred",
            "reason": "Attendance below 40%"}, headers=h)
        assert r3.status_code == 200
        assert (await ac.post("/api/promotions/term-results", json={
            "student_id": good, "result": "nonsense"}, headers=h)).status_code == 422

        preview = await ac.post("/api/promotions/preview", json={
            "from_class_id": from_cls, "to_class_id": to_cls, "academic_year_id": y2}, headers=h)
        assert preview.status_code == 200, preview.text
        body = preview.json()
        assert body["held_back_count"] == 2
        assert body["student_count"] == 1
        held_names = sorted(r["full_name"] for r in body["held_back"])
        assert held_names == ["Debarred Child", "Failing Child"]
        assert any("Failed maths" in (r.get("skip_reason") or "") for r in body["held_back"])

        run = await ac.post("/api/promotions/class", json={
            "from_class_id": from_cls, "to_class_id": to_cls, "academic_year_id": y2}, headers=h)
        assert run.status_code == 200, run.text
        assert run.json()["promoted_count"] == 1
        assert run.json()["held_back_count"] == 2

        # Moving a held-back student on their own is refused unless it is forced.
        single = await ac.post(f"/api/promotions/student/{bad}", json={
            "to_class_id": to_cls, "academic_year_id": y2}, headers=h)
        assert single.status_code == 409
        assert "fail" in single.json()["detail"].lower()
        forced = await ac.post(f"/api/promotions/student/{bad}", json={
            "to_class_id": to_cls, "academic_year_id": y2, "force": True,
            "reason": "Parent appeal upheld by the principal"}, headers=h)
        assert forced.status_code == 200, forced.text
