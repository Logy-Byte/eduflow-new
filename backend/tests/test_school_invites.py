"""School creation by a platform admin + owner invites: the owner sets their own password from a single-use link."""
import hashlib
import importlib
from datetime import datetime, timedelta, timezone

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport
from sqlalchemy import inspect, select, text, update

from main import app
from app.core.config import settings
from app.core.db import AsyncSessionLocal, Base, engine
from app.models import ActivityLog, Organization, Plan, User
from app.models.models import SchoolInvite
from app.seed import ensure_default_plans

# the package re-exports the client instance under the same name, so load the module explicitly
email_module = importlib.import_module("app.core.notifications.email_service")

PASS = "a-long-enough-pass"
NEW_PASS = "owner-chosen-secret-1"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


@pytest.fixture
def sent(monkeypatch):
    """Replace the mail client: nothing leaves the test process. Records each call."""
    calls = []

    async def fake(self, template_key, to_email, context, idempotency_key=None):
        calls.append({"template_key": template_key, "to": to_email, "context": context})
        return True

    monkeypatch.setattr(email_module.EmailService, "send_email", fake)
    return calls


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


def _h(token):
    return {"Authorization": f"Bearer {token}"}


async def _admin(ac, monkeypatch):
    email = "staff@staffco.example.com"
    r = await ac.post("/api/auth/register-school", json={
        "school_name": "Staff Co", "admin_name": "Staff", "admin_email": email,
        "admin_password": PASS, "desired_subdomain": "staffco",
    })
    assert r.status_code == 200
    async with AsyncSessionLocal() as s:
        await s.execute(update(User).where(User.email == email).values(is_platform_admin=True))
        await s.commit()
    monkeypatch.setattr(settings, "PLATFORM_ADMIN_EMAILS", [email])
    r = await ac.post("/api/auth/login", json={"email": email, "password": PASS}, headers={"X-Tenant-Slug": "staffco"})
    return r.json()["access_token"]


async def _plan_id():
    async with AsyncSessionLocal() as s:
        return (await s.execute(select(Plan.id).where(Plan.is_active == True).order_by(Plan.id))).scalars().first()  # noqa: E712


async def _body(**over):
    b = {"school_name": "Audit Test School", "subdomain": "audit-test", "institution_type": "k12_school",
         "owner_name": "Test Owner", "owner_email": "owner@audit-test.example.com",
         "plan_id": await _plan_id(), "trial_days": 7, "send_invite_email": True, "invite_valid_hours": 48}
    b.update(over)
    return b


def _token(sent):
    links = [c["context"]["login_url"] for c in sent if "/api/invite#" in str(c["context"].get("login_url"))]
    assert len(links) >= 1
    return links[-1].rsplit("#", 1)[1]


async def _acc(ac, token, password):
    return await ac.post("/api/invite/accept", json={"token": token, "password": password})


async def _chk(ac, token):
    return await ac.post("/api/invite/check", json={"token": token})


async def _login(ac, email, slug, password):
    return await ac.post("/api/auth/login", json={"email": email, "password": password}, headers={"X-Tenant-Slug": slug})


@pytest.mark.asyncio
async def test_only_platform_admin_can_create(sent, monkeypatch):
    async with _client() as ac:
        body = await _body()
        assert (await ac.post("/api/platform/organizations", json=body)).status_code == 401
        r = await ac.post("/api/auth/register-school", json={
            "school_name": "Plain School", "admin_name": "Plain Owner", "admin_email": "p@plain.example.com",
            "admin_password": PASS, "desired_subdomain": "plain"})
        assert r.status_code == 200
        tok = (await _login(ac, "p@plain.example.com", "plain", PASS)).json()["access_token"]
        assert (await ac.post("/api/platform/organizations", json=body, headers=_h(tok))).status_code == 403
    async with AsyncSessionLocal() as s:
        assert (await s.execute(select(Organization).where(Organization.slug == "audit-test"))).first() is None


