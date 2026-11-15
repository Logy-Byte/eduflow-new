"""Guard checks for the library routes.

They use empty tables and no stored records. They check that callers who are
not signed in cannot create, edit, delete, issue or return anything.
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
    pytest.param("POST", "/api/library/books", {"title": "x", "author": "y"}, id="add-book"),
    pytest.param("PUT", "/api/library/books/1", {"title": "x"}, id="edit-book"),
    pytest.param("DELETE", "/api/library/books/1", None, id="delete-book"),
    pytest.param("POST", "/api/library/issue", {"book_id": 1, "user_id": 1, "due_date": "2030-01-01"}, id="issue-book"),
    pytest.param("GET", "/api/library/issues", None, id="list-issues"),
    pytest.param("POST", "/api/library/issues/1/return", {"fine_amount": 0}, id="return-book"),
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
