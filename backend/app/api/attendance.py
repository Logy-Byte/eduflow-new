from datetime import date
from typing import List, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, own_student_ids, require_permission
from app.core.db import get_db
from app.core.notifications.absentee_scheduler import dispatch_absentee_notifications, scheduler_config
from app.core.notifications.comms_service import comms_service
from app.models import SchoolClass, StudentAttendance, StudentProfile, User
from app.schemas.schemas import BatchAttendanceRequest, StudentAttendanceOut

router = APIRouter(prefix="/attendance", tags=["Attendance Hub"])


async def _class_in_org(db: AsyncSession, class_id: int, org_id: int) -> bool:
    res = await db.execute(
        select(SchoolClass.id).where(SchoolClass.id == class_id, SchoolClass.organization_id == org_id)
    )
    return res.scalar_one_or_none() is not None


@router.get("/class", response_model=List[StudentAttendanceOut])
async def get_class_attendance(
    class_id: int,
    att_date: Optional[date] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    target_date = att_date or date.today()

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
        )
    )
    records = res.scalars().all()

    # Staff who mark or manage attendance see the class. Everyone else sees only their own record(s).
    if not has_any_permission(user, "attendance.mark", "attendance.manage"):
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
            "status": r.status,
            "remarks": r.remarks,
        }
        for r in records
    ]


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
                status=item.status,
                remarks=item.remarks,
                marked_by=user.id,
            )
            db.add(rec)

    await db.commit()

    if notify_absent:
        school_name = user.organization.name if user.organization else "EduFlow"
        channels = {c.strip().lower() for c in (notify_channels or "email,sms,whatsapp,call").split(",") if c.strip()}
        for item in data.attendances:
            if item.status == "absent":
                sp = students_map.get(item.student_id)
                if not sp:
                    continue
                student_name = sp.user.full_name if sp.user else "Student"
                recipient_name = sp.parent_name or student_name
                alert_text = f"Absence Alert from {school_name}: {student_name} was marked absent on {data.date}."
                target_phone = sp.parent_phone or sp.emergency_contact or (sp.user.phone if sp.user else None)
                if target_phone:
                    for ch in ("sms", "whatsapp", "call"):
                        if ch in channels:
                            background_tasks.add_task(
                                comms_service.send_hub_message,
                                channel=ch,
                                to_phone=target_phone,
                                category="attendance",
                                recipient_name=recipient_name,
                                text=alert_text,
                            )
                target_email = sp.parent_email or (sp.user.email if sp.user else None)
                if target_email and "email" in channels:
                    background_tasks.add_task(
                        comms_service.send_categorized_email,
                        category="attendance",
                        to_email=target_email,
                        recipient_name=recipient_name,
                        context={"student_name": student_name, "date": str(data.date), "school_name": school_name},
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
    if not has_any_permission(user, "attendance.mark", "attendance.manage"):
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

    total = len(rows)
    present = sum(1 for r in rows if r.status in ("present", "late", "excused"))
    return {
        "student_id": student_id,
        "total_days": total,
        "present_or_excused_days": present,
        "absent_days": sum(1 for r in rows if r.status == "absent"),
        "attendance_rate_percent": round((present / total * 100), 1) if total else None,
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
    # Count total marked today
    res_present = await db.execute(
        select(func.count(StudentAttendance.id)).where(
            StudentAttendance.organization_id == user.organization_id,
            StudentAttendance.date == today,
            StudentAttendance.status == "present",
        )
    )
    present_count = res_present.scalar() or 0

    res_total = await db.execute(
        select(func.count(StudentAttendance.id)).where(
            StudentAttendance.organization_id == user.organization_id,
            StudentAttendance.date == today,
        )
    )
    total_marked = res_total.scalar() or 0

    rate = round((present_count / total_marked * 100), 1) if total_marked > 0 else None

    return {
        "date": today,
        "present_count": present_count,
        "total_marked": total_marked,
        "attendance_rate_percent": rate,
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
