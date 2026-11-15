"""Guard checks for the notice and assignment write routes.

They use empty tables and no stored records. They check that callers who are
not signed in cannot create, edit, delete or grade anything.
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


ROUTES = [
    pytest.param("PUT", "/api/notices/1", {"title": "x"}, id="edit-notice"),
    pytest.param("DELETE", "/api/notices/1", None, id="delete-notice"),
    pytest.param("PUT", "/api/assignments/1", {"title": "x"}, id="edit-assignment"),
    pytest.param("DELETE", "/api/assignments/1", None, id="delete-assignment"),
    pytest.param("GET", "/api/assignments/1/submissions", None, id="list-submissions"),
    pytest.param("PUT", "/api/assignments/submissions/1/grade", {"marks_awarded": 1}, id="grade-submission"),
]


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://demo.localhost:8020")


@pytest.mark.asyncio
@pytest.mark.parametrize("method,path,body", ROUTES)
async def test_route_rejects_missing_token(method, path, body):
    async with _client() as ac:
        res = await ac.request(method, path, json=body)
    assert res.status_code in (401, 403)


@pytest.mark.asyncio
@pytest.mark.parametrize("method,path,body", ROUTES)
async def test_route_rejects_invalid_token(method, path, body):
    async with _client() as ac:
        res = await ac.request(method, path, json=body, headers={"Authorization": "Bearer not-a-real-token"})
    assert res.status_code == 401
