"""Ranking inside one scope, rounded marks, and voiding a payment recorded by mistake."""
import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "fixflow"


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
        "school_name": "Fix Flow School", "admin_name": "Fix Admin",
        "admin_email": "admin@fixflow.example.com", "admin_password": "a-long-enough-pass",
        "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login",
                          json={"email": "admin@fixflow.example.com", "password": "a-long-enough-pass"},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    cid = (await ac.post("/api/classes", json={"name": "Grade 10", "section": "A"}, headers=h)).json()["id"]
    sid = (await ac.post("/api/students", json={
        "full_name": "Fix Child", "email": "child@fixflow.example.com", "class_id": cid,
        "password": "another-long-pass"}, headers=h)).json()["id"]
    return h, cid, sid


@pytest.mark.asyncio
async def test_marks_are_stored_rounded():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        exam = (await ac.post("/api/exams", json={
            "name": "Unit Test", "start_date": "2030-01-05", "end_date": "2030-01-06",
            "class_id": cid}, headers=h)).json()
        subject_id = (await ac.post("/api/subjects", json={
            "name": "Maths", "code": "MTH", "class_id": cid}, headers=h)).json()["id"]
        sched = await ac.post("/api/exams/schedules", json={
            "exam_id": exam["id"], "class_id": cid, "subject_id": subject_id,
            "exam_date": "2030-01-05", "start_time": "09:00", "end_time": "11:00",
            "max_marks": 100, "passing_marks": 35}, headers=h)
        assert sched.status_code == 200, sched.text
        batch = await ac.post("/api/exams/grades/batch", json={
            "exam_schedule_id": sched.json()["id"],
            "grades": [{"student_id": sid, "marks_obtained": 586.69999999999999}]}, headers=h)
        assert batch.status_code == 200, batch.text
        sheet = await ac.get(f"/api/exams/{exam['id']}/results", headers=h)
        assert sheet.status_code == 200, sheet.text
        row = sheet.json()["results"][0]
        assert row["total_obtained"] == 586.7
        assert row["percentage"] == round(586.7 / 100 * 100, 2)
        assert row["rank_scope"]["total_marks"] == 100


@pytest.mark.asyncio
async def test_ranking_never_mixes_two_totals():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        exam = (await ac.post("/api/exams", json={
            "name": "Term", "start_date": "2030-02-01", "end_date": "2030-02-03",
            "class_id": cid}, headers=h)).json()
        maths = (await ac.post("/api/subjects", json={
            "name": "Maths", "code": "M1", "class_id": cid}, headers=h)).json()["id"]
        sci = (await ac.post("/api/subjects", json={
            "name": "Science", "code": "S1", "class_id": cid}, headers=h)).json()["id"]
        s_maths = (await ac.post("/api/exams/schedules", json={
            "exam_id": exam["id"], "class_id": cid, "subject_id": maths,
            "exam_date": "2030-02-01", "start_time": "09:00", "end_time": "11:00",
            "max_marks": 100, "passing_marks": 35}, headers=h)).json()["id"]
        s_sci = (await ac.post("/api/exams/schedules", json={
            "exam_id": exam["id"], "class_id": cid, "subject_id": sci,
            "exam_date": "2030-02-02", "start_time": "09:00", "end_time": "11:00",
            "max_marks": 100, "passing_marks": 35}, headers=h)).json()["id"]

        other = (await ac.post("/api/students", json={
            "full_name": "Other Child", "email": "other@fixflow.example.com", "class_id": cid,
            "password": "another-long-pass"}, headers=h)).json()["id"]

        # One student sits both papers (200 marks), the other sits one (100 marks).
        await ac.post("/api/exams/grades/batch", json={
            "exam_schedule_id": s_maths,
            "grades": [{"student_id": sid, "marks_obtained": 95},
                       {"student_id": other, "marks_obtained": 98}]}, headers=h)
        await ac.post("/api/exams/grades/batch", json={
            "exam_schedule_id": s_sci,
            "grades": [{"student_id": sid, "marks_obtained": 60}]}, headers=h)

        sheet = (await ac.get(f"/api/exams/{exam['id']}/results", headers=h)).json()
        by_student = {r["student_id"]: r for r in sheet["results"]}
        # The 200-mark student is ranked only against their own scope, not against the 100-mark one.
        assert by_student[sid]["rank"] == 1
        assert by_student[sid]["rank_scope"]["students_ranked"] == 1
        assert by_student[other]["rank"] == 1
        assert by_student[other]["rank_scope"]["students_ranked"] == 1
        assert by_student[sid]["rank_scope"]["total_marks"] == 200
        assert by_student[other]["rank_scope"]["total_marks"] == 100


