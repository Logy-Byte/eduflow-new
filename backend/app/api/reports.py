"""Institutional Reports & Analytics API (Attendance, Fees, Academics, Payroll)."""
from datetime import date, datetime, timedelta
from typing import Optional
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import require_permission
from app.core.attendance_stats import summarize
from app.core.db import get_db
from app.models import (
    Exam,
    ExamSchedule,
    FeeInvoice,
    FeePayment,
    SalaryPayslip,
    StaffAttendance,
    StudentAttendance,
    StudentGrade,
    User,
)

router = APIRouter(prefix="/reports", tags=["Institutional Reports & Analytics"])


@router.get("/attendance")
async def attendance_report(
    start_date: Optional[date] = Query(default=None),
    end_date: Optional[date] = Query(default=None),
    class_id: Optional[int] = Query(default=None),
    user: User = Depends(require_permission("reports.view")),
    db: AsyncSession = Depends(get_db),
):
    end_d = end_date or date.today()
    start_d = start_date or (end_d - timedelta(days=30))

    st_q = select(StudentAttendance).where(
        StudentAttendance.organization_id == user.organization_id,
        StudentAttendance.date >= start_d,
        StudentAttendance.date <= end_d,
    )
    if class_id is not None:
        st_q = st_q.where(StudentAttendance.class_id == class_id)
    st_rows = (await db.execute(st_q)).scalars().all()

    staff_rows = (
        await db.execute(
            select(StaffAttendance).where(
                StaffAttendance.organization_id == user.organization_id,
                StaffAttendance.date >= start_d,
                StaffAttendance.date <= end_d,
            )
        )
    ).scalars().all()

    st_stats = summarize(r.status for r in st_rows)
    staff_stats = summarize((r.status for r in staff_rows), extra_attended=("on_duty",))
    st_total = st_stats["total_marked"]
    st_present = st_stats["attended"]
    staff_total = staff_stats["total_marked"]
    staff_present = staff_stats["attended"]

    return {
        "range": {"start_date": str(start_d), "end_date": str(end_d)},
        "students": {
            "total_records": st_total,
            "present_or_excused": st_present,
            "late": st_stats["late"],
            "excused": st_stats["excused"],
            "absent": st_stats["absent"],
            "attendance_rate_percent": st_stats["attendance_rate_percent"],
        },
        "staff": {
            "total_records": staff_total,
            "present_or_on_duty": staff_present,
            "teaching_records": sum(1 for r in staff_rows if (r.staff_category or "teaching") == "teaching"),
            "support_records": sum(1 for r in staff_rows if r.staff_category == "support"),
            "attendance_rate_percent": staff_stats["attendance_rate_percent"],
        },
    }


@router.get("/fees")
async def fee_collection_report(
    user: User = Depends(require_permission("reports.view")),
    db: AsyncSession = Depends(get_db),
):
    invoices = (
        await db.execute(select(FeeInvoice).where(FeeInvoice.organization_id == user.organization_id))
    ).scalars().all()
    payments = (
        await db.execute(select(FeePayment).where(FeePayment.organization_id == user.organization_id))
    ).scalars().all()

    billed = round(sum(float(i.total_amount or 0.0) for i in invoices), 2)
    collected = round(sum(float(i.paid_amount or 0.0) for i in invoices), 2)
    by_method = {}
    for p in payments:
        m = p.payment_method or "other"
        by_method[m] = round(by_method.get(m, 0.0) + float(p.amount or 0.0), 2)

    return {
        "total_invoices": len(invoices),
        "paid_invoices": sum(1 for i in invoices if i.status == "paid"),
        "unpaid_or_partial_invoices": sum(1 for i in invoices if i.status != "paid"),
        "total_billed": billed,
        "total_collected": collected,
        "pending_amount": round(max(0.0, billed - collected), 2),
        "collection_rate_percent": round((collected / billed * 100), 1) if billed > 0 else 0.0,
        "collections_by_method": by_method,
    }


