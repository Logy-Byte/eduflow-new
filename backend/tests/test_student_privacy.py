"""Students see only their own records; parents only children explicitly linked to them.

Everything exists only inside this test run, on a throwaway database.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import AsyncSessionLocal, Base, engine
from app.core.security import get_password_hash
from app.models import Role, StudentProfile, User
from app.seed import ensure_default_plans
from tests.test_tenant_isolation import _school
from tests.test_chat_privacy import _login


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _build(ac):
    a = await _school(ac, "priva")
    cid = (await ac.post("/api/classes", json={"name": "Pv-Class", "section": "A"}, headers=a)).json()["id"]
    subj = (await ac.post("/api/subjects", json={"name": "Pv-Maths", "class_id": cid}, headers=a)).json()["id"]
    profiles = {}
    for n in ("s1", "s2"):
        r = await ac.post("/api/students", json={"full_name": f"Pv {n}", "email": f"{n}@priva.example.com", "class_id": cid,
                                                  "password": "another-long-pass", "parent_phone": "000-000"}, headers=a)
        assert r.status_code == 200, r.text
        profiles[n] = r.json()["id"]
    t = await ac.post("/api/teachers", json={"full_name": "Pv Teacher", "email": "t@priva.example.com", "password": "teacher-long-pass"}, headers=a)
    assert t.status_code == 200, t.text
    # Attendance for both students.
    m = await ac.post("/api/attendance/batch", json={"class_id": cid, "date": "2030-01-01", "attendances": [
        {"student_id": profiles["s1"], "status": "present", "remarks": "s1 remark"},
        {"student_id": profiles["s2"], "status": "absent", "remarks": "s2 private remark"}]}, headers=a)
    assert m.status_code == 200, m.text
    # Marks for both students.
    exam = (await ac.post("/api/exams", json={"name": "Pv-Term", "start_date": "2030-03-01", "end_date": "2030-03-10"}, headers=a)).json()["id"]
    sch = (await ac.post("/api/exams/schedules", json={"exam_id": exam, "class_id": cid, "subject_id": subj, "exam_date": "2030-03-02",
                                                       "start_time": "09:00", "end_time": "12:00", "max_marks": 50, "passing_marks": 20}, headers=a)).json()["id"]
    g = await ac.post("/api/exams/grades/batch", json={"exam_schedule_id": sch, "grades": [
        {"student_id": profiles["s1"], "marks_obtained": 40, "grade_letter": "B"},
        {"student_id": profiles["s2"], "marks_obtained": 11, "grade_letter": "F"}]}, headers=a)
    assert g.status_code == 200, g.text
    # An invoice for each student.
    for n in ("s1", "s2"):
        r = await ac.post("/api/fees/invoices", json={"student_id": profiles[n], "title": f"Pv-{n}", "total_amount": 100, "due_date": "2030-01-31"}, headers=a)
        assert r.status_code in (200, 201), r.text
    return a, cid, exam, profiles


@pytest.mark.asyncio
async def test_student_sees_only_own_records_and_staff_keep_full_views():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a, cid, exam, p = await _build(ac)
        s1 = await _login(ac, "priva", "s1@priva.example.com", "another-long-pass")
        t = await _login(ac, "priva", "t@priva.example.com", "teacher-long-pass")

        # Staff controls: admin and teacher still see everyone.
        for h in (a, t):
            assert len((await ac.get("/api/students", headers=h)).json()) == 2
            assert len((await ac.get(f"/api/attendance/class?class_id={cid}&att_date=2030-01-01", headers=h)).json()) == 2
            assert len((await ac.get(f"/api/exams/{exam}/grades", headers=h)).json()) == 2
        assert len((await ac.get("/api/fees/invoices", headers=a)).json()) == 2
        assert (await ac.get("/api/teachers", headers=t)).status_code == 200
        assert (await ac.get("/api/users", headers=a)).status_code == 200
        assert (await ac.get("/api/timetable/workload", headers=a)).status_code == 200

        # Student: own record only, in every view.
        studs = (await ac.get("/api/students", headers=s1)).json()
        assert [x["id"] for x in studs] == [p["s1"]]
        att = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date=2030-01-01", headers=s1)).json()
        assert [x["student_id"] for x in att] == [p["s1"]]
        assert "s2 private remark" not in str(att)
        grades = (await ac.get(f"/api/exams/{exam}/grades", headers=s1)).json()
        assert [x["student_id"] for x in grades] == [p["s1"]]
        inv = (await ac.get("/api/fees/invoices", headers=s1)).json()
        assert [x["student_id"] for x in inv] == [p["s1"]]
        # Asking for someone else's invoice by id still returns nothing of theirs.
        assert (await ac.get(f"/api/fees/invoices?student_id={p['s2']}", headers=s1)).json() == []
        # Staff contact list and directory are closed to students.
        assert (await ac.get("/api/users", headers=s1)).status_code == 403
        assert (await ac.get("/api/teachers", headers=s1)).status_code == 403
        assert (await ac.get("/api/timetable/workload", headers=s1)).status_code == 403


@pytest.mark.asyncio
async def test_parent_sees_only_explicitly_linked_children_and_fails_closed():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a, cid, exam, p = await _build(ac)
        async with AsyncSessionLocal() as db:
            s1 = (await db.execute(select(StudentProfile).where(StudentProfile.id == p["s1"]))).scalar_one()
            role = (await db.execute(select(Role).where(Role.organization_id == s1.organization_id, Role.key == "parent"))).scalar_one()
            for email in ("linked@priva.example.com", "unlinked@priva.example.com"):
                db.add(User(organization_id=s1.organization_id, campus_id=s1.campus_id, role_id=role.id, email=email,
                            hashed_password=get_password_hash("parent-long-pass"), full_name=email.split("@")[0],
                            user_type="parent", is_active=True))
            await db.flush()
            linked = (await db.execute(select(User).where(User.email == "linked@priva.example.com"))).scalar_one()
            s1.parent_user_id = linked.id
            # The unlinked parent shares the child's parent_email, which must not create a link.
            s1.parent_email = "unlinked@priva.example.com"
            await db.commit()

        linked_h = await _login(ac, "priva", "linked@priva.example.com", "parent-long-pass")
        unlinked_h = await _login(ac, "priva", "unlinked@priva.example.com", "parent-long-pass")

        # Linked parent: the child s1 only, never s2.
        assert [x["id"] for x in (await ac.get("/api/students", headers=linked_h)).json()] == [p["s1"]]
        att = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date=2030-01-01", headers=linked_h)).json()
        assert [x["student_id"] for x in att] == [p["s1"]]
        assert [x["student_id"] for x in (await ac.get(f"/api/exams/{exam}/grades", headers=linked_h)).json()] == [p["s1"]]
        assert [x["student_id"] for x in (await ac.get("/api/fees/invoices", headers=linked_h)).json()] == [p["s1"]]

        # Unlinked parent (even with a matching parent_email): nothing.
        assert (await ac.get("/api/students", headers=unlinked_h)).json() == []
        assert (await ac.get(f"/api/attendance/class?class_id={cid}&att_date=2030-01-01", headers=unlinked_h)).json() == []
        assert (await ac.get(f"/api/exams/{exam}/grades", headers=unlinked_h)).json() == []
        assert (await ac.get("/api/fees/invoices", headers=unlinked_h)).json() == []
        assert (await ac.get("/api/users", headers=unlinked_h)).status_code == 403


@pytest.mark.asyncio
async def test_parent_and_student_roles_cannot_be_widened_by_permissions():
    """A broad permission on the parent or student role must not open the directory.

    The restriction is a role rule, so even a parent or student role that carries
    students.view, attendance.manage, exams.grade and fees.manage sees only its own
    linked records. Staff behaviour is unchanged.
    """
    wide = ["students.view", "students.manage", "attendance.mark", "attendance.manage",
            "exams.grade", "exams.manage", "fees.manage", "fees.collect", "reports.view"]
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a, cid, exam, p = await _build(ac)
        async with AsyncSessionLocal() as db:
            s1 = (await db.execute(select(StudentProfile).where(StudentProfile.id == p["s1"]))).scalar_one()
            parent_role = (await db.execute(select(Role).where(Role.organization_id == s1.organization_id, Role.key == "parent"))).scalar_one()
            student_role = (await db.execute(select(Role).where(Role.organization_id == s1.organization_id, Role.key == "student"))).scalar_one()
            parent_role.permissions = list(dict.fromkeys(list(parent_role.permissions or []) + wide))
            student_role.permissions = list(dict.fromkeys(list(student_role.permissions or []) + wide))
            parent = User(organization_id=s1.organization_id, campus_id=s1.campus_id, role_id=parent_role.id,
                          email="wideparent@priva.example.com", hashed_password=get_password_hash("parent-long-pass"),
                          full_name="wide parent", user_type="parent", is_active=True)
            db.add(parent)
            await db.flush()
            s1.parent_user_id = parent.id
            await db.commit()

        parent_h = await _login(ac, "priva", "wideparent@priva.example.com", "parent-long-pass")
        student_h = await _login(ac, "priva", "s1@priva.example.com", "another-long-pass")

        for h in (parent_h, student_h):
            assert [x["id"] for x in (await ac.get("/api/students", headers=h)).json()] == [p["s1"]]
            att = (await ac.get(f"/api/attendance/class?class_id={cid}&att_date=2030-01-01", headers=h)).json()
            assert [x["student_id"] for x in att] == [p["s1"]]
            assert [x["student_id"] for x in (await ac.get(f"/api/exams/{exam}/grades", headers=h)).json()] == [p["s1"]]
            assert [x["student_id"] for x in (await ac.get("/api/fees/invoices", headers=h)).json()] == [p["s1"]]
            assert (await ac.get(f"/api/fees/invoices?student_id={p['s2']}", headers=h)).json() == []

        # Staff with the same permissions still see everyone.
        assert len((await ac.get("/api/students", headers=a)).json()) == 2
