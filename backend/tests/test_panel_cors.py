"""CORS: the onboarding panel origin is allowed exactly; nothing broader.

No database writes and no login: only reads the response headers of a public health route.
"""
import pytest
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.config import settings

PANEL = "https://onboarding.logybyte.in"


async def _acao(origin, path="/health"):
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as ac:
        r = await ac.get(path, headers={"Origin": origin})
        pre = await ac.options("/api/auth/login", headers={
            "Origin": origin, "Access-Control-Request-Method": "POST",
            "Access-Control-Request-Headers": "content-type,authorization"})
    return r.headers.get("access-control-allow-origin"), pre.status_code, pre.headers.get("access-control-allow-origin")


@pytest.mark.asyncio
async def test_panel_origin_is_allowed():
    simple, pre_status, pre_origin = await _acao(PANEL)
    assert simple == PANEL
    assert pre_status == 200 and pre_origin == PANEL


@pytest.mark.asyncio
async def test_tenant_subdomain_still_allowed():
    origin = f"https://some-school.{settings.base_domain}"
    simple, pre_status, pre_origin = await _acao(origin)
    assert simple == origin and pre_status == 200 and pre_origin == origin


@pytest.mark.asyncio
@pytest.mark.parametrize("origin", [
    "https://evil.example",
    "https://onboarding.logybyte.in.evil.example",
    "https://evil-onboarding.logybyte.in",
    "http://onboarding.logybyte.in",
    "https://other.logybyte.in",
])
async def test_other_origins_still_blocked(origin):
    simple, pre_status, pre_origin = await _acao(origin)
    assert simple is None
    assert pre_status == 400 and pre_origin is None