@pytest.mark.asyncio
async def test_a_payment_can_be_voided_but_not_twice_and_not_with_a_refund():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        inv = (await ac.post("/api/fees/invoices", json={
            "student_id": sid, "title": "Term 1", "total_amount": 1000,
            "due_date": "2030-01-31"}, headers=h)).json()
        pay = (await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 400, "payment_method": "cash"}, headers=h)).json()

        voided = await ac.post(f"/api/fees/payments/{pay['id']}/void", json={
            "reason": "Recorded against the wrong student"}, headers=h)
        assert voided.status_code == 200, voided.text
        assert voided.json()["invoice_paid_amount"] == 0
        assert voided.json()["invoice_status"] == "unpaid"

        again = await ac.post(f"/api/fees/payments/{pay['id']}/void", json={"reason": "again"}, headers=h)
        assert again.status_code == 409

        # A refund on a payment blocks a void.
        pay2 = (await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 200, "payment_method": "cash"}, headers=h)).json()
        refund = await ac.post("/api/fees/refunds", json={
            "payment_id": pay2["id"], "amount": 50, "reason": "partial refund"}, headers=h)
        assert refund.status_code == 200, refund.text
        blocked = await ac.post(f"/api/fees/payments/{pay2['id']}/void", json={
            "reason": "mistake"}, headers=h)
        assert blocked.status_code == 409
        assert "refund" in blocked.json()["detail"].lower()

        audit = (await ac.get("/api/reports/audit-trail?action=payment_void", headers=h)).json()
        assert any(row["entity_id"] == pay["id"] for row in audit)


@pytest.mark.asyncio
async def test_a_fully_voided_invoice_can_be_deleted_and_the_voided_payment_stays():
    async with _client() as ac:
        h, cid, sid = await _setup(ac)
        inv = (await ac.post("/api/fees/invoices", json={
            "student_id": sid, "title": "Term 2", "total_amount": 800,
            "due_date": "2030-02-28"}, headers=h)).json()
        pay = (await ac.post("/api/fees/payments", json={
            "invoice_id": inv["id"], "amount": 800, "payment_method": "cash"}, headers=h)).json()

        # A live payment still holds the invoice.
        blocked = await ac.delete(f"/api/fees/invoices/{inv['id']}", headers=h)
        assert blocked.status_code == 409, blocked.text

        assert (await ac.post(f"/api/fees/payments/{pay['id']}/void", json={
            "reason": "Invoice raised for the wrong term"}, headers=h)).status_code == 200

        gone = await ac.delete(f"/api/fees/invoices/{inv['id']}", headers=h)
        assert gone.status_code == 200, gone.text
        assert gone.json()["voided_payments_kept"] == [pay["id"]]

        # The payment row is the record: it survives the invoice and still prints.
        receipt = await ac.get(f"/api/fees/receipt/{pay['id']}", headers=h)
        assert receipt.status_code == 200, receipt.text
        assert pay["receipt_number"] in receipt.text
        assert "VOIDED" in receipt.text

        audit = (await ac.get("/api/reports/audit-trail?action=invoice_delete", headers=h)).json()
        entry = next((row for row in audit if row["entity_id"] == inv["id"]), None)
        assert entry is not None
        assert str(pay["id"]) in str(entry)
