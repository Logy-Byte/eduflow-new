from datetime import date
from fastapi import APIRouter, Depends
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission
from app.core.db import get_db
from app.models import (
    Exam,
    FeeInvoice,
    Notice,
    SchoolClass,
    StudentAttendance,
    StudentProfile,
    TeacherProfile,
    User,
)

router = APIRouter(prefix="/dashboard", tags=["Dashboard"])


@router.get("/overview")
async def get_dashboard_overview(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    org_id = user.organization_id
    today = date.today()

    # 1. Total Enrolled Students
    res_students = await db.execute(
        select(func.count(StudentProfile.id)).where(StudentProfile.organization_id == org_id, StudentProfile.status == "active")
    )
    total_students = res_students.scalar() or 0

    # 2. Total Faculty / Teachers
    res_teachers = await db.execute(
        select(func.count(TeacherProfile.id)).where(TeacherProfile.organization_id == org_id)
    )
    total_teachers = res_teachers.scalar() or 0

    # 3. Total Classes
    res_classes = await db.execute(
        select(func.count(SchoolClass.id)).where(SchoolClass.organization_id == org_id)
    )
    total_classes = res_classes.scalar() or 0

    # 4. Today's Attendance
    res_present = await db.execute(
        select(func.count(StudentAttendance.id)).where(
            StudentAttendance.organization_id == org_id,
            StudentAttendance.date == today,
            StudentAttendance.status == "present",
        )
    )
    present_today = res_present.scalar() or 0

    res_total_att = await db.execute(
        select(func.count(StudentAttendance.id)).where(
            StudentAttendance.organization_id == org_id,
            StudentAttendance.date == today,
        )
    )
    marked_today = res_total_att.scalar() or 0
    att_rate = round((present_today / marked_today * 100), 1) if marked_today > 0 else None

    # 5. Fee Collection
    res_fees = await db.execute(
        select(func.sum(FeeInvoice.total_amount), func.sum(FeeInvoice.paid_amount)).where(
            FeeInvoice.organization_id == org_id
        )
    )
    fee_row = res_fees.first()
    billed = float(fee_row[0] or 0.0)
    collected = float(fee_row[1] or 0.0)
    fee_percent = round((collected / billed * 100), 1) if billed > 0 else None

    # School-wide money totals are institution finance data. Roles without fee
    # access (e.g. teacher) and roles that only see their own invoices
    # (student, parent) must not receive them.
    role_key = user.role.key if user.role else None
    can_see_fee_totals = has_any_permission(user, "fees.view") and role_key not in ("student", "parent")
    if not can_see_fee_totals:
        billed = None
        collected = None
        fee_percent = None

    # School-wide head counts are staff data. Students and parents only see
    # their own records and notices, so they get no totals.
    if role_key in ("student", "parent"):
        total_students = None
        total_teachers = None
        total_classes = None

    # 6. Recent Notices
    res_notices = await db.execute(
        select(Notice)
        .options(selectinload(Notice.publisher))
        .where(Notice.organization_id == org_id)
        .order_by(Notice.created_at.desc())
        .limit(4)
    )
    recent_notices = [
        {
            "id": n.id,
            "title": n.title,
            "content": n.content,
            "priority": n.priority,
            "created_at": n.created_at,
            "publisher": n.publisher.full_name if n.publisher else "Admin",
        }
        for n in res_notices.scalars().all()
    ]

    # 7. Upcoming Exams
    res_exams = await db.execute(
        select(Exam)
        .where(Exam.organization_id == org_id, Exam.end_date >= today)
        .order_by(Exam.start_date.asc())
        .limit(3)
    )
    upcoming_exams = [
        {
            "id": e.id,
            "name": e.name,
            "exam_type": e.exam_type,
            "start_date": e.start_date,
            "end_date": e.end_date,
        }
        for e in res_exams.scalars().all()
    ]

    return {
        "institution_name": user.organization.name,
        "role_key": user.role.key if user.role else "teacher",
        "user_name": user.full_name,
        "kpis": {
            "total_students": total_students,
            "total_teachers": total_teachers,
            "total_classes": total_classes,
            "today_attendance_percent": att_rate,
            "fee_collection_percent": fee_percent,
            "total_billed": billed,
            "total_collected": collected,
            "currency": user.organization.currency,
        },
        "recent_notices": recent_notices,
        "upcoming_exams": upcoming_exams,
    }
