from datetime import date
from typing import List, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, is_own_records_only, own_student_ids, require_permission
from app.core.attendance_stats import summarize
from app.core.db import get_db
from app.core.notifications.absentee_scheduler import dispatch_absentee_notifications, scheduler_config
from app.core.notifications.comms_service import comms_service
from app.models import (
    InstitutionSettings,
    SchoolClass,
    StudentAttendance,
    StudentProfile,
    Subject,
    TimetableSlot,
    User,
)
from app.schemas.schemas import BatchAttendanceRequest, StudentAttendanceOut

router = APIRouter(prefix="/attendance", tags=["Attendance Hub"])


async def _attendance_mode(db: AsyncSession, org_id: int) -> str:
    """daily (one mark a day) or period (a mark per timetable period)."""
    res = await db.execute(
        select(InstitutionSettings.attendance_mode).where(
            InstitutionSettings.organization_id == org_id
        )
    )
    mode = res.scalar_one_or_none()
    return mode or "daily"


async def _class_in_org(db: AsyncSession, class_id: int, org_id: int) -> bool:
    res = await db.execute(
        select(SchoolClass.id).where(SchoolClass.id == class_id, SchoolClass.organization_id == org_id)
    )
    return res.scalar_one_or_none() is not None


@router.get("/class", response_model=List[StudentAttendanceOut])
async def get_class_attendance(
    class_id: int,
    att_date: Optional[date] = None,
    date_param: Optional[date] = Query(default=None, alias="date"),
    period: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # `date` is the name a caller reaches for; it used to be ignored and today's
    # attendance came back with no error. Accept it, and refuse a request that sends
    # both names with different dates rather than guessing.
    if att_date is not None and date_param is not None and att_date != date_param:
        raise HTTPException(
            status_code=422,
            detail="Send either att_date or date, not two different dates",
        )
    target_date = att_date or date_param or date.today()

    if not await _class_in_org(db, class_id, user.organization_id):
        raise HTTPException(status_code=404, detail="Class not found")

    res = await db.execute(
        select(StudentAttendance)
        .options(
            selectinload(StudentAttendance.student).selectinload(StudentProfile.user)
        )
        .where(
            StudentAttendance.organization_id == user.organization_id,
            StudentAttendance.class_id == class_id,
            StudentAttendance.date == target_date,
            (StudentAttendance.period == period)
            if period is not None
            else StudentAttendance.period.is_(None),
        )
    )
    records = res.scalars().all()

    # Staff who mark or manage attendance see the class. Everyone else sees only their own record(s).
    if is_own_records_only(user) or not has_any_permission(user, "attendance.mark", "attendance.manage"):
        own = await own_student_ids(db, user)
        records = [r for r in records if r.student_id in own]

    return [
        {
            "id": r.id,
            "student_id": r.student_id,
            "student_name": r.student.user.full_name if r.student and r.student.user else None,
            "roll_number": r.student.roll_number if r.student else None,
            "class_id": r.class_id,
            "date": r.date,
            "period": r.period,
            "status": r.status,
            "remarks": r.remarks,
        }
        for r in records
    ]


@router.get("/periods")
async def class_periods(
    class_id: int,
    date_param: Optional[date] = Query(default=None, alias="date"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The periods this class actually has on that day, from the timetable.

    Marking attendance used to mean picking a period number from a dropdown, which
    let a school mark a period that does not exist. This answers with the timetable's
    own periods for that weekday, what is taught in each, and whether attendance has
    already been marked for it.
    """
    if not await _class_in_org(db, class_id, user.organization_id):
        raise HTTPException(status_code=404, detail="Class not found")
    day = date_param or date.today()

    slots = (
        await db.execute(
            select(TimetableSlot, Subject)
            .outerjoin(Subject, Subject.id == TimetableSlot.subject_id)
            .where(
                TimetableSlot.organization_id == user.organization_id,
                TimetableSlot.class_id == class_id,
                TimetableSlot.day_of_week == day.weekday(),
            )
            .order_by(TimetableSlot.period_number)
        )
    ).all()

    teachers = {}
    teacher_ids = {slot.teacher_id for slot, _subject in slots if slot.teacher_id}
    if teacher_ids:
        teachers = {
            uid: name
            for uid, name in (
                await db.execute(
                    select(User.id, User.full_name).where(User.id.in_(teacher_ids))
                )
            ).all()
        }

    marked = {
        period: count
        for period, count in (
            await db.execute(
                select(StudentAttendance.period, func.count(StudentAttendance.id))
                .where(
                    StudentAttendance.organization_id == user.organization_id,
                    StudentAttendance.class_id == class_id,
                    StudentAttendance.date == day,
                    StudentAttendance.period.isnot(None),
                )
                .group_by(StudentAttendance.period)
            )
        ).all()
    }
    total_students = (
        await db.execute(
            select(func.count(StudentProfile.id)).where(
                StudentProfile.organization_id == user.organization_id,
                StudentProfile.class_id == class_id,
                (StudentProfile.status.is_(None)) | (StudentProfile.status != "archived"),
            )
        )
    ).scalar() or 0

    return {
        "class_id": class_id,
        "date": day,
        "timetable_exists": bool(slots),
        "students": total_students,
        "periods": [
            {
                "period_number": slot.period_number,
                "start_time": slot.start_time,
                "end_time": slot.end_time,
                "subject_name": subject.name if subject else None,
                "teacher_name": teachers.get(slot.teacher_id),
                "slot_type": slot.slot_type,
                "marked": marked.get(slot.period_number, 0),
                "students": total_students,
                "complete": total_students > 0
                and marked.get(slot.period_number, 0) >= total_students,
            }
            for slot, subject in slots
        ],
    }


@router.post("/batch")
async def batch_mark_attendance(
    data: BatchAttendanceRequest,
    background_tasks: BackgroundTasks,
    notify_absent: bool = False,
    notify_channels: str = "email,sms,whatsapp,call",
    user: User = Depends(require_permission("attendance.mark")),
    db: AsyncSession = Depends(get_db),
):
    """Batch marks attendance for all students in a class for a given date."""
    if not await _class_in_org(db, data.class_id, user.organization_id):
        raise HTTPException(status_code=404, detail="Class not found")
    mode = await _attendance_mode(db, user.organization_id)
    period = data.period if mode == "period" else None
    if mode == "period" and period is None:
        raise HTTPException(
            status_code=422,
            detail="This institution marks attendance per period. Choose the period first.",
        )
    student_ids = {item.student_id for item in data.attendances}
    students_map = {}
    if student_ids:
        found = await db.execute(
            select(StudentProfile)
            .options(selectinload(StudentProfile.user))
            .where(
                StudentProfile.id.in_(student_ids),
                StudentProfile.organization_id == user.organization_id,
            )
        )
        students_map = {s.id: s for s in found.scalars().all()}
        if set(students_map.keys()) != student_ids:
            raise HTTPException(status_code=404, detail="Student not found")
    for item in data.attendances:
        # Check if record already exists for student and date
        existing = await db.execute(
            select(StudentAttendance).where(
                StudentAttendance.organization_id == user.organization_id,
                StudentAttendance.student_id == item.student_id,
                StudentAttendance.date == data.date,
                (StudentAttendance.period == period)
                if period is not None
                else StudentAttendance.period.is_(None),
            )
        )
        rec = existing.scalar_one_or_none()
        if rec:
            rec.status = item.status
            rec.remarks = item.remarks
            rec.marked_by = user.id
        else:
            rec = StudentAttendance(
                organization_id=user.organization_id,
                student_id=item.student_id,
                class_id=data.class_id,
                date=data.date,
                period=period,
                status=item.status,
                remarks=item.remarks,
                marked_by=user.id,
            )
            db.add(rec)

    await db.commit()

    if notify_absent:
        channels = [c.strip().lower() for c in (notify_channels or "email,sms,whatsapp,call").split(",") if c.strip()]
        await dispatch_absentee_notifications(
            db,
            org_id=user.organization_id,
            target_date=data.date,
            class_id=data.class_id,
            channels=channels,
            include_staff=False,
            triggered_by_user_id=user.id,
        )

    return {"status": "success", "message": f"Attendance marked for {len(data.attendances)} students."}


@router.get("/student/{student_id}/history")
async def student_attendance_history(
    student_id: int,
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Attendance timeline and summary percentage for a student (own records only for student/parent)."""
    if is_own_records_only(user) or not has_any_permission(user, "attendance.mark", "attendance.manage"):
        own = await own_student_ids(db, user)
        if student_id not in own:
            raise HTTPException(status_code=403, detail="You may only view your own attendance history")

    sp = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not sp:
        raise HTTPException(status_code=404, detail="Student not found")

    q = select(StudentAttendance).where(
        StudentAttendance.organization_id == user.organization_id,
        StudentAttendance.student_id == student_id,
    )
    if start_date:
        q = q.where(StudentAttendance.date >= start_date)
    if end_date:
        q = q.where(StudentAttendance.date <= end_date)
    rows = (await db.execute(q.order_by(StudentAttendance.date.desc()))).scalars().all()

    stats = summarize(r.status for r in rows)
    return {
        "student_id": student_id,
        "total_days": stats["total_marked"],
        "present_or_excused_days": stats["attended"],
        "absent_days": stats["absent"],
        "late_days": stats["late"],
        "excused_days": stats["excused"],
        "attendance_rate_percent": stats["attendance_rate_percent"],
        "records": [
            {
                "id": r.id,
                "date": str(r.date),
                "status": r.status,
                "remarks": r.remarks,
                "class_id": r.class_id,
            }
            for r in rows
        ],
    }


@router.get("/summary")
async def attendance_summary(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    today = date.today()
    res = await db.execute(
        select(StudentAttendance.status).where(
            StudentAttendance.organization_id == user.organization_id,
            StudentAttendance.date == today,
        )
    )
    stats = summarize(res.scalars().all())

    return {
        "date": today,
        "present_count": stats["attended"],
        "total_marked": stats["total_marked"],
        "late_count": stats["late"],
        "excused_count": stats["excused"],
        "absent_count": stats["absent"],
        "attendance_rate_percent": stats["attendance_rate_percent"],
    }


class NotifyAbsenteesRequest(BaseModel):
    att_date: Optional[date] = None
    class_id: Optional[int] = None
    channels: List[str] = Field(default_factory=lambda: ["call", "sms", "whatsapp", "email"])
    include_staff: bool = False


@router.get("/scheduler-status")
async def get_absentee_scheduler_status(
    user: User = Depends(require_permission("attendance.mark")),
    db: AsyncSession = Depends(get_db),
):
    """Return daily absentee scheduler configuration and today's absent student count."""
    today = date.today()
    absent_count = (
        await db.execute(
            select(func.count(StudentAttendance.id)).where(
                StudentAttendance.organization_id == user.organization_id,
                StudentAttendance.date == today,
                StudentAttendance.status == "absent",
            )
        )
    ).scalar() or 0
    return {
        **scheduler_config(),
        "today_absent_count": absent_count,
    }


@router.post("/notify-absentees")
async def trigger_absentee_notifications(
    body: Optional[NotifyAbsenteesRequest] = None,
    user: User = Depends(require_permission("attendance.mark")),
    db: AsyncSession = Depends(get_db),
):
    """Manually trigger parent Call/SMS/WhatsApp/Email notifications for absent students (and optionally staff)."""
    req = body or NotifyAbsenteesRequest()
    if req.class_id is not None and not await _class_in_org(db, req.class_id, user.organization_id):
        raise HTTPException(status_code=404, detail="Class not found")
    return await dispatch_absentee_notifications(
        db,
        org_id=user.organization_id,
        target_date=req.att_date,
        class_id=req.class_id,
        channels=req.channels,
        include_staff=req.include_staff,
        triggered_by_user_id=user.id,
    )
