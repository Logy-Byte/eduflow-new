"""Guard checks for the class and subject write routes.

They use empty tables and no stored records. They check that callers who are
not signed in cannot create, edit or delete classes and subjects.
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


WRITE_ROUTES = [
    pytest.param("POST", "/api/classes", {"name": "x"}, id="create-class"),
    pytest.param("PUT", "/api/classes/1", {"name": "x"}, id="edit-class"),
    pytest.param("DELETE", "/api/classes/1", None, id="delete-class"),
    pytest.param("POST", "/api/subjects", {"name": "x"}, id="create-subject"),
    pytest.param("PUT", "/api/subjects/1", {"name": "x"}, id="edit-subject"),
    pytest.param("DELETE", "/api/subjects/1", None, id="delete-subject"),
]


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020")


@pytest.mark.asyncio
@pytest.mark.parametrize("method,path,body", WRITE_ROUTES)
async def test_write_route_rejects_missing_token(method, path, body):
    async with _client() as ac:
        res = await ac.request(method, path, json=body)
    assert res.status_code in (401, 403)


@pytest.mark.asyncio
@pytest.mark.parametrize("method,path,body", WRITE_ROUTES)
async def test_write_route_rejects_invalid_token(method, path, body):
    async with _client() as ac:
        res = await ac.request(method, path, json=body, headers={"Authorization": "Bearer not-a-real-token"})
    assert res.status_code == 401
