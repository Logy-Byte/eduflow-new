"""Platform-admin API: only platform admins can use it; suspend cuts off existing sessions; nothing is deleted."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import select, update

from main import app
from app.core.config import settings
from app.core.db import AsyncSessionLocal, Base, engine
from app.core.security import create_handoff_token, create_refresh_token
from app.models import ActivityLog, Organization, User
from app.seed import ensure_default_plans

PASS = "a-long-enough-pass"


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


def _h(token):
    return {"Authorization": f"Bearer {token}"}


async def _school(ac, slug, name=None):
    email = f"admin@{slug}.example.com"
    r = await ac.post("/api/auth/register-school", json={
        "school_name": name or f"{slug} School", "admin_name": "Owner",
        "admin_email": email, "admin_password": PASS, "desired_subdomain": slug,
    })
    assert r.status_code == 200
    return email


async def _login(ac, email, slug):
    r = await ac.post("/api/auth/login", json={"email": email, "password": PASS}, headers={"X-Tenant-Slug": slug})
    return r


async def _make_platform_admin(email):
    async with AsyncSessionLocal() as s:
        await s.execute(update(User).where(User.email == email).values(is_platform_admin=True))
        await s.commit()


async def _two_schools(ac, monkeypatch=None):
    staff = await _school(ac, "staffco", "Staff Co")
    victim = await _school(ac, "victim", "Victim School")
    await _make_platform_admin(staff)
    if monkeypatch is not None:
        monkeypatch.setattr(settings, "PLATFORM_ADMIN_EMAILS", [staff])
    admin_tok = (await _login(ac, staff, "staffco")).json()["access_token"]
    victim_tok = (await _login(ac, victim, "victim")).json()["access_token"]
    async with AsyncSessionLocal() as s:
        vid = (await s.execute(select(Organization.id).where(Organization.slug == "victim"))).scalar_one()
        sid = (await s.execute(select(Organization.id).where(Organization.slug == "staffco"))).scalar_one()
    return admin_tok, victim, victim_tok, vid, sid


@pytest.mark.asyncio
async def test_requires_login_and_platform_admin():
    async with _client() as ac:
        owner = await _school(ac, "plainco")
        tok = (await _login(ac, owner, "plainco")).json()["access_token"]
        assert (await ac.get("/api/platform/organizations")).status_code == 401
        for method, url in (("get", "/api/platform/organizations"), ("get", "/api/platform/organizations/1"),
                            ("post", "/api/platform/organizations/1/suspend"),
                            ("post", "/api/platform/organizations/1/reactivate")):
            r = await getattr(ac, method)(url, headers=_h(tok))
            assert r.status_code == 403, url
        # the school owner is still active and untouched
        assert (await ac.get("/api/auth/me", headers=_h(tok))).status_code == 200


@pytest.mark.asyncio
async def test_list_get_search_and_no_secrets(monkeypatch):
    async with _client() as ac:
        admin_tok, victim, _, vid, _ = await _two_schools(ac, monkeypatch)
        r = await ac.get("/api/platform/organizations", headers=_h(admin_tok))
        assert r.status_code == 200
        body = r.json()
        assert body["total"] == 2 and {i["slug"] for i in body["items"]} == {"staffco", "victim"}
        item = next(i for i in body["items"] if i["slug"] == "victim")
        assert item["is_active"] is True and item["subscription_status"] == "trial"
        assert item["user_counts"].get("owner") == 1
        assert "password" not in r.text.lower() and "hashed" not in r.text.lower()
        s = await ac.get("/api/platform/organizations", params={"search": "VICT"}, headers=_h(admin_tok))
        assert [i["slug"] for i in s.json()["items"]] == ["victim"]
        one = await ac.get(f"/api/platform/organizations/{vid}", headers=_h(admin_tok))
        assert one.status_code == 200 and one.json()["slug"] == "victim"
        assert (await ac.get("/api/platform/organizations/99999", headers=_h(admin_tok))).status_code == 404


@pytest.mark.asyncio
async def test_suspend_cuts_off_existing_sessions_and_reactivate_restores(monkeypatch):
    async with _client() as ac:
        admin_tok, victim, victim_tok, vid, _ = await _two_schools(ac, monkeypatch)
        assert (await ac.get("/api/auth/me", headers=_h(victim_tok))).status_code == 200
        r = await ac.post(f"/api/platform/organizations/{vid}/suspend", headers=_h(admin_tok))
        assert r.status_code == 200 and r.json()["is_active"] is False and r.json()["changed"] is True
        # the session that existed before the suspension stops working on its next request
        old = await ac.get("/api/auth/me", headers=_h(victim_tok))
        assert old.status_code == 403 and "suspended" in old.json()["detail"].lower()
        # a new sign-in is refused
        assert (await _login(ac, victim, "victim")).status_code == 403
        # refresh and handoff tokens are not accepted as access tokens
        for tok in (create_refresh_token({"sub": "1", "org_id": vid}), create_handoff_token(1, vid)):
            assert (await ac.get("/api/auth/me", headers=_h(tok))).status_code == 401
        # suspending twice changes nothing
        again = await ac.post(f"/api/platform/organizations/{vid}/suspend", headers=_h(admin_tok))
        assert again.status_code == 200 and again.json()["changed"] is False
        # reactivate: same old token works again, and sign-in works
        back = await ac.post(f"/api/platform/organizations/{vid}/reactivate", headers=_h(admin_tok))
        assert back.json()["is_active"] is True and back.json()["changed"] is True
        assert (await ac.get("/api/auth/me", headers=_h(victim_tok))).status_code == 200
        assert (await _login(ac, victim, "victim")).status_code == 200
        # data was kept the whole time and the changes were written to the audit trail
        async with AsyncSessionLocal() as s:
            assert (await s.execute(select(User).where(User.email == victim))).scalar_one() is not None
            actions = [a for (a,) in (await s.execute(
                select(ActivityLog.action).where(ActivityLog.organization_id == vid).order_by(ActivityLog.id)
            )).all()]
        assert actions == ["platform.school_suspended", "platform.school_reactivated"]


@pytest.mark.asyncio
async def test_cannot_suspend_own_school_and_cannot_delete(monkeypatch):
    async with _client() as ac:
        admin_tok, _, _, vid, sid = await _two_schools(ac, monkeypatch)
        r = await ac.post(f"/api/platform/organizations/{sid}/suspend", headers=_h(admin_tok))
        assert r.status_code == 400
        assert (await ac.get("/api/auth/me", headers=_h(admin_tok))).status_code == 200
        # there is no delete route
        assert (await ac.delete(f"/api/platform/organizations/{vid}", headers=_h(admin_tok))).status_code == 405
        assert (await ac.get(f"/api/platform/organizations/{vid}", headers=_h(admin_tok))).status_code == 200


@pytest.mark.asyncio
async def test_flag_alone_or_allow_list_alone_is_not_enough(monkeypatch):
    async with _client() as ac:
        staff = await _school(ac, "staffco", "Staff Co")
        other = await _school(ac, "otherco", "Other Co")
        await _make_platform_admin(staff)
        flagged = (await _login(ac, staff, "staffco")).json()["access_token"]
        listed = (await _login(ac, other, "otherco")).json()["access_token"]
        # flag set in the database, but the allow-list is empty (the default): refused
        assert settings.platform_admin_emails == set()
        assert (await ac.get("/api/platform/organizations", headers=_h(flagged))).status_code == 403
        # on the allow-list but without the database flag: refused
        monkeypatch.setattr(settings, "PLATFORM_ADMIN_EMAILS", [other.upper()])
        assert (await ac.get("/api/platform/organizations", headers=_h(listed))).status_code == 403
        assert (await ac.get("/api/platform/organizations", headers=_h(flagged))).status_code == 403
        # both: allowed (the email match ignores case and spaces)
        monkeypatch.setattr(settings, "PLATFORM_ADMIN_EMAILS", [f" {staff.upper()} "])
        assert (await ac.get("/api/platform/organizations", headers=_h(flagged))).status_code == 200
