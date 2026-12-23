"""Campus operations: incidents, visitors, parent-teacher slots and surveys."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "campusflow"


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
        "school_name": "Campus Flow School", "admin_name": "Campus Admin",
        "admin_email": "admin@campusflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@campusflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 8", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Campus Child", "email": "child@campusflow.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    me = (await ac.get("/api/auth/me", headers=h)).json()
    return h, sid, me["id"]


@pytest.mark.asyncio
async def test_an_incident_is_recorded_and_closed_with_an_action():
    async with _client() as ac:
        h, sid, me = await _setup(ac)
        r = await ac.post("/api/campus/incidents", json={
            "student_id": sid, "category": "behaviour", "severity": "moderate",
            "description": "Disrupted the lab session"}, headers=h)
        assert r.status_code == 200, r.text
        assert r.json()["status"] == "open"
        iid = r.json()["id"]
        assert (await ac.post("/api/campus/incidents", json={
            "student_id": sid, "severity": "catastrophic"}, headers=h)).status_code == 422

        closed = await ac.put(f"/api/campus/incidents/{iid}", json={
            "status": "closed", "action_taken": "Parent called, warning given"}, headers=h)
        assert closed.status_code == 200
        assert closed.json()["status"] == "closed" and "warning" in closed.json()["action_taken"]
        listed = (await ac.get("/api/campus/incidents", headers=h)).json()
        assert [i["id"] for i in listed] == [iid]
        # The list names the student, so a screen never shows a bare id.
        assert listed[0]["student_name"] and listed[0]["class_name"]
        assert (await ac.put("/api/campus/incidents/999999", json={"status": "closed"}, headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_a_visitor_is_checked_in_and_out():
    async with _client() as ac:
        h, sid, me = await _setup(ac)
        v = await ac.post("/api/campus/visitors", json={
            "visitor_name": "Ramesh Kumar", "phone": "9990001111",
            "purpose": "Fee payment", "host_name": "Front office", "badge_number": "V-12"}, headers=h)
        assert v.status_code == 200, v.text
        assert v.json()["status"] == "in"
        vid = v.json()["id"]
        inside = (await ac.get("/api/campus/visitors?status=in", headers=h)).json()
        assert [x["id"] for x in inside] == [vid]
        out = await ac.post(f"/api/campus/visitors/{vid}/check-out", headers=h)
        assert out.status_code == 200 and out.json()["status"] == "out"
        again = await ac.post(f"/api/campus/visitors/{vid}/check-out", headers=h)
        assert again.json()["already_out"] is True


@pytest.mark.asyncio
async def test_a_teacher_cannot_be_double_booked_for_a_meeting():
    async with _client() as ac:
        h, sid, me = await _setup(ac)
        first = await ac.post("/api/campus/ptm/slots", json={
            "teacher_user_id": me, "student_id": sid, "meeting_date": "2030-03-05",
            "start_time": "10:00", "end_time": "10:20"}, headers=h)
        assert first.status_code == 200, first.text
        clash = await ac.post("/api/campus/ptm/slots", json={
            "teacher_user_id": me, "student_id": sid, "meeting_date": "2030-03-05",
            "start_time": "10:10", "end_time": "10:30"}, headers=h)
        assert clash.status_code == 409
        assert "10:00" in clash.json()["detail"]

        bad = await ac.post("/api/campus/ptm/slots", json={
            "teacher_user_id": me, "student_id": sid, "meeting_date": "2030-03-06",
            "start_time": "11:00", "end_time": "10:00"}, headers=h)
        assert bad.status_code == 422

        ok = await ac.post("/api/campus/ptm/slots", json={
            "teacher_user_id": me, "student_id": sid, "meeting_date": "2030-03-05",
            "start_time": "10:20", "end_time": "10:40"}, headers=h)
        assert ok.status_code == 200
        confirmed = await ac.put(f"/api/campus/ptm/slots/{first.json()['id']}", json={
            "status": "confirmed"}, headers=h)
        assert confirmed.status_code == 200

        slots = (await ac.get("/api/campus/ptm/slots", headers=h)).json()
        assert slots and slots[0]["student_name"] and slots[0]["teacher_name"]


@pytest.mark.asyncio
async def test_survey_answers_are_tallied():
    async with _client() as ac:
        h, sid, me = await _setup(ac)
        s = await ac.post("/api/campus/surveys", json={
            "title": "Term 1 feedback", "audience": "parents",
            "questions": ["How was the term?", "Would you recommend us?"]}, headers=h)
        assert s.status_code == 200, s.text
        survey_id = s.json()["id"]
        assert (await ac.post("/api/campus/surveys", json={
            "title": "Empty", "questions": []}, headers=h)).status_code == 422

        answer = await ac.post(f"/api/campus/surveys/{survey_id}/responses", json={
            "answers": {"0": "Very good", "1": "Yes"}}, headers=h)
        assert answer.status_code == 200 and answer.json()["updated"] is False
        again = await ac.post(f"/api/campus/surveys/{survey_id}/responses", json={
            "answers": {"0": "Good", "1": "Yes"}}, headers=h)
        assert again.json()["updated"] is True

        summary = await ac.get(f"/api/campus/surveys/{survey_id}/summary", headers=h)
        assert summary.status_code == 200, summary.text
        body = summary.json()
        assert body["response_count"] == 1
        assert body["tally"]["0"] == {"Good": 1}
        assert body["tally"]["1"] == {"Yes": 1}
