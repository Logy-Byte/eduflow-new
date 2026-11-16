"""Chat: direct messages stay private and can only go to someone in the same school.

Everything exists only inside this test run.
"""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans
from tests.test_tenant_isolation import _school


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


async def _login(ac, slug, email, password):
    r = await ac.post("/api/auth/login", json={"email": email, "password": password}, headers={"X-Tenant-Slug": slug})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}", "X-Tenant-Slug": slug}


@pytest.mark.asyncio
async def test_direct_message_is_private_and_recipient_must_be_in_school():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "chata")
        b = await _school(ac, "chatb")
        t1 = (await ac.post("/api/teachers", json={"full_name": "Chat T1", "email": "t1@chata.example.com", "password": "teacher-long-pass"}, headers=a)).json()
        t2 = (await ac.post("/api/teachers", json={"full_name": "Chat T2", "email": "t2@chata.example.com", "password": "teacher-long-pass"}, headers=a)).json()
        b_users = (await ac.get("/api/users", headers=b)).json()
        b_user_id = b_users[0]["id"]
        h1 = await _login(ac, "chata", "t1@chata.example.com", "teacher-long-pass")
        h2 = await _login(ac, "chata", "t2@chata.example.com", "teacher-long-pass")
        t3 = (await ac.post("/api/teachers", json={"full_name": "Chat T3", "email": "t3@chata.example.com", "password": "teacher-long-pass"}, headers=a)).json()
        h3 = await _login(ac, "chata", "t3@chata.example.com", "teacher-long-pass")

        # Control: a school-wide message is visible to everyone in the school.
        assert (await ac.post("/api/chat/messages", json={"message": "hello everyone"}, headers=a)).status_code == 200
        assert "hello everyone" in (await ac.get("/api/chat/messages", headers=h2)).text

        # A direct message reaches its recipient, and nobody else sees it, including in the school-wide channel.
        dm = await ac.post("/api/chat/messages", json={"message": "private note", "recipient_id": t2["user_id"]}, headers=h1)
        assert dm.status_code == 200, dm.text
        assert "private note" in (await ac.get(f"/api/chat/messages?recipient_id={t1['user_id']}", headers=h2)).text
        assert "private note" not in (await ac.get("/api/chat/messages", headers=a)).text
        assert "private note" not in (await ac.get("/api/chat/messages", headers=h2)).text
        # A third person in the same school cannot see it in any view, and the sender sees their own copy.
        assert "private note" not in (await ac.get("/api/chat/messages", headers=h3)).text
        assert "private note" not in (await ac.get(f"/api/chat/messages?recipient_id={t1['user_id']}", headers=h3)).text
        assert "private note" not in (await ac.get(f"/api/chat/messages?recipient_id={t2['user_id']}", headers=h3)).text
        assert "private note" in (await ac.get(f"/api/chat/messages?recipient_id={t2['user_id']}", headers=h1)).text
        # Sending to a user id that does not exist at all is refused too.
        r = await ac.post("/api/chat/messages", json={"message": "nobody", "recipient_id": 999999}, headers=h1)
        assert r.status_code in (400, 404, 422), r.text

        # The recipient must belong to the sender's school.
        r = await ac.post("/api/chat/messages", json={"message": "to another school", "recipient_id": b_user_id}, headers=h1)
        assert r.status_code in (400, 404, 422), r.text


@pytest.mark.asyncio
async def test_assignment_submission_and_grading_stay_inside_the_school():
    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
        a = await _school(ac, "subma")
        b = await _school(ac, "submb")
        cid = (await ac.post("/api/classes", json={"name": "S-Class", "section": "A"}, headers=a)).json()["id"]
        subj = (await ac.post("/api/subjects", json={"name": "S-Maths", "class_id": cid}, headers=a)).json()["id"]
        aid = (await ac.post("/api/assignments", json={"class_id": cid, "subject_id": subj, "title": "S-Homework",
                                                        "due_date": "2030-05-01T10:00:00"}, headers=a)).json()["id"]
        assert (await ac.post("/api/students", json={"full_name": "Sub A", "email": "a@subma.example.com", "class_id": cid,
                                                      "password": "another-long-pass"}, headers=a)).status_code == 200
        bcid = (await ac.post("/api/classes", json={"name": "S-ClassB", "section": "A"}, headers=b)).json()["id"]
        assert (await ac.post("/api/students", json={"full_name": "Sub B", "email": "b@submb.example.com", "class_id": bcid,
                                                      "password": "another-long-pass"}, headers=b)).status_code == 200
        ha = await _login(ac, "subma", "a@subma.example.com", "another-long-pass")
        hb = await _login(ac, "submb", "b@submb.example.com", "another-long-pass")

        # Control: A's own student can submit and A's admin can grade it.
        sub = await ac.post(f"/api/assignments/{aid}/submit", json={"content": "my answer"}, headers=ha)
        assert sub.status_code == 200, sub.text
        graded = await ac.put(f"/api/assignments/submissions/{sub.json()['id']}/grade", json={"marks_awarded": 50}, headers=a)
        assert graded.status_code == 200, graded.text

        # Another school's student cannot submit to it, and its admin cannot grade or read the submission.
        r = await ac.post(f"/api/assignments/{aid}/submit", json={"content": "x"}, headers=hb)
        assert r.status_code in (403, 404), r.text
        r = await ac.put(f"/api/assignments/submissions/{sub.json()['id']}/grade", json={"marks_awarded": 1}, headers=b)
        assert r.status_code in (403, 404), r.text
        r = await ac.get(f"/api/assignments/{aid}/submissions", headers=b)
        assert r.status_code in (403, 404), r.text