@router.get("/academics")
async def academic_results_report(
    exam_id: Optional[int] = Query(default=None),
    user: User = Depends(require_permission("reports.view")),
    db: AsyncSession = Depends(get_db),
):
    q = (
        select(StudentGrade)
        .options(selectinload(StudentGrade.exam_schedule).selectinload(ExamSchedule.subject))
        .join(ExamSchedule, StudentGrade.exam_schedule_id == ExamSchedule.id)
        .join(Exam, ExamSchedule.exam_id == Exam.id)
        .where(Exam.organization_id == user.organization_id)
    )
    if exam_id is not None:
        q = q.where(Exam.id == exam_id)
    grades = (await db.execute(q)).scalars().all()

    by_subject = {}
    passed = 0
    for g in grades:
        sch = g.exam_schedule
        if not sch:
            continue
        is_pass = float(g.marks_obtained or 0.0) >= float(sch.passing_marks or 0.0)
        if is_pass:
            passed += 1
        sname = sch.subject.name if sch.subject else f"Subject #{sch.subject_id}"
        entry = by_subject.setdefault(sname, {"total_entries": 0, "passed": 0, "marks_sum": 0.0, "max_sum": 0.0})
        entry["total_entries"] += 1
        entry["passed"] += 1 if is_pass else 0
        entry["marks_sum"] += float(g.marks_obtained or 0.0)
        entry["max_sum"] += float(sch.max_marks or 0.0)

    subject_summary = [
        {
            "subject": k,
            "entries": v["total_entries"],
            "pass_rate_percent": round(v["passed"] / v["total_entries"] * 100, 1) if v["total_entries"] else 0.0,
            "average_percent": round(v["marks_sum"] / v["max_sum"] * 100, 1) if v["max_sum"] else 0.0,
        }
        for k, v in by_subject.items()
    ]
    return {
        "total_grade_entries": len(grades),
        "overall_pass_rate_percent": round(passed / len(grades) * 100, 1) if grades else None,
        "subjects": subject_summary,
    }


@router.get("/payroll")
async def payroll_summary_report(
    month: Optional[str] = Query(default=None),
    user: User = Depends(require_permission("reports.view")),
    db: AsyncSession = Depends(get_db),
):
    q = select(SalaryPayslip).where(SalaryPayslip.organization_id == user.organization_id)
    if month:
        q = q.where(SalaryPayslip.month == month)
    rows = (await db.execute(q)).scalars().all()
    return {
        "month": month or "all",
        "total_payslips": len(rows),
        "total_gross": round(sum(float(r.gross_salary or 0.0) for r in rows), 2),
        "total_net": round(sum(float(r.net_salary or 0.0) for r in rows), 2),
        "teaching_net": round(sum(float(r.net_salary or 0.0) for r in rows if r.staff_category == "teaching"), 2),
        "support_net": round(sum(float(r.net_salary or 0.0) for r in rows if r.staff_category == "support"), 2),
        "paid_count": sum(1 for r in rows if r.status == "paid"),
        "pending_count": sum(1 for r in rows if r.status != "paid"),
    }


# --- Exports and the audit trail ----------------------------------------------

