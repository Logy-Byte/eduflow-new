"""End-to-end tests for Staff/Support Attendance, Payroll, Leave Workflows, Exam Results, Reports, Certificates & Comms."""
from datetime import date, timedelta
import httpx
import pytest
import pytest_asyncio
from httpx import ASGITransport, AsyncClient
from sqlalchemy import select

from main import app
from app.core.db import AsyncSessionLocal, Base, engine
from app.core.notifications.comms_service import comms_service
from app.core.notifications.email_service import email_service
from app.models import Role, StudentProfile, User
from app.seed import ensure_default_plans


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


class _FakeMailflowTransport(httpx.AsyncBaseTransport):
    def __init__(self):
        self.requests = []

    async def handle_async_request(self, request: httpx.Request) -> httpx.Response:
        self.requests.append((request.method, str(request.url), request.content.decode("utf-8")))
        return httpx.Response(202, json={"status": "queued", "message_id": "msg-test-001", "test_mode": True})


@pytest.mark.asyncio
async def test_full_operational_features_flow(monkeypatch):
    transport = _FakeMailflowTransport()
    comms_service._transport = transport
    monkeypatch.setattr(email_service, "api_key", "mf-test-key")
    monkeypatch.setenv("MAILFLOW_SMS_CHANNEL_ID", "sms-chan-1")
    monkeypatch.setenv("MAILFLOW_CALL_CHANNEL_ID", "call-chan-1")

    try:
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020") as ac:
            # 1. Register institution & sign in as owner
            reg = await ac.post("/api/auth/register-school", json={
                "school_name": "Horizon Academy",
                "admin_name": "Principal Horizon",
                "admin_email": "owner@horizon.edu",
                "admin_password": "a-long-enough-pass",
                "desired_subdomain": "horizon",
            })
            assert reg.status_code == 200, reg.text
            login = await ac.post(
                "/api/auth/login",
                json={"email": "owner@horizon.edu", "password": "a-long-enough-pass"},
                headers={"X-Tenant-Slug": "horizon"},
            )
            assert login.status_code == 200
            owner_headers = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "horizon"}

            # 2. Setup class, subject, teacher, support staff, and student
            cls_res = await ac.post("/api/classes", json={"name": "Grade 10", "section": "A"}, headers=owner_headers)
            assert cls_res.status_code == 200, cls_res.text
            class_id = cls_res.json()["id"]

            sub_res = await ac.post(
                "/api/subjects",
                json={"name": "Physics", "code": "PHY10", "class_id": class_id},
                headers=owner_headers,
            )
            assert sub_res.status_code == 200
            subject_id = sub_res.json()["id"]

            sup_res = await ac.post("/api/staff-attendance/support-staff", json={
                "full_name": "Ramesh Kumar",
                "email": "ramesh@horizon.edu",
                "password": "support-pass-123",
                "phone": "9876543210",
            }, headers=owner_headers)
            assert sup_res.status_code == 201, sup_res.text
            support_user_id = sup_res.json()["id"]

            st_res = await ac.post("/api/students", json={
                "full_name": "Aarav Sharma",
                "email": "aarav@horizon.edu",
                "password": "student-pass-123",
                "class_id": class_id,
                "roll_number": "101",
                "parent_name": "Meera Sharma",
                "parent_phone": "9811112222",
                "parent_email": "meera@horizon.edu",
            }, headers=owner_headers)
            assert st_res.status_code == 200, st_res.text
            student_id = st_res.json()["id"]
            student_user_id = st_res.json()["user_id"]

            # 3. Support staff attendance check-in/out & summary
            sup_login = await ac.post(
                "/api/auth/login",
                json={"email": "ramesh@horizon.edu", "password": "support-pass-123"},
                headers={"X-Tenant-Slug": "horizon"},
            )
            assert sup_login.status_code == 200
            sup_headers = {"Authorization": f"Bearer {sup_login.json()['access_token']}", "X-Tenant-Slug": "horizon"}

            ci = await ac.post("/api/staff-attendance/check-in", json={"shift_name": "Morning"}, headers=sup_headers)
            assert ci.status_code == 200, ci.text
            assert ci.json()["staff_category"] == "support"
            co = await ac.post("/api/staff-attendance/check-out", json={}, headers=sup_headers)
            assert co.status_code == 200

            # Admin marks 1 absent day for support staff in current month
            month_str = date.today().strftime("%Y-%m")
            absent_day = date.today().replace(day=1)
            batch_st = await ac.post("/api/staff-attendance/batch", json={
                "att_date": str(absent_day),
                "items": [{"user_id": support_user_id, "status": "absent"}],
            }, headers=owner_headers)
            assert batch_st.status_code == 200

            # 4. Salary structure & payroll generation
            sal = await ac.put(f"/api/payroll/structures/{support_user_id}", json={
                "staff_category": "support",
                "designation": "Office Clerk",
                "basic_salary": 20000.0,
                "hra": 6000.0,
                "allowances": {"transport": 1000.0},
                "deductions": {"pf": 1000.0},
            }, headers=owner_headers)
            assert sal.status_code == 200, sal.text
            assert sal.json()["gross_monthly"] == 27000.0

            gen = await ac.post("/api/payroll/generate", json={"month": month_str, "working_days": 27}, headers=owner_headers)
            assert gen.status_code == 200, gen.text
            payslip = gen.json()["payslips"][0]
            assert payslip["unpaid_leave_days"] == 1.0
            assert payslip["leave_deduction"] == 1000.0
            assert payslip["net_salary"] == 25000.0

            pay = await ac.post(
                f"/api/payroll/payslips/{payslip['id']}/pay",
                json={"payment_reference": "UTR-9988"},
                headers=owner_headers,
            )
            assert pay.status_code == 200
            assert pay.json()["status"] == "paid"

            # 5. Student leave workflow (multi-step approval + auto attendance sync)
            pol = await ac.post("/api/leaves/policies", json={
                "name": "Medical Leave",
                "code": "ML",
                "applies_to": "all",
                "annual_quota": 15,
                "requires_approval_levels": 2,
                "is_paid": True,
            }, headers=owner_headers)
            assert pol.status_code == 201

            st_login = await ac.post(
                "/api/auth/login",
                json={"email": "aarav@horizon.edu", "password": "student-pass-123"},
                headers={"X-Tenant-Slug": "horizon"},
            )
            st_headers = {"Authorization": f"Bearer {st_login.json()['access_token']}", "X-Tenant-Slug": "horizon"}

            leave_start = date.today() + timedelta(days=2)
            leave_end = date.today() + timedelta(days=3)
            lv_req = await ac.post("/api/leaves/requests", json={
                "leave_type": "ML",
                "start_date": str(leave_start),
                "end_date": str(leave_end),
                "reason": "Viral fever recovery",
            }, headers=st_headers)
            assert lv_req.status_code == 201, lv_req.text
            leave_id = lv_req.json()["id"]
            assert lv_req.json()["required_steps"] == 2

            # Forward then approve
            fwd = await ac.post(
                f"/api/leaves/requests/{leave_id}/action",
                json={"action": "forward", "remarks": "Class teacher verified"},
                headers=owner_headers,
            )
            assert fwd.status_code == 200
            assert fwd.json()["status"] == "in_review"
            assert fwd.json()["current_step"] == 2

            app_res = await ac.post(
                f"/api/leaves/requests/{leave_id}/action",
                json={"action": "approve", "remarks": "Approved by Principal"},
                headers=owner_headers,
            )
            assert app_res.status_code == 200
            assert app_res.json()["status"] == "approved"

            # Student attendance history should now show 2 excused days
            hist = await ac.get(f"/api/attendance/student/{student_id}/history", headers=st_headers)
            assert hist.status_code == 200
            assert hist.json()["total_days"] == 2
            assert all(r["status"] == "excused" for r in hist.json()["records"])

            # 6. Exams -> grades -> publish -> results & report card -> institutional reports
            ex = await ac.post("/api/exams", json={
                "name": "Midterm 2026",
                "exam_type": "term",
                "start_date": str(date.today()),
                "end_date": str(date.today() + timedelta(days=5)),
            }, headers=owner_headers)
            assert ex.status_code == 200
            exam_id = ex.json()["id"]

            sch = await ac.post("/api/exams/schedules", json={
                "exam_id": exam_id,
                "class_id": class_id,
                "subject_id": subject_id,
                "exam_date": str(date.today()),
                "start_time": "10:00",
                "end_time": "13:00",
                "max_marks": 100.0,
                "passing_marks": 35.0,
            }, headers=owner_headers)
            assert sch.status_code == 200
            sch_id = sch.json()["id"]

            gr = await ac.post("/api/exams/grades/batch", json={
                "exam_schedule_id": sch_id,
                "grades": [{"student_id": student_id, "marks_obtained": 88.0, "grade_letter": "A"}],
            }, headers=owner_headers)
            assert gr.status_code == 200

            pub = await ac.post(f"/api/exams/{exam_id}/publish", headers=owner_headers)
            assert pub.status_code == 200 and pub.json()["is_published"] is True

            rc = await ac.get(f"/api/exams/{exam_id}/report-card/{student_id}", headers=st_headers)
            assert rc.status_code == 200
            assert rc.json()["report_card"]["result"] == "PASS"
            assert rc.json()["report_card"]["percentage"] == 88.0

            rep_att = await ac.get("/api/reports/attendance", headers=owner_headers)
            assert rep_att.status_code == 200
            rep_acad = await ac.get("/api/reports/academics", headers=owner_headers)
            assert rep_acad.status_code == 200 and rep_acad.json()["overall_pass_rate_percent"] == 100.0
            rep_pay = await ac.get("/api/reports/payroll", headers=owner_headers)
            assert rep_pay.status_code == 200 and rep_pay.json()["total_net"] == 25000.0

            # 7. Certificates issuing & public authenticity verification & revocation
            cert = await ac.post("/api/certificates/issue", json={
                "student_id": student_id,
                "certificate_type": "bonafide",
                "purpose": "Passport Application",
                "notify_recipient": False,
            }, headers=owner_headers)
            assert cert.status_code == 201, cert.text
            cert_id = cert.json()["id"]
            vcode = cert.json()["verification_code"]

            ver = await ac.get(f"/api/certificates/verify/{vcode}")
            assert ver.status_code == 200 and ver.json()["valid"] is True

            rev = await ac.post(
                f"/api/certificates/{cert_id}/revoke",
                json={"reason": "Reissued with corrected address"},
                headers=owner_headers,
            )
            assert rev.status_code == 200 and rev.json()["status"] == "revoked"
            ver2 = await ac.get(f"/api/certificates/verify/{vcode}")
            assert ver2.status_code == 200 and ver2.json()["valid"] is False

            # 8. Communications hub: categories, SMS, Voice Call, and Logs
            cats = await ac.get("/api/communications/categories", headers=owner_headers)
            assert cats.status_code == 200
            assert "fees" in cats.json()["categories"]

            sms = await ac.post("/api/communications/sms/send", json={
                "category": "fees",
                "to_phones": ["9811112222"],
                "text": "Tuition fee due tomorrow",
            }, headers=owner_headers)
            assert sms.status_code == 200
            assert sms.json()["results"][0]["ok"] is True

            call = await ac.post("/api/communications/calls/trigger", json={
                "category": "attendance",
                "to_phones": ["9811112222"],
                "text": "Your ward was absent today.",
                "consent": "Parent portal opt-in",
            }, headers=owner_headers)
            assert call.status_code == 200
            assert call.json()["results"][0]["ok"] is True

            logs = await ac.get("/api/communications/logs", headers=owner_headers)
            assert logs.status_code == 200
            assert len(logs.json()) >= 2
    finally:
        comms_service._transport = None
