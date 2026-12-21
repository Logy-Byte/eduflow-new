"""Promotion flow and the holidays/events calendar, through the real routes.

Everything here exists only inside this test run's throwaway database.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "promoevents"
OTHER_SLUG = "promoevents2"
ADMIN_EMAIL = "admin@promoevents.example.com"
ADMIN_PASS = "a-long-enough-pass"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _register_and_login(ac, slug, name, email, password=ADMIN_PASS):
    reg = await ac.post("/api/auth/register-school", json={
        "school_name": name, "admin_name": f"{name} Admin",
        "admin_email": email, "admin_password": password,
        "desired_subdomain": slug,
    })
    assert reg.status_code == 200, reg.text
    login = await ac.post("/api/auth/login", json={"email": email, "password": password},
                          headers={"X-Tenant-Slug": slug})
    assert login.status_code == 200, login.text
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": slug}


async def _class(ac, headers, name, section="A", year_id=None, capacity=45):
    payload = {"name": name, "section": section, "capacity": capacity}
    if year_id is not None:
        payload["academic_year_id"] = year_id
    res = await ac.post("/api/classes", json=payload, headers=headers)
    assert res.status_code == 200, res.text
    return res.json()["id"]


async def _student(ac, headers, name, email, class_id, roll=None):
    payload = {"full_name": name, "email": email, "password": "student-long-pass", "class_id": class_id}
    if roll is not None:
        payload["roll_number"] = roll
    res = await ac.post("/api/students", json=payload, headers=headers)
    assert res.status_code == 200, res.text
    return res.json()["id"]


@pytest.mark.asyncio
async def test_class_promotion_records_and_moves_students():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _register_and_login(ac, SLUG, "Promo School", ADMIN_EMAIL)

        grade1 = await _class(ac, h, "Grade 1")
        grade2 = await _class(ac, h, "Grade 2")
        s1 = await _student(ac, h, "Ann One", "ann@promoevents.example.com", grade1, "1")
        s2 = await _student(ac, h, "Ben Two", "ben@promoevents.example.com", grade1, "2")

        exam = await ac.post("/api/exams", json={
            "name": "Term 1 Final", "start_date": "2026-03-01", "end_date": "2026-03-10",
        }, headers=h)
        assert exam.status_code == 200, exam.text
        exam_id = exam.json()["id"]

        preview = await ac.post("/api/promotions/preview", json={
            "from_class_id": grade1, "to_class_id": grade2, "exam_id": exam_id,
        }, headers=h)
        assert preview.status_code == 200, preview.text
        body = preview.json()
        assert body["student_count"] == 2
        assert {s["full_name"] for s in body["students"]} == {"Ann One", "Ben Two"}

        run = await ac.post("/api/promotions/class", json={
            "from_class_id": grade1, "to_class_id": grade2, "exam_id": exam_id,
            "reason": "Promoted after Term 1 Final",
        }, headers=h)
        assert run.status_code == 200, run.text
        result = run.json()
        assert result["promoted_count"] == 2
        assert result["batch_id"]

        roster = (await ac.get(f"/api/students?class_id={grade2}", headers=h)).json()
        assert {s["full_name"] for s in roster} == {"Ann One", "Ben Two"}
        assert (await ac.get(f"/api/students?class_id={grade1}", headers=h)).json() == []

        history = (await ac.get(f"/api/promotions/history/{s1}", headers=h)).json()
        assert len(history) == 1
        assert history[0]["from_class_id"] == grade1
        assert history[0]["to_class_id"] == grade2
        assert history[0]["exam_id"] == exam_id
        assert history[0]["promotion_type"] == "class_promotion"
        assert history[0]["promoted_by_name"] == "Promo School Admin"

        # a second run is recorded too: the earlier record is never rewritten
        grade3 = await _class(ac, h, "Grade 3")
        again = await ac.post("/api/promotions/class", json={
            "from_class_id": grade2, "to_class_id": grade3,
        }, headers=h)
        assert again.status_code == 200, again.text
        history = (await ac.get(f"/api/promotions/history/{s1}", headers=h)).json()
        assert [row["to_class_id"] for row in history] == [grade2, grade3]

        batches = (await ac.get("/api/promotions/batches", headers=h)).json()
        assert len(batches) == 2 and batches[0]["student_count"] == 2

        summary = (await ac.get("/api/promotions/summary", headers=h)).json()
        assert summary["total_promotions"] == 4
        assert summary["by_type"]["class_promotion"] == 4


@pytest.mark.asyncio
async def test_single_promotion_and_transfer_to_any_class():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _register_and_login(ac, SLUG, "Promo School", ADMIN_EMAIL)
        grade1 = await _class(ac, h, "Grade 1")
        grade2 = await _class(ac, h, "Grade 2")
        grade7 = await _class(ac, h, "Grade 7")
        s1 = await _student(ac, h, "Ann One", "ann@promoevents.example.com", grade1, "1")
        s2 = await _student(ac, h, "Ben Two", "ben@promoevents.example.com", grade1, "2")

        single = await ac.post(f"/api/promotions/student/{s1}", json={
            "to_class_id": grade2, "reason": "Re-exam passed",
        }, headers=h)
        assert single.status_code == 200, single.text
        assert single.json()["promotion_type"] == "single_promotion"

        jump = await ac.post(f"/api/promotions/transfer/{s2}", json={
            "to_class_id": grade7, "reason": "Transferred on parent request",
        }, headers=h)
        assert jump.status_code == 200, jump.text
        assert jump.json()["promotion_type"] == "transfer"
        assert jump.json()["from_class_id"] == grade1
        assert jump.json()["to_class_id"] == grade7

        # a transfer needs a reason
        missing = await ac.post(f"/api/promotions/transfer/{s2}", json={"to_class_id": grade2}, headers=h)
        assert missing.status_code == 422, missing.text

        # promoting into the class a student is already in is refused
        same = await ac.post(f"/api/promotions/student/{s1}", json={"to_class_id": grade2}, headers=h)
        assert same.status_code == 400, same.text

        # history is append-only: no edit or delete route exists
        for method in ("PUT", "DELETE"):
            res = await ac.request(method, f"/api/promotions/{single.json()['id']}", headers=h)
            assert res.status_code in (404, 405), res.text

        history = (await ac.get(f"/api/promotions/history/{s2}", headers=h)).json()
        assert len(history) == 1 and history[0]["promotion_type"] == "transfer"
        assert history[0]["reason"] == "Transferred on parent request"


@pytest.mark.asyncio
async def test_academic_year_rollover_plan_and_apply():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _register_and_login(ac, SLUG, "Promo School", ADMIN_EMAIL)

        y1 = (await ac.post("/api/academic-years", json={
            "name": "2030-2031", "start_date": "2030-06-01", "end_date": "2031-04-30",
        }, headers=h)).json()["id"]
        y2 = (await ac.post("/api/academic-years", json={
            "name": "2031-2032", "start_date": "2031-06-01", "end_date": "2032-04-30",
        }, headers=h)).json()["id"]

        g1 = await _class(ac, h, "Grade 1", year_id=y1)
        g2 = await _class(ac, h, "Grade 2", year_id=y1)
        g3 = await _class(ac, h, "Grade 3", year_id=y2)
        g4 = await _class(ac, h, "Grade 2", year_id=y2)

        a = await _student(ac, h, "Ann One", "ann@promoevents.example.com", g1, "1")
        b = await _student(ac, h, "Ben Two", "ben@promoevents.example.com", g2, "1")

        plan = await ac.post("/api/promotions/rollover/plan", json={
            "from_academic_year_id": y1, "to_academic_year_id": y2,
        }, headers=h)
        assert plan.status_code == 200, plan.text
        rows = {row["from_class_name"]: row for row in plan.json()["rows"]}
        assert rows["Grade 1 - A"]["action"] == "promote"
        assert rows["Grade 1 - A"]["to_class_id"] == g4
        assert rows["Grade 2 - A"]["action"] == "graduate"

        applied = await ac.post("/api/promotions/rollover", json={
            "from_academic_year_id": y1, "to_academic_year_id": y2,
            "mappings": [
                {"from_class_id": g1, "to_class_id": g4, "action": "promote"},
                {"from_class_id": g2, "action": "graduate"},
            ],
            "set_current_year": True,
        }, headers=h)
        assert applied.status_code == 200, applied.text
        assert applied.json()["promoted_count"] == 1
        assert applied.json()["graduated_count"] == 1

        promoted_history = (await ac.get(f"/api/promotions/history/{a}", headers=h)).json()
        assert promoted_history[0]["promotion_type"] == "rollover"
        assert promoted_history[0]["to_class_id"] == g4
        graduated_history = (await ac.get(f"/api/promotions/history/{b}", headers=h)).json()
        assert graduated_history[0]["to_class_id"] is None

        years = (await ac.get("/api/academic-years", headers=h)).json()
        current = [y for y in years if y["is_current"]]
        assert len(current) == 1 and current[0]["id"] == y2

        students = (await ac.get("/api/students", headers=h)).json()
        by_name = {s["full_name"]: s for s in students}
        assert by_name["Ann One"]["class_id"] == g4
        assert by_name["Ben Two"]["status"] == "graduated"


@pytest.mark.asyncio
async def test_events_crud_month_view_and_audience():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h = await _register_and_login(ac, SLUG, "Promo School", ADMIN_EMAIL)
        grade1 = await _class(ac, h, "Grade 1")
        await _student(ac, h, "Ann One", "ann@promoevents.example.com", grade1, "1")

        holiday = await ac.post("/api/events", json={
            "title": "Diwali Break", "event_type": "custom_holiday",
            "start_date": "2026-11-08", "end_date": "2026-11-10", "audience": "all",
        }, headers=h)
        assert holiday.status_code == 200, holiday.text
        assert holiday.json()["is_holiday"] is True

        sports = await ac.post("/api/events", json={
            "title": "Annual Sports Meet", "event_type": "sports",
            "start_date": "2026-11-20", "audience": "students",
            "start_time": "09:00", "end_time": "16:00", "all_day": False,
            "location": "Main Ground",
        }, headers=h)
        assert sports.status_code == 200, sports.text
        assert sports.json()["start_time"] == "09:00"

        staff_only = await ac.post("/api/events", json={
            "title": "Staff Planning Day", "event_type": "meeting",
            "start_date": "2026-11-25", "audience": "staff",
        }, headers=h)
        assert staff_only.status_code == 200, staff_only.text

        november = (await ac.get("/api/events?month=2026-11", headers=h)).json()
        assert len(november) == 3

        calendar = (await ac.get("/api/events/calendar?month=2026-11", headers=h)).json()
        assert len(calendar["days"]) == 30
        day8 = next(d for d in calendar["days"] if str(d["date"]).endswith("-08"))
        assert day8["is_holiday"] is True and len(day8["events"]) == 1

        summary = (await ac.get("/api/events/summary?month=2026-11", headers=h)).json()
        assert summary["holidays"] == 1 and summary["sports"] == 1
        assert summary["total"] == 3

        holidays = (await ac.get("/api/events/holidays?year=2026", headers=h)).json()
        assert [e["title"] for e in holidays] == ["Diwali Break"]

        # editing
        edited = await ac.put(f"/api/events/{sports.json()['id']}", json={
            "title": "Annual Sports Meet (Final)", "location": "New Ground",
        }, headers=h)
        assert edited.status_code == 200, edited.text
        assert edited.json()["title"] == "Annual Sports Meet (Final)"

        # a bad time is rejected
        bad = await ac.put(f"/api/events/{sports.json()['id']}", json={"start_time": "25:99"}, headers=h)
        assert bad.status_code == 422, bad.text

        # students see published events for their audience, not staff-only ones
        student_login = await ac.post("/api/auth/login", json={
            "email": "ann@promoevents.example.com", "password": "student-long-pass",
        }, headers={"X-Tenant-Slug": SLUG})
        assert student_login.status_code == 200, student_login.text
        sh = {"Authorization": f"Bearer {student_login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        visible = [e["title"] for e in (await ac.get("/api/events?month=2026-11", headers=sh)).json()]
        assert "Diwali Break" in visible and "Annual Sports Meet (Final)" in visible
        assert "Staff Planning Day" not in visible

        # students cannot create or delete entries
        assert (await ac.post("/api/events", json={
            "title": "Student holiday", "start_date": "2026-11-30",
        }, headers=sh)).status_code == 403
        assert (await ac.delete(f"/api/events/{sports.json()['id']}", headers=sh)).status_code == 403

        deleted = await ac.delete(f"/api/events/{sports.json()['id']}", headers=h)
        assert deleted.status_code == 200, deleted.text
        remaining = (await ac.get("/api/events?month=2026-11", headers=h)).json()
        assert len(remaining) == 2


@pytest.mark.asyncio
async def test_promotions_and_events_stay_inside_one_institution():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        h1 = await _register_and_login(ac, SLUG, "Promo School", ADMIN_EMAIL)
        h2 = await _register_and_login(
            ac, OTHER_SLUG, "Other School", "admin@promoevents2.example.com",
        )

        grade1 = await _class(ac, h1, "Grade 1")
        grade2 = await _class(ac, h1, "Grade 2")
        student_id = await _student(ac, h1, "Ann One", "ann@promoevents.example.com", grade1, "1")
        await ac.post("/api/events", json={
            "title": "Diwali Break", "event_type": "custom_holiday", "start_date": "2026-11-08",
        }, headers=h1)

        # the other school sees nothing of the first school's data
        assert (await ac.get("/api/events?month=2026-11", headers=h2)).json() == []
        assert (await ac.get(f"/api/promotions/history/{student_id}", headers=h2)).status_code == 404
        assert (await ac.get("/api/promotions", headers=h2)).json() == []

        # and it cannot promote the other school's student or use its classes
        other_grade = await _class(ac, h2, "Grade 1")
        cross = await ac.post(f"/api/promotions/student/{student_id}", json={
            "to_class_id": other_grade,
        }, headers=h2)
        assert cross.status_code == 404, cross.text

        foreign_class = await ac.post("/api/promotions/class", json={
            "from_class_id": grade1, "to_class_id": grade2,
        }, headers=h2)
        assert foreign_class.status_code == 404, foreign_class.text
