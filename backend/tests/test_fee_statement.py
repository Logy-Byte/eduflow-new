"""A student's fee statement for a year: billed, paid, outstanding, and every receipt."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "feestmt"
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
        "school_name": "Statement School", "admin_name": "St Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 5", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Statement Child", "email": f"child@{SLUG}.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    return h, cid, sid


@pytest.mark.asyncio
async def test_the_statement_adds_up_and_ignores_voided_payments():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        inv = (await ac.post("/api/fees/invoices", json={
            "student_id": sid, "title": "Term 1", "total_amount": 1000,
            "due_date": "2030-06-30"}, headers=h)).json()
        paid = (await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 400, "payment_method": "cash"}, headers=h)).json()
        void = (await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 100, "payment_method": "upi"}, headers=h)).json()
        assert (await ac.post(f"/api/fees/payments/{void['id']}/void", json={
            "reason": "duplicate"}, headers=h)).status_code == 200

        st = await ac.get(f"/api/fees/students/{sid}/statement?year=2030", headers=h)
        assert st.status_code == 200, st.text
        body = st.json()
        assert body["totals"]["billed"] == 1000
        assert body["totals"]["paid"] == 400
        assert body["totals"]["outstanding"] == 600
        assert body["totals"]["voided_payments"] == 100
        assert [i["invoice_number"] for i in body["invoices"]] == [inv["invoice_number"]]
        # Keyed by payment id: the receipt number is what a parent is given, but the id is
        # what both responses always carry, so the flag can be read without guessing.
        receipts = {p["id"]: p for p in body["payments"]}
        assert receipts[paid["id"]]["voided"] is False
        assert receipts[void["id"]]["voided"] is True
        assert receipts[paid["id"]]["receipt_number"]

        # A year with nothing on it is an empty statement, not an error.
        empty = (await ac.get(f"/api/fees/students/{sid}/statement?year=2020", headers=h)).json()
        assert empty["totals"] == {"billed": 0, "paid": 0, "outstanding": 0, "voided_payments": 0}
        assert empty["invoices"] == [] and empty["payments"] == []

        assert (await ac.get("/api/fees/students/99999/statement", headers=h)).status_code == 404

        # Another school cannot read this student's statement.
        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Statement School", "admin_name": "Other Admin",
            "admin_email": "admin@feestmt2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "feestmt2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@feestmt2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "feestmt2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "feestmt2"}
        assert (await ac.get(f"/api/fees/students/{sid}/statement?year=2030", headers=h2)).status_code == 404
