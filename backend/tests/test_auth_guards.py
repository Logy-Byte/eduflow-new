"""Auth guard checks that need no stored data.

These tests only create empty tables. They never seed demo data, so they
exercise how the API behaves for callers that are not signed in.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine


@pytest_asyncio.fixture(autouse=True)
async def empty_tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    yield


# Routes the mobile app calls after sign-in. Each must refuse a caller
# without a valid token.
PROTECTED_GET_ROUTES = [
    "/api/dashboard/overview",
    "/api/students",
    "/api/classes",
    "/api/fees/invoices",
    "/api/fees/summary",
]

# /auth/me and /auth/switch-campus used to return 500 without a token.
# They are fixed by the session-and-kpi PR; until it is merged these
# cases are expected to fail, so they are marked xfail (not strict).
SESSION_ROUTES = [
    pytest.param("GET", "/api/auth/me", id="me"),
    pytest.param("POST", "/api/auth/switch-campus", id="switch-campus"),
]
needs_session_fix = pytest.mark.xfail(
    reason="needs the EduFlow session fix PR (Depends(get_current_user))",
    strict=False,
)


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020")


@pytest.mark.asyncio
@pytest.mark.parametrize("path", PROTECTED_GET_ROUTES)
async def test_protected_route_rejects_missing_token(path):
    async with _client() as ac:
        res = await ac.get(path)
    assert res.status_code in (401, 403)


@pytest.mark.asyncio
@pytest.mark.parametrize("path", PROTECTED_GET_ROUTES)
async def test_protected_route_rejects_invalid_token(path):
    async with _client() as ac:
        res = await ac.get(path, headers={"Authorization": "Bearer not-a-real-token"})
    assert res.status_code == 401


@needs_session_fix
@pytest.mark.asyncio
@pytest.mark.parametrize("method,path", SESSION_ROUTES)
async def test_session_route_missing_token_is_401(method, path):
    async with _client() as ac:
        res = await ac.request(method, path, json={"campus_id": 1} if method == "POST" else None)
    assert res.status_code == 401


@needs_session_fix
@pytest.mark.asyncio
@pytest.mark.parametrize("method,path", SESSION_ROUTES)
async def test_session_route_invalid_token_is_401(method, path):
    async with _client() as ac:
        res = await ac.request(
            method,
            path,
            headers={"Authorization": "Bearer not-a-real-token"},
            json={"campus_id": 1} if method == "POST" else None,
        )
    assert res.status_code == 401


@pytest.mark.asyncio
async def test_login_unknown_user_is_401():
    async with _client() as ac:
        res = await ac.post(
            "/api/auth/login",
            json={"email": "nobody@invalid.example", "password": "wrong-password"},
        )
    assert res.status_code == 401
    assert res.json()["detail"] == "Invalid email or password"


@pytest.mark.asyncio
async def test_find_school_unknown_slug_returns_not_found():
    async with _client() as ac:
        res = await ac.get("/api/auth/find-school", params={"q": "no-such-school"})
    assert res.status_code == 200
    assert res.json() == {"found": False, "institutions": []}
