"""Tests for registration-level DNS/subdomain validation and settings custom domain management."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.core.dns import normalize_custom_domain, validate_subdomain
from app.seed import ensure_default_plans


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


def test_subdomain_and_custom_domain_helpers():
    assert validate_subdomain("GreenWood-01") == "greenwood-01"
    with pytest.raises(ValueError):
        validate_subdomain("www")
    with pytest.raises(ValueError):
        validate_subdomain("a--b")

    assert normalize_custom_domain("https://Portal.MySchool.edu/") == "portal.myschool.edu"
    assert normalize_custom_domain("") is None
    with pytest.raises(ValueError):
        normalize_custom_domain("127.0.0.1")
    with pytest.raises(ValueError):
        normalize_custom_domain("school.eduflow.logybyte.in")


@pytest.mark.asyncio
async def test_registration_and_settings_dns_flow(monkeypatch):
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        # 1. Subdomain availability checks
        ok_check = await ac.get("/api/auth/check-subdomain", params={"subdomain": "oakridge"})
        assert ok_check.status_code == 200
        assert ok_check.json()["available"] is True

        reserved_check = await ac.get("/api/auth/check-subdomain", params={"subdomain": "api"})
        assert reserved_check.status_code == 200
        assert reserved_check.json()["available"] is False

        # 2. Registration rejects reserved subdomain
        bad_reg = await ac.post("/api/auth/register-school", json={
            "school_name": "API School",
            "admin_name": "Admin",
            "admin_email": "admin@apischool.example.com",
            "admin_password": "a-long-enough-pass",
            "desired_subdomain": "api",
        })
        assert bad_reg.status_code == 422

        # 3. Registration succeeds with custom_domain
        reg = await ac.post("/api/auth/register-school", json={
            "school_name": "Oakridge Academy",
            "admin_name": "Principal Oak",
            "admin_email": "owner@oakridge.example.com",
            "admin_password": "a-long-enough-pass",
            "desired_subdomain": "oakridge",
            "custom_domain": "portal.oakridge.edu",
        })
        assert reg.status_code == 200, reg.text
        body = reg.json()
        assert body["slug"] == "oakridge"
        assert body["dns"]["custom_domain"] == "portal.oakridge.edu"
        assert body["dns"]["dns_verified"] is False
        assert body["dns"]["txt_value"].startswith("eduflow-verify=")

        # 4. Duplicate explicit subdomain returns 409
        dup_sub = await ac.post("/api/auth/register-school", json={
            "school_name": "Oakridge Copy",
            "admin_name": "Admin",
            "admin_email": "copy@oakridge.example.com",
            "admin_password": "a-long-enough-pass",
            "desired_subdomain": "oakridge",
        })
        assert dup_sub.status_code == 409

        # 5. Login and inspect /organization/dns
        login = await ac.post(
            "/api/auth/login",
            json={"email": "owner@oakridge.example.com", "password": "a-long-enough-pass"},
            headers={"X-Tenant-Slug": "oakridge"},
        )
        assert login.status_code == 200
        token = login.json()["access_token"]
        headers = {"Authorization": f"Bearer {token}", "X-Tenant-Slug": "oakridge"}

        dns_get = await ac.get("/api/organization/dns", headers=headers)
        assert dns_get.status_code == 200
        assert dns_get.json()["custom_domain"] == "portal.oakridge.edu"

        # 6. Verify DNS with mocked verifier
        async def _fake_verify(custom_domain, expected_cname, expected_txt):
            return {
                "verified": True,
                "cname_ok": True,
                "ip_match": False,
                "routing_ok": True,
                "txt_ok": True,
                "cname_records": [expected_cname],
                "resolved_ips": [],
                "message": f"DNS verified for {custom_domain}.",
            }

        monkeypatch.setattr("app.api.organization.verify_domain_dns", _fake_verify)
        verify_res = await ac.post("/api/organization/dns/verify", headers=headers)
        assert verify_res.status_code == 200, verify_res.text
        assert verify_res.json()["dns_verified"] is True

        # 7. Verified custom domain resolves tenant on /api/auth/tenant-context and /api/classes via X-Tenant-Host
        ctx_res = await ac.get(
            "/api/auth/tenant-context",
            headers={"X-Tenant-Host": "portal.oakridge.edu"},
        )
        assert ctx_res.status_code == 200
        assert ctx_res.json()["scoped"] is True
        assert ctx_res.json()["mode"] == "custom_domain"
        assert ctx_res.json()["slug"] == "oakridge"

        classes_res = await ac.get(
            "/api/classes",
            headers={"Authorization": f"Bearer {token}", "X-Tenant-Host": "portal.oakridge.edu"},
        )
        assert classes_res.status_code == 200
        assert classes_res.json() == []

        # 8. Clear custom domain
        clear_res = await ac.put(
            "/api/organization/dns",
            json={"custom_domain": None},
            headers=headers,
        )
        assert clear_res.status_code == 200
        assert clear_res.json()["custom_domain"] is None
        assert clear_res.json()["dns_verified"] is False
