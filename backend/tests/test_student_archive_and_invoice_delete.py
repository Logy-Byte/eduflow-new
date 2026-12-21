"""Archiving a student, the student's date of birth fields, and deleting a mistaken invoice."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "archflow"


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Archive Flow School", "admin_name": "Arch Admin",
        "admin_email": "admin@archflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@archflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 3", "section": "B"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Arch Student", "email": "stu@archflow.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    return h, cid, sid


@pytest.mark.asyncio
async def test_dob_gender_and_blood_group_can_be_recorded_later():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        r = await ac.put(f"/api/students/{sid}", json={
            "dob": "2015-04-09", "gender": "female", "blood_group": "O+"}, headers=h)
        assert r.status_code == 200, r.text
        body = r.json()
        assert body["dob"] == "2015-04-09" and body["gender"] == "female" and body["blood_group"] == "O+"
        assert (await ac.put(f"/api/students/{sid}", json={"gender": "unspecified"}, headers=h)).status_code == 422


@pytest.mark.asyncio
async def test_archiving_hides_the_student_and_keeps_the_records():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        r = await ac.delete(f"/api/students/{sid}", headers=h)
        assert r.status_code == 200, r.text
        assert r.json()["status"] == "archived"
        active = (await ac.get("/api/students", headers=h)).json()
        assert [s["id"] for s in active] == []
        everything = (await ac.get("/api/students?include_archived=true", headers=h)).json()
        assert [s["id"] for s in everything] == [sid]
        again = await ac.delete(f"/api/students/{sid}", headers=h)
        assert again.status_code == 200 and again.json()["already_archived"] is True
        assert (await ac.delete("/api/students/999999", headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_invoice_with_a_payment_cannot_be_deleted_but_an_empty_one_can():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        paid = (await ac.post("/api/fees/invoices", json={
            "student_id": sid, "title": "Term 1", "total_amount": 500, "due_date": "2030-01-31"}, headers=h)).json()
        empty = (await ac.post("/api/fees/invoices", json={
            "student_id": sid, "title": "Mistake", "total_amount": 100, "due_date": "2030-01-31"}, headers=h)).json()
        pay = await ac.post("/api/fees/payments", json={
            "invoice_id": paid["id"], "amount": 100, "payment_method": "cash"}, headers=h)
        assert pay.status_code == 200
        blocked = await ac.delete(f"/api/fees/invoices/{paid['id']}", headers=h)
        assert blocked.status_code == 409
        assert "payment" in blocked.json()["detail"]
        ok = await ac.delete(f"/api/fees/invoices/{empty['id']}", headers=h)
        assert ok.status_code == 200 and ok.json()["deleted"] is True
        left = [i["id"] for i in (await ac.get("/api/fees/invoices", headers=h)).json()]
        assert empty["id"] not in left and paid["id"] in left
        assert (await ac.delete("/api/fees/invoices/999999", headers=h)).status_code == 404
