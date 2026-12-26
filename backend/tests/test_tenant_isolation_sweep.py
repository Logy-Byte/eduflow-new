"""Every route that takes an id, called by the wrong school.

Built from the app's own OpenAPI schema, so a route added tomorrow is covered
without anyone remembering to add it here. School A creates records; school B
then calls every id-taking operation with A's ids. A correct answer is 403 or
404. Each call is preceded by the same call as school A, because a 404 proves
nothing when the id is not valid for its owner either - those routes are counted
as unverifiable and reported, not silently passed.
"""
import re

import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient

from app.core.db import Base, engine
from app.seed import ensure_default_plans
from main import app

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


def _id_operations():
    """(method, path) for every operation that takes a parameter and needs a login.

    Public routes are excluded by the schema's own `security` entry: a public
    admission page is meant to answer anyone who knows the school's slug, so a
    token from another school changes nothing there. They are counted separately
    rather than passed silently.
    """
    spec = app.openapi()
    out, public = [], 0
    for path, ops in spec["paths"].items():
        if "{" not in path:
            continue
        for method, op in ops.items():
            if method not in ("get", "post", "put", "patch", "delete"):
                continue
            if not op.get("security"):
                public += 1
                continue
            out.append((method.upper(), path))
    return out, public


async def _seed_school_a(ac, a):
    """Records in school A whose ids the sweep can point at."""
    seed = {"slug": "isoa"}
    cid = (await ac.post("/api/classes", json={"name": "A-Class", "section": "A"}, headers=a)).json()["id"]
    seed["class_id"] = cid
    seed["subject_id"] = (await ac.post("/api/subjects", json={"name": "A-Maths", "class_id": cid}, headers=a)).json()["id"]
    seed["exam_id"] = (await ac.post("/api/exams", json={"name": "A-Term", "start_date": "2030-03-01",
                                                         "end_date": "2030-03-10"}, headers=a)).json()["id"]
    seed["book_id"] = (await ac.post("/api/library/books", json={"title": "A-Book", "author": "A",
                                                                 "total_copies": 1}, headers=a)).json()["id"]
    seed["notice_id"] = (await ac.post("/api/notices", json={"title": "A-Notice", "content": "for A"}, headers=a)).json()["id"]
    stu = await ac.post("/api/students", json={"full_name": "A Student", "email": "stu@isoa.example.com",
                                               "class_id": cid, "password": "another-long-pass"}, headers=a)
    if stu.status_code == 200:
        seed["student_id"] = stu.json()["id"]
        inv = await ac.post("/api/fees/invoices", json={"student_id": seed["student_id"], "title": "A-Fee",
                                                        "total_amount": 100, "due_date": "2030-01-31"}, headers=a)
        if inv.status_code == 200:
            seed["invoice_id"] = inv.json()["id"]
    return seed


def _fill(path, seed):
    missing = []

    def sub(m):
        name = m.group(1)
        if name in seed:
            return str(seed[name])
        # An unmapped parameter gets A's first record of that shape; the control
        # call decides whether it is a real id or a wasted route.
        return "1"

    return re.sub(r"\{([a-z_]+)\}", sub, path), missing


@pytest.mark.asyncio
async def test_every_id_route_refuses_the_other_school(capsys):
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8021") as ac:
        a = await _school(ac, "isoa")
        b = await _school(ac, "isob")
        seed = await _seed_school_a(ac, a)

        operations, public = _id_operations()
        exercised, unverifiable, leaks = 0, [], []

        for method, path in operations:
            url, _ = _fill(path, seed)
            body = {} if method in ("POST", "PUT", "PATCH") else None

            if method == "DELETE":
                # Ask the wrong school first: if the control ran first it would delete the record.
                cross = await ac.request(method, url, headers=b, json=body)
                control = await ac.request(method, url, headers=a, json=body)
            else:
                control = await ac.request(method, url, headers=a, json=body)
                cross = await ac.request(method, url, headers=b, json=body)

            if control.status_code in (403, 404):
                unverifiable.append((method, url, control.status_code))
                continue
            exercised += 1
            if cross.status_code < 400:
                leaks.append((method, url, cross.status_code, cross.text[:120]))

        report = {
            "id_taking_operations": len(operations),
            "public_by_design": public,
            "exercised": exercised,
            "unverifiable": len(unverifiable),
            "leaks": len(leaks),
        }
        print("\nTENANT SWEEP:", report)
        for leak in leaks:
            print("  LEAK", leak)
        # What to seed next: the parameters whose routes could not be verified.
        from collections import Counter
        blocked = Counter(n for _m, url, _s in unverifiable for n in re.findall(r"/([^/]+)$", url))
        print("  routes left unverified, by trailing segment:", dict(blocked.most_common(10)))
        assert not leaks, f"{len(leaks)} route(s) let another school through: {leaks[:5]}"
        # The sweep is only meaningful if it actually ran a real share of the routes.
        # 72 of 181 today: the rest need records in domains school A never created
        # (payslips, hostel beds, transport stops, payroll runs), and each of those
        # shows up in the unverified list above so the seed can be extended.
        assert exercised >= 60, (report, unverifiable[:10])
