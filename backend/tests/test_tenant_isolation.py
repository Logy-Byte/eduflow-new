"""One school must never see or change another school's data.

Two schools are created on the throwaway test database. School A makes records; school B then tries to
list, edit, delete and pay against A's records by id, and to use A's login on B's host.
Everything exists only inside this test run.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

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


async def _school(ac, slug):
    r = await ac.post("/api/auth/register-school", json={
        "school_name": f"{slug} school", "admin_name": f"{slug} admin",
        "admin_email": f"admin@{slug}.example.com", "admin_password": PASSWORD,
        "desired_subdomain": slug,
    })
    assert r.status_code == 200, r.text
    login = await ac.post("/api/auth/login", json={"email": f"admin@{slug}.example.com", "password": PASSWORD},
                          headers={"X-Tenant-Slug": slug})
    assert login.status_code == 200, login.text
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": slug}


@pytest.mark.asyncio
async def test_schools_are_isolated():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "isoa")
        b = await _school(ac, "isob")

        cid = (await ac.post("/api/classes", json={"name": "A-Class", "section": "A"}, headers=a)).json()["id"]
        subj = (await ac.post("/api/subjects", json={"name": "A-Maths", "class_id": cid}, headers=a)).json()["id"]
        exam = (await ac.post("/api/exams", json={"name": "A-Term", "start_date": "2030-03-01", "end_date": "2030-03-10"}, headers=a)).json()["id"]
        book = (await ac.post("/api/library/books", json={"title": "A-Book", "author": "A", "total_copies": 1}, headers=a)).json()["id"]
        notice = (await ac.post("/api/notices", json={"title": "A-Notice", "content": "for A only"}, headers=a)).json()["id"]
        stu = await ac.post("/api/students", json={"full_name": "A Student", "email": "stu@isoa.example.com",
                                                    "class_id": cid, "password": "another-long-pass"}, headers=a)
        assert stu.status_code == 200, stu.text
        sid, spid = stu.json()["id"], stu.json()["id"]
        inv = await ac.post("/api/fees/invoices", json={"student_id": sid, "title": "A-Fee", "total_amount": 100, "due_date": "2030-01-31"}, headers=a)
        assert inv.status_code == 200, inv.text
        iid = inv.json()["id"]

        # Control: the same ids work for school A, so the 403/404 below are about the school, not bad ids.
        assert (await ac.put(f"/api/classes/{cid}", json={"name": "A-Class"}, headers=a)).status_code == 200
        assert (await ac.put(f"/api/students/{spid}", json={"full_name": "A Student"}, headers=a)).status_code == 200

        # B's lists do not contain A's records.
        for path, needle in [("/api/classes", "A-Class"), ("/api/subjects", "A-Maths"), ("/api/exams", "A-Term"),
                             ("/api/library/books", "A-Book"), ("/api/notices", "A-Notice"),
                             ("/api/students", "A Student"), ("/api/fees/invoices", "A-Fee"),
                             ("/api/users", "isoa.example.com")]:
            r = await ac.get(path, headers=b)
            assert r.status_code == 200, (path, r.text)
            assert needle not in r.text, f"{path} leaked school A data to school B"

        # B cannot edit or delete A's records by id.
        attempts = [
            ("PUT", f"/api/classes/{cid}", {"name": "hijack"}),
            ("DELETE", f"/api/classes/{cid}", None),
            ("PUT", f"/api/subjects/{subj}", {"name": "hijack"}),
            ("DELETE", f"/api/subjects/{subj}", None),
            ("PUT", f"/api/exams/{exam}", {"name": "hijack"}),
            ("DELETE", f"/api/exams/{exam}", None),
            ("PUT", f"/api/library/books/{book}", {"title": "hijack"}),
            ("DELETE", f"/api/library/books/{book}", None),
            ("PUT", f"/api/notices/{notice}", {"title": "hijack", "content": "x"}),
            ("DELETE", f"/api/notices/{notice}", None),
            ("PUT", f"/api/students/{spid}", {"full_name": "hijack"}),
        ]
        for method, path, body in attempts:
            r = await ac.request(method, path, json=body, headers=b)
            assert r.status_code in (403, 404), (method, path, r.status_code, r.text)

        # B cannot bill or pay against A's student or invoice.
        r = await ac.post("/api/fees/invoices", json={"student_id": sid, "title": "T", "total_amount": 50, "due_date": "2030-01-31"}, headers=b)
        assert r.status_code in (403, 404), r.text
        r = await ac.post("/api/fees/payments", json={"invoice_id": iid, "amount": 10, "payment_method": "cash"}, headers=b)
        assert r.status_code in (403, 404), r.text

        # A's records are unchanged.
        assert "A-Class" in (await ac.get("/api/classes", headers=a)).text
        assert "A-Maths" in (await ac.get("/api/subjects", headers=a)).text
        assert "A-Notice" in (await ac.get("/api/notices", headers=a)).text
        got = [i for i in (await ac.get("/api/fees/invoices", headers=a)).json() if i["id"] == iid][0]
        assert got["paid_amount"] == 0

        # A's login does not work on B's host, in either direction.
        cross = {"Authorization": a["Authorization"], "X-Tenant-Slug": "isob"}
        for path in ("/api/classes", "/api/students", "/api/fees/invoices", "/api/organization"):
            r = await ac.get(path, headers=cross)
            assert r.status_code in (401, 403, 404), (path, r.status_code, r.text)


@pytest.mark.asyncio
async def test_schools_are_isolated_more_routes():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "isoc")
        b = await _school(ac, "isod")

        cid = (await ac.post("/api/classes", json={"name": "C-Class", "section": "A"}, headers=a)).json()["id"]
        subj = (await ac.post("/api/subjects", json={"name": "C-Maths", "class_id": cid}, headers=a)).json()["id"]
        year = await ac.post("/api/academic-years", json={"name": "C-Year", "start_date": "2030-04-01", "end_date": "2031-03-31"}, headers=a)
        assert year.status_code == 200, year.text
        yid = year.json()["id"]
        shift = await ac.post("/api/shifts", json={"name": "C-Shift", "start_time": "08:00", "end_time": "13:00"}, headers=a)
        assert shift.status_code in (200, 201), shift.text
        shid = shift.json()["id"]
        asg = await ac.post("/api/assignments", json={"class_id": cid, "subject_id": subj, "title": "C-Homework",
                                                       "due_date": "2030-05-01T10:00:00"}, headers=a)
        assert asg.status_code in (200, 201), asg.text
        aid = asg.json()["id"]
        role = await ac.post("/api/users/roles", json={"name": "C-Role", "key": "c_role", "permissions": []}, headers=a)
        assert role.status_code in (200, 201), role.text
        rid = role.json()["id"]
        slot = await ac.post("/api/timetable", json={"class_id": cid, "subject_id": subj, "day_of_week": 0, "period_number": 1,
                                                      "start_time": "09:00", "end_time": "09:45"}, headers=a)
        assert slot.status_code in (200, 201), slot.text
        slid = slot.json()["id"]
        msg = await ac.post("/api/chat/messages", json={"message": "C-private-message"}, headers=a)
        assert msg.status_code == 200, msg.text

        # Control: the ids work for school A.
        assert (await ac.put(f"/api/academic-years/{yid}", json={"name": "C-Year"}, headers=a)).status_code == 200

        for path, needle in [("/api/academic-years", "C-Year"), ("/api/shifts", "C-Shift"),
                             ("/api/assignments", "C-Homework"), ("/api/users/roles", "C-Role"),
                             ("/api/timetable", "C-Maths"), ("/api/chat/messages", "C-private-message"),
                             ("/api/campuses", "isoc")]:
            r = await ac.get(path, headers=b)
            assert r.status_code == 200, (path, r.text)
            assert needle not in r.text, f"{path} leaked school C data to school D"

        attempts = [
            ("PUT", f"/api/academic-years/{yid}", {"name": "hijack"}),
            ("DELETE", f"/api/academic-years/{yid}", None),
            ("GET", f"/api/shifts/{shid}", None),
            ("PUT", f"/api/shifts/{shid}", {"name": "hijack"}),
            ("DELETE", f"/api/shifts/{shid}", None),
            ("GET", f"/api/shifts/{shid}/stats", None),
            ("PUT", f"/api/assignments/{aid}", {"title": "hijack"}),
            ("DELETE", f"/api/assignments/{aid}", None),
            ("GET", f"/api/assignments/{aid}/submissions", None),
            ("PUT", f"/api/users/roles/{rid}", {"name": "hijack"}),
            ("DELETE", f"/api/timetable/{slid}", None),
        ]
        for method, path, body in attempts:
            r = await ac.request(method, path, json=body, headers=b)
            assert r.status_code in (403, 404), (method, path, r.status_code, r.text)

        # B cannot put records into A's class.
        r = await ac.post("/api/timetable", json={"class_id": cid, "subject_id": subj, "day_of_week": 1, "period_number": 2,
                                                   "start_time": "10:00", "end_time": "10:45"}, headers=b)
        assert r.status_code in (403, 404, 422), (r.status_code, r.text)
        r = await ac.post("/api/assignments", json={"class_id": cid, "subject_id": subj, "title": "intruder",
                                                     "due_date": "2030-05-01T10:00:00"}, headers=b)
        assert r.status_code in (403, 404, 422), (r.status_code, r.text)
        r = await ac.post("/api/subjects", json={"name": "intruder", "class_id": cid}, headers=b)
        assert r.status_code in (403, 404, 422), (r.status_code, r.text)

        # A is unchanged.
        assert "C-Shift" in (await ac.get("/api/shifts", headers=a)).text
        assert "C-Homework" in (await ac.get("/api/assignments", headers=a)).text
        assert "C-Role" in (await ac.get("/api/users/roles", headers=a)).text
        assert "C-Maths" in (await ac.get("/api/timetable", headers=a)).text
        assert "intruder" not in (await ac.get("/api/subjects", headers=a)).text


@pytest.mark.asyncio
async def test_timetable_slot_only_uses_own_school_records():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "isoe")
        b = await _school(ac, "isof")
        acid = (await ac.post("/api/classes", json={"name": "E-Class", "section": "A"}, headers=a)).json()["id"]
        asub = (await ac.post("/api/subjects", json={"name": "E-Maths", "class_id": acid}, headers=a)).json()["id"]
        ashift = (await ac.post("/api/shifts", json={"name": "E-Shift", "start_time": "08:00", "end_time": "13:00"}, headers=a)).json()["id"]
        bcid = (await ac.post("/api/classes", json={"name": "F-Class", "section": "A"}, headers=b)).json()["id"]
        bsub = (await ac.post("/api/subjects", json={"name": "F-Maths", "class_id": bcid}, headers=b)).json()["id"]

        def slot(**kw):
            base = {"class_id": bcid, "subject_id": bsub, "day_of_week": 0, "period_number": 1,
                    "start_time": "09:00", "end_time": "09:45"}
            base.update(kw)
            return base

        # Each of A's records is refused when B uses it, and the answer never shows A's subject name.
        for bad in ({"class_id": acid}, {"subject_id": asub}, {"shift_id": ashift}):
            r = await ac.post("/api/timetable", json=slot(**bad), headers=b)
            assert r.status_code == 404, (bad, r.status_code, r.text)
            assert "E-Maths" not in r.text
        # Control: the same request with B's own records works.
        ok = await ac.post("/api/timetable", json=slot(), headers=b)
        assert ok.status_code == 201, ok.text
        assert (await ac.get("/api/timetable", headers=a)).json() == []


@pytest.mark.asyncio
async def test_people_and_shifts_only_use_own_school_records():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "isog")
        b = await _school(ac, "isoh")
        acid = (await ac.post("/api/classes", json={"name": "G-Class", "section": "A"}, headers=a)).json()["id"]
        ashift = (await ac.post("/api/shifts", json={"name": "G-Shift", "start_time": "08:00", "end_time": "13:00"}, headers=a)).json()["id"]
        acampus = (await ac.get("/api/campuses", headers=a)).json()[0]["id"]
        bcid = (await ac.post("/api/classes", json={"name": "H-Class", "section": "A"}, headers=b)).json()["id"]
        bstu = await ac.post("/api/students", json={"full_name": "H One", "email": "one@isoh.example.com",
                                                     "class_id": bcid, "password": "another-long-pass"}, headers=b)
        assert bstu.status_code == 200, bstu.text  # control: B's own class works

        def student(email, **kw):
            return dict({"full_name": "H Two", "email": email, "class_id": bcid, "password": "another-long-pass"}, **kw)

        for bad in ({"class_id": acid}, {"shift_id": ashift}):
            r = await ac.post("/api/students", json=student("two@isoh.example.com", **bad), headers=b)
            assert r.status_code in (400, 404, 422), (bad, r.status_code, r.text)
            assert "G-Class" not in r.text and "G-Shift" not in r.text
        for bad in ({"class_id": acid}, {"shift_id": ashift}):
            r = await ac.put(f"/api/students/{bstu.json()['id']}", json=bad, headers=b)
            assert r.status_code in (400, 404, 422), (bad, r.status_code, r.text)
        r = await ac.post("/api/teachers", json={"full_name": "H Teacher", "email": "t@isoh.example.com",
                                                  "password": "teacher-long-pass", "shift_id": ashift}, headers=b)
        assert r.status_code in (400, 404, 422), r.text
        r = await ac.post("/api/shifts", json={"name": "H-Shift", "start_time": "08:00", "end_time": "13:00",
                                               "campus_id": acampus}, headers=b)
        assert r.status_code in (400, 404, 422), r.text
        # The refused requests changed nothing: B's student is still in B's class and no extra people were added.
        rows = (await ac.get("/api/students", headers=b)).json()
        assert [x["email"] for x in rows] == ["one@isoh.example.com"] and rows[0]["class_id"] == bcid
        assert (await ac.get("/api/teachers", headers=b)).json() == []
