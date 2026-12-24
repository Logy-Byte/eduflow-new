"""A third party with no account can check a certificate by its code."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "certverify"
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


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Verify School", "admin_name": "Verify Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 9", "section": "A"}, headers=h)).json()["id"]
    student = await ac.post("/api/students", json={
        "full_name": "Verified Child", "email": f"child@{SLUG}.example.com",
        "class_id": cid, "password": "another-long-pass",
        "roll_number": "7", "admission_number": "ADM-V1"}, headers=h)
    assert student.status_code == 200, student.text
    return h, student.json()["id"]


@pytest.mark.asyncio
async def test_a_stranger_can_check_a_certificate_and_sees_a_revocation():
    async with _client() as ac:
        h, student_id = await _setup(ac)

        issued = await ac.post("/api/certificates/issue", json={
            "student_id": student_id, "certificate_type": "bonafide",
            "purpose": "Bank account"}, headers=h)
        assert issued.status_code == 201, issued.text
        cert = issued.json()
        code = cert["verification_code"]

        # No token, no tenant header: exactly what a bank would send.
        checked = await ac.get(f"/api/certificates/verify/{code}")
        assert checked.status_code == 200, checked.text
        body = checked.json()
        assert body["valid"] is True
        assert body["status"] == "issued"
        assert body["recipient_name"] == "Verified Child"
        assert body["institution_name"] == "Verify School"
        assert body["certificate_number"] == cert["certificate_number"]
        assert body["certificate_type"] == "bonafide"

        # A code that was never issued is a miss, not a false pass.
        assert (await ac.get("/api/certificates/verify/not-a-real-code")).status_code == 404

        revoked = await ac.post(f"/api/certificates/{cert['id']}/revoke",
                               json={"reason": "Issued in error"}, headers=h)
        assert revoked.status_code == 200, revoked.text
        after = (await ac.get(f"/api/certificates/verify/{code}")).json()
        assert after["valid"] is False
        assert after["status"] == "revoked"
        assert after["revoked_reason"] == "Issued in error"
