"""Institutional Reports & Analytics API (Attendance, Fees, Academics, Payroll)."""
from datetime import date, timedelta
from typing import Optional
from fastapi import APIRouter, Depends, Query
from sqlalchemy import select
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
