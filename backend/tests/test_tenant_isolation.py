"""One school must never see or change another school's data.

Two schools are created on the throwaway test database. School A makes records; school B then tries to
list, edit, delete and pay against A's records by id, and to use A's login on B's host.
Everything exists only inside this test run.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

PASSWORD = "a-long-enough-pass"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _school(ac, slug):
    r = await ac.post("/api/auth/register-school", json={
        "school_name": f"{slug} school", "admin_name": f"{slug} admin",
        "admin_email": f"admin@{slug}.example.com", "admin_password": PASSWORD,
        "desired_subdomain": slug,
    })
    assert r.status_code == 200, r.text
    login = await ac.post("/api/auth/login", json={"email": f"admin@{slug}.example.com", "password": PASSWORD},
                          headers={"X-Tenant-Slug": slug})
    assert login.status_code == 200, login.text
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": slug}


@pytest.mark.asyncio
async def test_schools_are_isolated():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "isoa")
        b = await _school(ac, "isob")

        cid = (await ac.post("/api/classes", json={"name": "A-Class", "section": "A"}, headers=a)).json()["id"]
        subj = (await ac.post("/api/subjects", json={"name": "A-Maths", "class_id": cid}, headers=a)).json()["id"]
        exam = (await ac.post("/api/exams", json={"name": "A-Term", "start_date": "2030-03-01", "end_date": "2030-03-10"}, headers=a)).json()["id"]
        book = (await ac.post("/api/library/books", json={"title": "A-Book", "author": "A", "total_copies": 1}, headers=a)).json()["id"]
        notice = (await ac.post("/api/notices", json={"title": "A-Notice", "content": "for A only"}, headers=a)).json()["id"]
        stu = await ac.post("/api/students", json={"full_name": "A Student", "email": "stu@isoa.example.com",
                                                    "class_id": cid, "password": "another-long-pass"}, headers=a)
        assert stu.status_code == 200, stu.text
        sid, spid = stu.json()["id"], stu.json()["id"]
        inv = await ac.post("/api/fees/invoices", json={"student_id": sid, "title": "A-Fee", "total_amount": 100, "due_date": "2030-01-31"}, headers=a)
        assert inv.status_code == 200, inv.text
        iid = inv.json()["id"]

        # Control: the same ids work for school A, so the 403/404 below are about the school, not bad ids.
        assert (await ac.put(f"/api/classes/{cid}", json={"name": "A-Class"}, headers=a)).status_code == 200
        assert (await ac.put(f"/api/students/{spid}", json={"full_name": "A Student"}, headers=a)).status_code == 200

        # B's lists do not contain A's records.
        for path, needle in [("/api/classes", "A-Class"), ("/api/subjects", "A-Maths"), ("/api/exams", "A-Term"),
                             ("/api/library/books", "A-Book"), ("/api/notices", "A-Notice"),
                             ("/api/students", "A Student"), ("/api/fees/invoices", "A-Fee"),
                             ("/api/users", "isoa.example.com")]:
            r = await ac.get(path, headers=b)
            assert r.status_code == 200, (path, r.text)
            assert needle not in r.text, f"{path} leaked school A data to school B"

        # B cannot edit or delete A's records by id.
        attempts = [
            ("PUT", f"/api/classes/{cid}", {"name": "hijack"}),
            ("DELETE", f"/api/classes/{cid}", None),
            ("PUT", f"/api/subjects/{subj}", {"name": "hijack"}),
            ("DELETE", f"/api/subjects/{subj}", None),
            ("PUT", f"/api/exams/{exam}", {"name": "hijack"}),
            ("DELETE", f"/api/exams/{exam}", None),
            ("PUT", f"/api/library/books/{book}", {"title": "hijack"}),
            ("DELETE", f"/api/library/books/{book}", None),
            ("PUT", f"/api/notices/{notice}", {"title": "hijack", "content": "x"}),
            ("DELETE", f"/api/notices/{notice}", None),
            ("PUT", f"/api/students/{spid}", {"full_name": "hijack"}),
        ]
        for method, path, body in attempts:
            r = await ac.request(method, path, json=body, headers=b)
            assert r.status_code in (403, 404), (method, path, r.status_code, r.text)

        # B cannot bill or pay against A's student or invoice.
        r = await ac.post("/api/fees/invoices", json={"student_id": sid, "title": "T", "total_amount": 50, "due_date": "2030-01-31"}, headers=b)
        assert r.status_code in (403, 404), r.text
        r = await ac.post("/api/fees/payments", json={"invoice_id": iid, "amount": 10, "payment_method": "cash"}, headers=b)
        assert r.status_code in (403, 404), r.text

        # A's records are unchanged.
        assert "A-Class" in (await ac.get("/api/classes", headers=a)).text
        assert "A-Maths" in (await ac.get("/api/subjects", headers=a)).text
        assert "A-Notice" in (await ac.get("/api/notices", headers=a)).text
        got = [i for i in (await ac.get("/api/fees/invoices", headers=a)).json() if i["id"] == iid][0]
        assert got["paid_amount"] == 0

        # A's login does not work on B's host, in either direction.
        cross = {"Authorization": a["Authorization"], "X-Tenant-Slug": "isob"}
        for path in ("/api/classes", "/api/students", "/api/fees/invoices", "/api/organization"):
            r = await ac.get(path, headers=cross)
            assert r.status_code in (401, 403, 404), (path, r.status_code, r.text)
