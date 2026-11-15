"""Issue and return a book through the real routes, on the throwaway test database.

The school, owner and book exist only inside this test run.
"""
import datetime

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "libflow"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


@pytest.mark.asyncio
async def test_issue_list_and_return():
    due = (datetime.date.today() + datetime.timedelta(days=7)).isoformat()
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        reg = await ac.post("/api/auth/register-school", json={
            "school_name": "Lib Flow School", "admin_name": "Lib Admin",
            "admin_email": "admin@libflow.example.com", "admin_password": "a-long-enough-pass",
            "desired_subdomain": SLUG,
        })
        assert reg.status_code == 200, reg.text
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@libflow.example.com", "password": "a-long-enough-pass"},
                              headers={"X-Tenant-Slug": SLUG})
        assert login.status_code == 200, login.text
        h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
        uid = login.json()["user"]["id"]

        book = await ac.post("/api/library/books", json={"title": "T", "author": "A", "total_copies": 1}, headers=h)
        assert book.status_code == 200, book.text
        bid = book.json()["id"]

        assert (await ac.get("/api/library/issues", headers=h)).json() == []

        issued = await ac.post("/api/library/issue", json={"book_id": bid, "user_id": uid, "due_date": due}, headers=h)
        assert issued.status_code == 200, issued.text
        out = (await ac.get("/api/library/issues", headers=h)).json()
        assert len(out) == 1 and out[0]["book_title"] == "T" and out[0]["status"] == "issued"

        # the only copy is out
        again = await ac.post("/api/library/issue", json={"book_id": bid, "user_id": uid, "due_date": due}, headers=h)
        assert again.status_code == 400

        ret = await ac.post(f"/api/library/issues/{out[0]['id']}/return", json={"fine_amount": 0}, headers=h)
        assert ret.status_code == 200, ret.text
        assert (await ac.get("/api/library/issues", headers=h)).json() == []
        assert len((await ac.get("/api/library/issues?status=returned", headers=h)).json()) == 1
        again_ret = await ac.post(f"/api/library/issues/{out[0]['id']}/return", json={"fine_amount": 0}, headers=h)
        assert again_ret.status_code == 409