def _csv_response(rows, headers, filename: str):
    import csv
    import io
    from fastapi.responses import StreamingResponse

    buffer = io.StringIO()
    writer = csv.writer(buffer)
    writer.writerow(headers)
    writer.writerows(rows)
    buffer.seek(0)
    return StreamingResponse(
        iter([buffer.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


@router.get("/export")
async def export_report(
    report: str,
    class_id: Optional[int] = None,
    status: Optional[str] = None,
    start: Optional[date] = None,
    end: Optional[date] = None,
    method: Optional[str] = None,
    voided: Optional[str] = None,
    user: User = Depends(require_permission("reports.view")),
    db: AsyncSession = Depends(get_db),
):
    """CSV for the four report areas, so a school can take the numbers into Excel.
    Students, invoices, payments and attendance are the rows a school actually asks for.
    The filters narrow each area: class_id and status for students, status, class and due
    date for invoices, method, voided, class and paid date for payments, class, status and
    date for attendance. A saved report stores these so the same view comes back in one click."""
    from app.api.deps import has_any_permission, own_student_ids
    from app.models import StudentProfile

    org = user.organization_id
    today = date.today().isoformat()

    if report == "students":
        rows = (
            await db.execute(
                select(StudentProfile)
                .options(selectinload(StudentProfile.user))
                .where(StudentProfile.organization_id == org)
            )
        ).scalars().all()
        if not has_any_permission(user, "students.manage", "reports.view"):
            own = await own_student_ids(db, user)
            rows = [r for r in rows if r.id in own]
        if class_id:
            rows = [r for r in rows if r.class_id == class_id]
        if status:
            rows = [r for r in rows if (r.status or "").lower() == status.strip().lower()]
        data = [
            [
                r.admission_number or "",
                r.user.full_name if r.user else "",
                r.user.email if r.user else "",
                r.roll_number or "",
                r.class_id or "",
                r.dob.isoformat() if r.dob else "",
                r.gender or "",
                r.blood_group or "",
                r.parent_name or "",
                r.parent_phone or "",
                r.status or "",
            ]
            for r in rows
        ]
        return _csv_response(
            data,
            ["Admission no", "Name", "Email", "Roll", "Class id", "Date of birth",
             "Gender", "Blood group", "Parent", "Parent phone", "Status"],
            f"students-{today}.csv",
        )

    if report == "invoices":
        from app.models import StudentProfile as _SP

        inv_query = select(FeeInvoice).where(FeeInvoice.organization_id == org)
        if status:
            inv_query = inv_query.where(FeeInvoice.status == status.strip().lower())
        if class_id:
            inv_query = inv_query.where(
                FeeInvoice.student_id.in_(
                    select(_SP.id).where(_SP.organization_id == org, _SP.class_id == class_id)
                )
            )
        if start:
            inv_query = inv_query.where(FeeInvoice.due_date >= start)
        if end:
            inv_query = inv_query.where(FeeInvoice.due_date <= end)
        rows = (await db.execute(inv_query)).scalars().all()
        data = [
            [
                r.invoice_number,
                r.student_id,
                r.title or "",
                r.total_amount,
                r.paid_amount,
                round(float(r.total_amount or 0) - float(r.paid_amount or 0), 2),
                r.due_date.isoformat() if r.due_date else "",
                r.status,
                getattr(r, "tax_amount", 0) or 0,
            ]
            for r in rows
        ]
        return _csv_response(
            data,
            ["Invoice", "Student id", "Title", "Total", "Paid", "Balance", "Due date", "Status", "Tax"],
            f"invoices-{today}.csv",
        )

    if report == "payments":
        from app.models import StudentProfile as _SP2

        pay_query = select(FeePayment).where(FeePayment.organization_id == org)
        if method:
            pay_query = pay_query.where(func.lower(FeePayment.payment_method) == method.strip().lower())
        want = (voided or "all").strip().lower()
        if want not in ("live", "voided", "all"):
            raise HTTPException(status_code=422, detail="voided must be live, voided or all")
        if want == "live":
            pay_query = pay_query.where(FeePayment.voided_at.is_(None))
        elif want == "voided":
            pay_query = pay_query.where(FeePayment.voided_at.isnot(None))
        if start:
            pay_query = pay_query.where(FeePayment.paid_at >= datetime.combine(start, datetime.min.time()))
        if end:
            pay_query = pay_query.where(FeePayment.paid_at <= datetime.combine(end, datetime.max.time()))
        if class_id:
            pay_query = pay_query.where(
                FeePayment.student_id.in_(
                    select(_SP2.id).where(_SP2.organization_id == org, _SP2.class_id == class_id)
                )
            )
        rows = (await db.execute(pay_query)).scalars().all()
        data = [
            [
                r.receipt_number,
                r.invoice_id,
                r.amount,
                r.payment_method or "",
                r.transaction_reference or "",
                r.paid_at.isoformat() if r.paid_at else "",
            ]
            for r in rows
        ]
        return _csv_response(
            data,
            ["Receipt", "Invoice id", "Amount", "Method", "Reference", "Paid at"],
            f"payments-{today}.csv",
        )

    if report == "attendance":
        att_query = select(StudentAttendance).where(StudentAttendance.organization_id == org)
        if class_id:
            att_query = att_query.where(StudentAttendance.class_id == class_id)
        if status:
            att_query = att_query.where(StudentAttendance.status == status.strip().lower())
        if start:
            att_query = att_query.where(StudentAttendance.date >= start)
        if end:
            att_query = att_query.where(StudentAttendance.date <= end)
        rows = (await db.execute(att_query)).scalars().all()
        data = [
            [
                r.student_id,
                r.class_id,
                r.date.isoformat() if getattr(r, "date", None) else "",
                getattr(r, "status", ""),
            ]
            for r in rows
        ]
        return _csv_response(
            data, ["Student id", "Class id", "Date", "Status"], f"attendance-{today}.csv"
        )

    raise HTTPException(
        status_code=422,
        detail="report must be students, invoices, payments or attendance",
    )


@router.get("/audit-trail")
async def audit_trail(
    action: Optional[str] = None,
    entity_type: Optional[str] = None,
    user_id: Optional[int] = None,
    start: Optional[date] = None,
    end: Optional[date] = None,
    limit: int = 200,
    user: User = Depends(require_permission("reports.view")),
    db: AsyncSession = Depends(get_db),
):
    """Who did what, newest first. The activity log has been written all along; this is
    the read side the settings screen needs."""
    from app.models import ActivityLog

    query = select(ActivityLog).where(ActivityLog.organization_id == user.organization_id)
    if action:
        query = query.where(ActivityLog.action.ilike(f"%{action}%"))
    if entity_type:
        query = query.where(ActivityLog.entity_type == entity_type)
    if user_id:
        query = query.where(ActivityLog.user_id == user_id)
    if start:
        query = query.where(ActivityLog.created_at >= start)
    if end:
        query = query.where(ActivityLog.created_at <= end)
    rows = (
        await db.execute(query.order_by(ActivityLog.created_at.desc()).limit(min(limit, 1000)))
    ).scalars().all()
    names = {
        uid: name
        for uid, name in (
            await db.execute(
                select(User.id, User.full_name).where(User.organization_id == user.organization_id)
            )
        ).all()
    }
    return [
        {
            "id": r.id,
            "action": r.action,
            "entity_type": r.entity_type,
            "entity_id": r.entity_id,
            "user_id": r.user_id,
            "user_name": names.get(r.user_id),
            "details": r.details or {},
            "ip_address": r.ip_address,
            "created_at": r.created_at,
        }
        for r in rows
    ]
