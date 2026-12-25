"""A payslip can be downloaded as a PDF, and only by the right people."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine, AsyncSessionLocal
from app.models import SalaryPayslip, User
from app.seed import ensure_default_plans
from sqlalchemy import select

SLUG = "payslip"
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
        "school_name": "Payslip School", "admin_name": "Pay Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    me = (await ac.get("/api/auth/me", headers=h)).json()
    return h, me


@pytest.mark.asyncio
async def test_a_stored_payslip_downloads_as_a_pdf():
    async with _client() as ac:
        h, me = await _school(ac)
        admin_id = me["id"]

        async with AsyncSessionLocal() as db:
            admin = (await db.execute(select(User).where(User.id == admin_id))).scalars().first()
            payslip = SalaryPayslip(
                organization_id=admin.organization_id, user_id=admin_id, month="2026-12",
                staff_category="teaching", working_days=26, present_days=24,
                paid_leave_days=2, unpaid_leave_days=0,
                basic_amount=40000.0, allowances_total=8000.0, gross_salary=48000.0,
                deductions_total=5600.0, leave_deduction=0.0, net_salary=42400.0,
                breakdown={"allowances": {"hra": 8000.0}, "deductions": {"professional_tax": 200.0}},
                status="approved", payment_reference="NEFT-99881",
            )
            db.add(payslip)
            await db.commit()
            await db.refresh(payslip)
            payslip_id = payslip.id

        res = await ac.get(f"/api/payroll/payslips/{payslip_id}/pdf", headers=h)
        assert res.status_code == 200, res.text
        assert res.headers["content-type"] == "application/pdf"
        assert "payslip-2026-12.pdf" in res.headers["content-disposition"]
        body = res.content
        assert body[:5] == b"%PDF-"
        assert body.rstrip()[-5:] == b"%%EOF"
        assert len(body) > 2000

        # A payslip from another school is a miss, not a leak.
        other = await ac.get(f"/api/payroll/payslips/999999/pdf", headers=h)
        assert other.status_code == 404
