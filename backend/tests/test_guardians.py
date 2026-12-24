"""Guardians: each adult on their own record, and siblings sharing the same adults."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "guardsch"
EMAIL = f"admin@{SLUG}.example.com"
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


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


async def _school(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Guardian School", "admin_name": "Guardian Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Class 4", "section": "A"}, headers=h)).json()["id"]
    first = await ac.post("/api/students", json={
        "full_name": "Anu Raman", "email": f"anu@{SLUG}.example.com", "class_id": cid,
        "password": PASSWORD}, headers=h)
    second = await ac.post("/api/students", json={
        "full_name": "Bala Raman", "email": f"bala@{SLUG}.example.com", "class_id": cid,
        "password": PASSWORD}, headers=h)
    return h, first.json()["id"], second.json()["id"]


@pytest.mark.asyncio
async def test_two_children_share_one_guardian_record():
    async with _client() as ac:
        h, anu, bala = await _school(ac)

        father = await ac.post(f"/api/guardians/students/{anu}", json={
            "full_name": "Raman Iyer", "relation": "father", "phone": "9876500001",
            "email": f"raman@{SLUG}.example.com", "is_primary": True}, headers=h)
        assert father.status_code == 200, father.text
        father_id = father.json()["id"]

        mother = await ac.post(f"/api/guardians/students/{anu}", json={
            "full_name": "Lakshmi Raman", "relation": "mother", "phone": "9876500002"},
            headers=h)
        assert mother.status_code == 200, mother.text

        # The primary flag moved to the second record only when it was asked for.
        listed = (await ac.get(f"/api/guardians/students/{anu}", headers=h)).json()["guardians"]
        assert [g["relation"] for g in listed] == ["father", "mother"]
        assert listed[0]["is_primary"] is True and listed[1]["is_primary"] is False
        assert listed[0]["siblings"] == []

        # The same adult is linked to the sibling rather than typed twice.
        linked = await ac.post(f"/api/guardians/{father_id}/students/{bala}", headers=h)
        assert linked.status_code == 200, linked.text
        assert sorted(c["name"] for c in linked.json()["siblings"]) == ["Anu Raman", "Bala Raman"]

        siblings = (await ac.get(f"/api/guardians/{father_id}/students", headers=h)).json()
        assert [s["name"] for s in siblings["students"]] == ["Anu Raman", "Bala Raman"]

        # A phone number corrected once is corrected for both children.
        edited = await ac.patch(f"/api/guardians/{father_id}",
                                json={"phone": "9876599999"}, headers=h)
        assert edited.status_code == 200
        for student in (anu, bala):
            rows = (await ac.get(f"/api/guardians/students/{student}", headers=h)).json()["guardians"]
            assert [g["phone"] for g in rows if g["id"] == father_id] == ["9876599999"]

        # Linking twice is refused, and unlinking keeps the adult for the other child.
        assert (await ac.post(f"/api/guardians/{father_id}/students/{bala}",
                              headers=h)).status_code == 409
        removed = await ac.delete(f"/api/guardians/students/{bala}/{father_id}", headers=h)
        assert removed.status_code == 200
        assert removed.json()["guardian_still_has_students"] is True

        # A relation the school does not recognise is refused.
        assert (await ac.post(f"/api/guardians/students/{anu}", json={
            "full_name": "Someone", "relation": "cousin", "phone": "9000000000"},
            headers=h)).status_code == 422