@pytest.mark.asyncio
async def test_create_then_owner_sets_own_password(sent, monkeypatch):
    async with _client() as ac:
        admin = await _admin(ac, monkeypatch)
        sent.clear()
        r = await ac.post("/api/platform/organizations", json=await _body(), headers=_h(admin))
        assert r.status_code == 201, r.text
        out = r.json()
        assert out["slug"] == "audit-test" and out["owner_password_set"] is False and out["invite_email_sent"] is True
        token = _token(sent)
        assert len(sent) == 1 and sent[0]["template_key"] == "school_owner_invite"
        assert sent[0]["to"] == "owner@audit-test.example.com"
        # the token is only in the email: not in the API response, the database or the activity log
        assert token not in r.text
        async with AsyncSessionLocal() as s:
            inv = (await s.execute(select(SchoolInvite))).scalars().one()
            assert inv.token_hash == hashlib.sha256(token.encode()).hexdigest() and token not in inv.token_hash
            logs = (await s.execute(select(ActivityLog.action, ActivityLog.details))).all()
            assert "platform.school_created" in [a for a, _ in logs]
            assert token not in str(logs)
            owner = (await s.execute(select(User).where(User.email == "owner@audit-test.example.com"))).scalar_one()
            assert owner.user_type == "owner" and owner.is_platform_admin is False
        # before accepting, nobody can sign in as the owner, with any password
        for pw in ("", PASS, NEW_PASS, "!pending-invite"):
            assert (await _login(ac, "owner@audit-test.example.com", "audit-test", pw)).status_code in (400, 401, 422)
        page = await ac.get("/api/invite")
        assert page.status_code == 200 and token not in page.text and "Audit Test School" not in page.text
        chk = await _chk(ac, token)
        assert chk.status_code == 200 and chk.json() == {"school": "Audit Test School", "email": "owner@audit-test.example.com"}
        assert page.headers["cache-control"] == "no-store" and page.headers["referrer-policy"] == "no-referrer"
        ok = await _acc(ac, token, NEW_PASS)
        assert ok.status_code == 200 and ok.json()["login_url"] == f"{settings.tenant_url('audit-test')}/login"
        assert NEW_PASS not in ok.text
        login = await _login(ac, "owner@audit-test.example.com", "audit-test", NEW_PASS)
        assert login.status_code == 200 and "access_token" in login.json()
        # single use
        assert (await _acc(ac, token, "another-secret-22")).status_code == 400
        assert (await _chk(ac, token)).status_code == 400
        assert (await _login(ac, "owner@audit-test.example.com", "audit-test", "another-secret-22")).status_code != 200


@pytest.mark.asyncio
async def test_bad_expired_and_short_password(sent, monkeypatch):
    async with _client() as ac:
        admin = await _admin(ac, monkeypatch)
        sent.clear()
        assert (await ac.post("/api/platform/organizations", json=await _body(), headers=_h(admin))).status_code == 201
        token = _token(sent)
        assert (await _acc(ac, "x" * 43, NEW_PASS)).status_code == 400
        assert (await _chk(ac, "x" * 43)).status_code == 400
        for bad in ("short", "A" * 200):
            assert (await _acc(ac, bad, NEW_PASS)).status_code == 422
            assert (await _chk(ac, bad)).status_code == 422
        # a too-short password is refused without using up the link
        assert (await _acc(ac, token, "short")).status_code == 422
        assert (await _chk(ac, token)).status_code == 200
        # expired
        async with AsyncSessionLocal() as s:
            await s.execute(update(SchoolInvite).values(expires_at=datetime.now(timezone.utc) - timedelta(minutes=1)))
            await s.commit()
        assert (await _acc(ac, token, NEW_PASS)).status_code == 400
        assert (await _chk(ac, token)).status_code == 400
        assert (await _login(ac, "owner@audit-test.example.com", "audit-test", NEW_PASS)).status_code != 200


@pytest.mark.asyncio
async def test_new_invite_replaces_old_and_cannot_hijack_used_account(sent, monkeypatch):
    async with _client() as ac:
        admin = await _admin(ac, monkeypatch)
        sent.clear()
        r = await ac.post("/api/platform/organizations", json=await _body(), headers=_h(admin))
        oid, first = r.json()["id"], _token(sent)
        sent.clear()
        rs = await ac.post(f"/api/platform/organizations/{oid}/invite", json={"invite_valid_hours": 24}, headers=_h(admin))
        assert rs.status_code == 200 and rs.json()["invite_email_sent"] is True
        second = _token(sent)
        assert second != first
        assert (await _acc(ac, first, NEW_PASS)).status_code == 400
        assert (await _acc(ac, second, NEW_PASS)).status_code == 200
        # once the owner has a password, an invite can never be issued again
        again = await ac.post(f"/api/platform/organizations/{oid}/invite", json={"invite_valid_hours": 24}, headers=_h(admin))
        assert again.status_code == 409
        # and the route needs a platform admin
        assert (await ac.post(f"/api/platform/organizations/{oid}/invite", json={"invite_valid_hours": 24})).status_code == 401


