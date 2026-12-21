"""ID cards print from the app, one student or a class set."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "idcard"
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


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "ID Card School", "admin_name": "Card Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 6", "section": "B"}, headers=h)).json()["id"]
    ids = []
    for name, roll, adm in (("Card Child", "12", "ADM-001"), ("Second Child", "13", "ADM-002")):
        made = await ac.post("/api/students", json={
            "full_name": name, "email": f"{name.split()[0].lower()}@{SLUG}.example.com",
            "class_id": cid, "password": "another-long-pass",
            "roll_number": roll, "admission_number": adm}, headers=h)
        assert made.status_code == 200, made.text
        ids.append(made.json()["id"])
    return h, cid, ids


@pytest.mark.asyncio
async def test_one_card_and_a_class_set_print():
    async with _client() as ac:
        h, cid, ids = await _setup(ac)

        one = await ac.get(f"/api/students/{ids[0]}/id-card", headers=h)
        assert one.status_code == 200, one.text
        assert one.headers["content-type"].startswith("text/html")
        assert "Card Child" in one.text
        assert "ADM-001" in one.text
        assert "Grade 6 B" in one.text
        assert "ID Card School" in one.text

        sheet = await ac.get(f"/api/students/id-cards?class_id={cid}", headers=h)
        assert sheet.status_code == 200, sheet.text
        assert sheet.text.count('class="card"') == 2
        assert "Card Child" in sheet.text and "Second Child" in sheet.text

        picked = await ac.get(f"/api/students/id-cards?student_ids={ids[1]}", headers=h)
        assert picked.text.count('class="card"') == 1
        assert "Second Child" in picked.text

        assert (await ac.get("/api/students/id-cards?student_ids=abc", headers=h)).status_code == 422
        assert (await ac.get("/api/students/99999/id-card", headers=h)).status_code == 404

        # Another school cannot print these cards.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Card School", "admin_name": "Other Admin",
            "admin_email": "admin@idcard2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "idcard2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@idcard2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "idcard2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "idcard2"}
        assert (await ac.get(f"/api/students/{ids[0]}/id-card", headers=h2)).status_code == 404
        assert (await ac.get(f"/api/students/id-cards?class_id={cid}", headers=h2)).status_code == 404
