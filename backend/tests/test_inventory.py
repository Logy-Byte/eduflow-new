"""Inventory and assets: stock in, stock out, what is back, and what needs buying."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "invsch"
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
        "school_name": "Inventory School", "admin_name": "Inv Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    return {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}


@pytest.mark.asyncio
async def test_stock_goes_out_and_comes_back():
    async with _client() as ac:
        h = await _school(ac)
        made = await ac.post("/api/inventory/items", json={
            "name": "Microscope", "category": "Lab", "quantity": 5, "unit": "piece",
            "location": "Lab 1", "unit_cost": 1200, "reorder_level": 2}, headers=h)
        assert made.status_code == 200, made.text
        item = made.json()
        assert item["available"] == 5 and item["on_loan"] == 0
        assert item["low_stock"] is False

        issued = await ac.post(f"/api/inventory/items/{item['id']}/issue", json={
            "quantity": 2, "issued_to_type": "student", "issued_to_id": None,
            "issued_to_name": "Lab batch A"}, headers=h)
        assert issued.status_code == 200, issued.text
        assert issued.json()["available"] == 3

        # The shelf count stays what the school owns; availability is what is not out.
        listed = (await ac.get("/api/inventory/items", headers=h)).json()[0]
        assert listed["quantity"] == 5 and listed["on_loan"] == 2 and listed["available"] == 3

        over = await ac.post(f"/api/inventory/items/{item['id']}/issue", json={
            "quantity": 99}, headers=h)
        assert over.status_code == 409

        open_loans = (await ac.get("/api/inventory/issues", headers=h)).json()
        assert len(open_loans) == 1 and open_loans[0]["item_name"] == "Microscope"

        # An item with stock out cannot be deleted.
        assert (await ac.delete(f"/api/inventory/items/{item['id']}", headers=h)).status_code == 409

        assert (await ac.post(f"/api/inventory/issues/{open_loans[0]['id']}/return", headers=h)).status_code == 200
        assert (await ac.post(f"/api/inventory/issues/{open_loans[0]['id']}/return", headers=h)).status_code == 409
        assert (await ac.get("/api/inventory/issues", headers=h)).json() == []

        after = (await ac.get("/api/inventory/items", headers=h)).json()[0]
        assert after["available"] == 5

        summary = (await ac.get("/api/inventory/summary", headers=h)).json()
        assert summary["items"] == 1 and summary["open_loans"] == 0
        assert summary["by_category"] == {"lab": 1}
        assert summary["stock_value"] == 6000.0

        audit = (await ac.get("/api/reports/audit-trail?action=inventory", headers=h)).json()
        actions = {row["action"] for row in audit}
        assert any("issued" in a for a in actions) and any("returned" in a for a in actions)


@pytest.mark.asyncio
async def test_low_stock_and_another_school_cannot_see_it():
    async with _client() as ac:
        h = await _school(ac)
        made = (await ac.post("/api/inventory/items", json={
            "name": "Chalk box", "category": "General", "quantity": 2, "reorder_level": 3},
            headers=h)).json()
        assert made["low_stock"] is True

        low = (await ac.get("/api/inventory/items?low_stock_only=true", headers=h)).json()
        assert [i["name"] for i in low] == ["Chalk box"]
        assert (await ac.get("/api/inventory/summary", headers=h)).json()["low_stock"][0]["name"] == "Chalk box"

        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Inv School", "admin_name": "Other Admin",
            "admin_email": "admin@invsch2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "invsch2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@invsch2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "invsch2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "invsch2"}
        assert (await ac.get("/api/inventory/items", headers=h2)).json() == []
        assert (await ac.put(f"/api/inventory/items/{made['id']}", json={
            "name": "Hijack", "quantity": 1}, headers=h2)).status_code == 404
        assert (await ac.post(f"/api/inventory/items/{made['id']}/issue", json={
            "quantity": 1}, headers=h2)).status_code == 404