@pytest.mark.asyncio
async def test_validation_and_no_email_when_off(sent, monkeypatch):
    async with _client() as ac:
        admin = await _admin(ac, monkeypatch)
        sent.clear()
        post = lambda b: ac.post("/api/platform/organizations", json=b, headers=_h(admin))
        assert (await post(await _body(subdomain="www"))).status_code == 422
        assert (await post(await _body(subdomain="Bad_Name"))).status_code == 422
        assert (await post(await _body(subdomain="a--b"))).status_code == 422
        assert (await post(await _body(plan_id=999999))).status_code == 422
        assert (await post(await _body(trial_days=0))).status_code == 422
        assert (await post(await _body(owner_email="not-an-email"))).status_code == 422
        incomplete = await _body()
        del incomplete["trial_days"]
        assert (await post(incomplete)).status_code == 422
        incomplete = await _body()
        del incomplete["plan_id"]
        assert (await post(incomplete)).status_code == 422
        assert (await post(await _body(subdomain="staffco"))).status_code == 409
        assert sent == []
        r = await post(await _body(send_invite_email=False))
        assert r.status_code == 201 and r.json()["invite_email_sent"] is None
        assert sent == []
        async with AsyncSessionLocal() as s:
            assert (await s.execute(select(SchoolInvite))).first() is None


@pytest.mark.asyncio
async def test_failed_send_is_reported_and_suspended_school_link_dies(sent, monkeypatch):
    async with _client() as ac:
        admin = await _admin(ac, monkeypatch)
        sent.clear()
        r = await ac.post("/api/platform/organizations", json=await _body(), headers=_h(admin))
        oid, token = r.json()["id"], _token(sent)
        s_ = await ac.post(f"/api/platform/organizations/{oid}/suspend", headers=_h(admin))
        assert s_.status_code == 200
        assert (await _acc(ac, token, NEW_PASS)).status_code == 400
        # mail service failure: the school still exists and the response says the email did not go
        async def boom(self, *a, **k):
            raise RuntimeError("mail down")
        monkeypatch.setattr(email_module.EmailService, "send_email", boom)
        r2 = await ac.post("/api/platform/organizations", json=await _body(subdomain="second", owner_email="o2@second.example.com"), headers=_h(admin))
        assert r2.status_code == 201 and r2.json()["invite_email_sent"] is False
        async with AsyncSessionLocal() as s:
            acts = (await s.execute(select(ActivityLog.action))).scalars().all()
            assert "platform.owner_invite_failed" in acts


@pytest.mark.asyncio
async def test_existing_database_gets_the_new_table_without_touching_data(sent, monkeypatch):
    """Deploy runs migrate.py (create_all, then alembic). A database from before this change has no
    school_invites table: create_all must add it and leave every existing row alone."""
    async with _client() as ac:
        await ac.post("/api/auth/register-school", json={
            "school_name": "Old School", "admin_name": "Old Owner", "admin_email": "old@old.example.com",
            "admin_password": PASS, "desired_subdomain": "oldschool"})
    async with engine.begin() as conn:
        await conn.execute(text("DROP TABLE school_invites"))
        assert "school_invites" not in await conn.run_sync(lambda c: inspect(c).get_table_names())
        await conn.run_sync(Base.metadata.create_all)
        assert "school_invites" in await conn.run_sync(lambda c: inspect(c).get_table_names())
        await conn.run_sync(Base.metadata.create_all)  # running again changes nothing
    async with AsyncSessionLocal() as s:
        assert (await s.execute(select(Organization.slug))).scalars().all() == ["oldschool"]
        assert (await s.execute(select(User.email))).scalars().all() == ["old@old.example.com"]


@pytest.mark.asyncio
async def test_missing_invite_template_fails_closed(sent, monkeypatch):
    """No silent fallback to another template: the school is created, the response and the log say the email did not go."""
    async with _client() as ac:
        admin = await _admin(ac, monkeypatch)
        sent.clear()
        monkeypatch.setattr(email_module.email_service, "templates", {})
        r = await ac.post("/api/platform/organizations", json=await _body(), headers=_h(admin))
        assert r.status_code == 201 and r.json()["invite_email_sent"] is False
        assert sent == []
        async with AsyncSessionLocal() as s:
            assert "platform.owner_invite_failed" in (await s.execute(select(ActivityLog.action))).scalars().all()
