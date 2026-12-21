"""Role create/update guards, through the real routes on the throwaway test database."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "rolflow"
ADMIN = "admin@rolflow.example.com"
APASS = "a-long-enough-pass"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _login(ac, email, password):
    return await ac.post("/api/auth/login", json={"email": email, "password": password},
                         headers={"X-Tenant-Slug": SLUG})


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Rol Flow School", "admin_name": "Rol Admin",
        "admin_email": ADMIN, "admin_password": APASS, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await _login(ac, ADMIN, APASS)
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


async def _enable_custom_roles(ac, h):
    """Roles are read-only until the school turns the switch on; these tests exercise the
    guards that hold once it is on."""
    r = await ac.patch("/api/institution-settings", json={"custom_roles_enabled": True}, headers=h)
    assert r.status_code == 200, r.text
    assert r.json()["custom_roles_enabled"] is True


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")



async def _role_id(ac, h, key):
    rs = (await ac.get("/api/users/roles", headers=h)).json()
    return next(r["id"] for r in rs if r["key"] == key)


@pytest.mark.asyncio
async def test_create_role_valid_unknown_and_duplicate():
    async with _client() as ac:
        h = await _setup(ac)
        await _enable_custom_roles(ac, h)
        ok = await ac.post("/api/users/roles", json={"name": "Desk", "key": "desk", "permissions": ["students.view"]}, headers=h)
        assert ok.status_code == 200, ok.text
        assert ok.json()["permissions"] == ["students.view"]
        bad = await ac.post("/api/users/roles", json={"name": "Bad", "key": "bad", "permissions": ["students.view", "nope.nothing"]}, headers=h)
        assert bad.status_code == 400 and "nope.nothing" in bad.json()["detail"]
        dup = await ac.post("/api/users/roles", json={"name": "Desk 2", "key": "desk", "permissions": []}, headers=h)
        assert dup.status_code == 409
        own = await ac.post("/api/users/roles", json={"name": "Fake owner", "key": "owner", "permissions": []}, headers=h)
        assert own.status_code == 409
        keys = [r["key"] for r in (await ac.get("/api/users/roles", headers=h)).json()]
        assert keys.count("desk") == 1 and "bad" not in keys


@pytest.mark.asyncio
async def test_update_role_rejects_new_unknown_keeps_valid_and_owner_protected():
    async with _client() as ac:
        h = await _setup(ac)
        await _enable_custom_roles(ac, h)
        made = await ac.post("/api/users/roles", json={
            "name": "Desk", "key": "desk", "permissions": ["students.view"]}, headers=h)
        rid = made.json()["id"]
        ok = await ac.put(f"/api/users/roles/{rid}", json={"permissions": ["dashboard.view", "students.view"]}, headers=h)
        assert ok.status_code == 200 and ok.json()["permissions"] == ["dashboard.view", "students.view"]
        bad = await ac.put(f"/api/users/roles/{rid}", json={"permissions": ["dashboard.view", "made.up"]}, headers=h)
        assert bad.status_code == 400
        after = (await ac.get("/api/users/roles", headers=h)).json()
        assert next(r for r in after if r["id"] == rid)["permissions"] == ["dashboard.view", "students.view"]
        oid = await _role_id(ac, h, "owner")
        assert (await ac.put(f"/api/users/roles/{oid}", json={"permissions": []}, headers=h)).status_code == 400
        # Every built-in role refuses an edit, not only the owner's.
        lib = await _role_id(ac, h, "librarian")
        assert (await ac.put(f"/api/users/roles/{lib}", json={"permissions": ["dashboard.view"]},
                             headers=h)).status_code == 400


@pytest.mark.asyncio
async def test_update_keeps_a_key_the_role_already_stores():
    async with _client() as ac:
        h = await _setup(ac)
        await _enable_custom_roles(ac, h)
        from app.core.db import AsyncSessionLocal
        from app.models import Role
        from sqlalchemy import select
        made = await ac.post("/api/users/roles", json={
            "name": "Legacy Desk", "key": "legacy_desk", "permissions": ["dashboard.view"]}, headers=h)
        async with AsyncSessionLocal() as db:
            r = (await db.execute(select(Role).where(Role.key == "legacy_desk"))).scalar_one()
            r.permissions = list(r.permissions) + ["legacy.key"]
            rid = r.id
            await db.commit()
        ok = await ac.put(f"/api/users/roles/{rid}", json={"permissions": ["legacy.key", "dashboard.view"]}, headers=h)
        assert ok.status_code == 200, ok.text


@pytest.mark.asyncio
async def test_role_routes_need_settings_manage_and_stay_in_tenant():
    async with _client() as ac:
        h = await _setup(ac)
        await _enable_custom_roles(ac, h)
        t = await ac.post("/api/teachers", json={"full_name": "T", "email": "t@rolflow.example.com", "password": "teacher-long-pass"}, headers=h)
        assert t.status_code == 200, t.text
        lg = await _login(ac, "t@rolflow.example.com", "teacher-long-pass")
        th = {"Authorization": f"Bearer {lg.json()['access_token']}", "X-Tenant-Slug": SLUG}
        r = await ac.post("/api/users/roles", json={"name": "X", "key": "x", "permissions": []}, headers=th)
        assert r.status_code == 403
        # a second school cannot touch the first school's roles
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other School", "admin_name": "Other", "admin_email": "o@other.example.com",
            "admin_password": APASS, "desired_subdomain": "otherrol"})).status_code == 200
        lo = await ac.post("/api/auth/login", json={"email": "o@other.example.com", "password": APASS}, headers={"X-Tenant-Slug": "otherrol"})
        oh = {"Authorization": f"Bearer {lo.json()['access_token']}", "X-Tenant-Slug": "otherrol"}
        rid = await _role_id(ac, h, "librarian")
        cross = await ac.put(f"/api/users/roles/{rid}", json={"permissions": []}, headers=oh)
        assert cross.status_code == 404
