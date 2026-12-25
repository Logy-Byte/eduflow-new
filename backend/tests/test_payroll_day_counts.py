"""A payslip's day counts must add up to the month, even when leave spans months."""
import pytest
import pytest_asyncio
from datetime import date
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.models import LeaveRequest, Role, StaffAttendance, StaffSalaryStructure, User
from app.seed import ensure_default_plans

SLUG = "paydays"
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
        "school_name": "Days School", "admin_name": "Days Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


async def _teacher_with_structure():
    async with AsyncSessionLocal() as db:
        admin = (await db.execute(select(User).where(User.email == EMAIL))).scalars().first()
        roles = (await db.execute(select(Role).where(Role.organization_id == admin.organization_id))).scalars().all()
        role = next((r for r in roles if "Teacher" in (r.name or "")), roles[0])
        teacher = User(organization_id=admin.organization_id, role_id=role.id,
                       email="teacher@paydays.example.com", hashed_password="x",
                       full_name="Day Count Teacher", user_type="teacher", is_active=True)
        db.add(teacher)
        await db.commit()
        await db.refresh(teacher)
        db.add(StaffSalaryStructure(organization_id=admin.organization_id, user_id=teacher.id,
                                    staff_category="teaching", basic_salary=26000.0, hra=0.0,
                                    allowances={}, deductions={}, is_active=True))
        await db.commit()
        return admin.organization_id, teacher.id


def _days(payslip):
    return (payslip["working_days"], payslip["present_days"],
            payslip["paid_leave_days"], payslip["unpaid_leave_days"])


@pytest.mark.asyncio
async def test_leave_spanning_two_months_is_counted_once_and_days_add_up():
    async with _client() as ac:
        h = await _school(ac)
        org_id, teacher_id = await _teacher_with_structure()

        async with AsyncSessionLocal() as db:
            # 20 Dec 2026 - 10 Jan 2027, recorded as 22 days.
            db.add(LeaveRequest(organization_id=org_id, applicant_user_id=teacher_id,
                                applicant_type="teacher", leave_type="CL",
                                start_date=date(2026, 12, 20), end_date=date(2027, 1, 10),
                                total_days=22.0, reason="travel", status="approved"))
            await db.commit()

        for month, expected_leave in (("2026-12", 12.0), ("2027-01", 10.0)):
            made = await ac.post("/api/payroll/generate",
                                 json={"month": month, "working_days": 26}, headers=h)
            assert made.status_code == 200, made.text
            slips = (await ac.get(f"/api/payroll/payslips?month={month}", headers=h)).json()
            slip = next(s for s in slips if s["user_id"] == teacher_id)
            working, present, paid_leave, unpaid = _days(slip)
            # Only the part of the leave inside that month counts.
            assert paid_leave == expected_leave, (month, slip)
            # And the three day counts always add up to the working days on the sheet.
            assert round(present + paid_leave + unpaid, 2) == working, (month, slip)


@pytest.mark.asyncio
async def test_absences_and_leave_cannot_exceed_the_month():
    async with _client() as ac:
        h = await _school(ac)
        org_id, teacher_id = await _teacher_with_structure()

        async with AsyncSessionLocal() as db:
            # A long medical leave plus absences: more days off than the month has.
            db.add(LeaveRequest(organization_id=org_id, applicant_user_id=teacher_id,
                                applicant_type="teacher", leave_type="ML",
                                start_date=date(2027, 2, 1), end_date=date(2027, 3, 31),
                                total_days=59.0, reason="medical", status="approved"))
            for day in range(1, 9):
                db.add(StaffAttendance(organization_id=org_id, user_id=teacher_id,
                                       date=date(2027, 2, day), staff_category="teaching",
                                       status="absent"))
            await db.commit()

        made = await ac.post("/api/payroll/generate", json={"month": "2027-02", "working_days": 26}, headers=h)
        assert made.status_code == 200, made.text
        slips = (await ac.get("/api/payroll/payslips?month=2027-02", headers=h)).json()
        slip = next(s for s in slips if s["user_id"] == teacher_id)
        working, present, paid_leave, unpaid = _days(slip)
        assert paid_leave <= working
        assert present >= 0
        assert round(present + paid_leave + unpaid, 2) == working, slip
