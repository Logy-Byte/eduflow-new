"""Dashboard head counts are staff data: student and parent get null, staff keep real numbers.

Everything exists only inside this test run, on a throwaway database.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import AsyncSessionLocal, Base, engine
from app.core.security import get_password_hash
from app.models import Role, StudentProfile, User
from sqlalchemy import select
from tests.test_tenant_isolation import _school
from tests.test_chat_privacy import _login

COUNTS = ("total_students", "total_teachers", "total_classes")
FEES = ("total_billed", "total_collected", "fee_collection_percent")


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _kpis(ac, h):
    r = await ac.get("/api/dashboard/overview", headers=h)
    assert r.status_code == 200, r.text
    return r.json()["kpis"]


@pytest.mark.asyncio
async def test_student_and_parent_get_no_school_counts_staff_do():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "dcnt")
        cid = (await ac.post("/api/classes", json={"name": "Dc-Class", "section": "A"}, headers=a)).json()["id"]
        r = await ac.post("/api/students", json={"full_name": "Dc One", "email": "s1@dcnt.example.com", "class_id": cid,
                                                  "password": "another-long-pass", "parent_phone": "000-000"}, headers=a)
        assert r.status_code == 200, r.text
        pid = r.json()["id"]
        t = await ac.post("/api/teachers", json={"full_name": "Dc Teacher", "email": "t@dcnt.example.com",
                                                 "password": "teacher-long-pass"}, headers=a)
        assert t.status_code == 200, t.text
        async with AsyncSessionLocal() as db:
            s1 = (await db.execute(select(StudentProfile).where(StudentProfile.id == pid))).scalar_one()
            role = (await db.execute(select(Role).where(Role.organization_id == s1.organization_id, Role.key == "parent"))).scalar_one()
            db.add(User(organization_id=s1.organization_id, campus_id=s1.campus_id, role_id=role.id, email="p@dcnt.example.com",
                        hashed_password=get_password_hash("parent-long-pass"), full_name="Dc Parent",
                        user_type="parent", is_active=True))
            await db.commit()

        student = await _login(ac, "dcnt", "s1@dcnt.example.com", "another-long-pass")
        parent = await _login(ac, "dcnt", "p@dcnt.example.com", "parent-long-pass")
        teacher = await _login(ac, "dcnt", "t@dcnt.example.com", "teacher-long-pass")

        for h in (student, parent):
            k = await _kpis(ac, h)
            for key in COUNTS + FEES:
                assert k[key] is None, key

        # Staff keep the real numbers.
        for h in (a, teacher):
            k = await _kpis(ac, h)
            assert k["total_students"] == 1
            assert k["total_teachers"] >= 1
            assert k["total_classes"] >= 1
        # Financial logic preserved: owner still gets numbers, teacher (no fees.view) still null.
        assert (await _kpis(ac, a))["total_billed"] == 0.0
        assert (await _kpis(ac, teacher))["total_billed"] is None
