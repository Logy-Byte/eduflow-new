"""Teacher substitution: cover arranged for an absent teacher, and the class told."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import AsyncSessionLocal, Base, engine
from app.seed import ensure_default_plans

SLUG = "subsch"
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
        "school_name": "Sub School", "admin_name": "Sub Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_cover_is_arranged_for_the_periods_the_teacher_would_have_taken():
    async with _client() as ac:
        h = await _school(ac)
        cid = (await ac.post("/api/classes", json={"name": "Class 7", "section": "A"}, headers=h)).json()["id"]
        me = (await ac.get("/api/auth/me", headers=h)).json()
        admin_id = me.get("id")

        # A second teacher who can cover. There is no HTTP route that creates
        # staff in this build, so the row is written directly.
        from app.models import Role, User as UserModel
        async with AsyncSessionLocal() as db:
            role = (
                await db.execute(select(Role).where(Role.organization_id == 1))
            ).scalars().first()
            cover = UserModel(
                role_id=role.id if role else None,
                organization_id=me.get("organization_id") or 1,
                full_name="Cover Teacher",
                email=f"cover@{SLUG}.example.com",
                hashed_password="x",
                user_type="teacher",
                is_active=True,
            )
            db.add(cover)
            await db.commit()
            await db.refresh(cover)
            cover_id = cover.id

        subject = await ac.post("/api/subjects", json={
            "name": "Mathematics", "code": "MTH", "class_id": cid}, headers=h)
        assert subject.status_code in (200, 201), subject.text

        # The absent teacher's Wednesday period.
        slot = await ac.post("/api/timetable", json={
            "class_id": cid, "subject_id": subject.json()["id"],
            "teacher_id": admin_id, "day_of_week": 2,
            "period_number": 3, "start_time": "10:30", "end_time": "11:15"}, headers=h)
        assert slot.status_code in (200, 201), slot.text
        slot_id = slot.json()["id"]

        # 2030-05-01 is a Wednesday.
        cover_date = "2030-05-01"
        periods = (await ac.get(
            f"/api/substitutions/absent/{admin_id}?cover_date={cover_date}", headers=h)).json()
        assert periods["teacher"]["id"] == admin_id
        assert [p["timetable_slot_id"] for p in periods["periods"]] == [slot_id]
        assert periods["periods"][0]["already_covered"] is False
        free = [t["id"] for t in periods["periods"][0]["free_teachers"]]
        assert cover_id in free and admin_id not in free

        saved = await ac.post("/api/substitutions", json={
            "absent_teacher_id": admin_id, "cover_date": cover_date,
            "reason": "Fever", "notify": True,
            "covers": [{"timetable_slot_id": slot_id, "substitute_teacher_id": cover_id}]},
            headers=h)
        assert saved.status_code == 200, saved.text
        assert saved.json()["periods_covered"] == 1 and saved.json()["notified"] is True

        listed = (await ac.get(f"/api/substitutions?cover_date={cover_date}", headers=h)).json()
        assert len(listed) == 1
        row = listed[0]
        assert row["substitute_teacher_name"] == "Cover Teacher"
        assert row["class_name"] == "Class 7 - A" and row["notified"] is True

        # The class was told: a notice went out.
        notices = (await ac.get("/api/notices", headers=h)).json()
        assert any("cover" in n["title"].lower() for n in notices)

        # The absent teacher cannot cover their own period, and cover is not doubled.
        again = await ac.post("/api/substitutions", json={
            "absent_teacher_id": admin_id, "cover_date": cover_date,
            "covers": [{"timetable_slot_id": slot_id, "substitute_teacher_id": admin_id}]},
            headers=h)
        assert again.status_code == 422
