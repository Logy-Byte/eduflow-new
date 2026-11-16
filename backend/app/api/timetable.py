from typing import List, Optional, Dict, Any
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import ClassRoom, SchoolClass, Shift, Subject, TeacherProfile, TimetableSlot, User
from app.schemas.schemas import TimetableSlotCreate, TimetableSlotOut

router = APIRouter(prefix="/timetable", tags=["Timetable & Schedules"])


def times_overlap(s1: str, e1: str, s2: str, e2: str) -> bool:
    """Returns True if [s1, e1) overlaps with [s2, e2). Works with HH:MM strings."""
    return max(s1, s2) < min(e1, e2)


def duration_hours(start: str, end: str) -> float:
    """Computes duration in hours between HH:MM and HH:MM."""
    try:
        sh, sm = map(int, start.split(":"))
        eh, em = map(int, end.split(":"))
        return max(0.0, (eh * 60 + em - (sh * 60 + sm)) / 60.0)
    except Exception:
        return 0.75  # Default ~45 mins


@router.get("", response_model=List[TimetableSlotOut])
async def list_timetable(
    class_id: Optional[int] = None,
    teacher_id: Optional[int] = None,
    shift_id: Optional[int] = None,
    day_of_week: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(TimetableSlot)
        .options(
            selectinload(TimetableSlot.subject),
            selectinload(TimetableSlot.teacher),
            selectinload(TimetableSlot.room),
            selectinload(TimetableSlot.shift),
        )
        .where(TimetableSlot.organization_id == user.organization_id)
    )
    if class_id:
        query = query.where(TimetableSlot.class_id == class_id)
    if teacher_id:
        query = query.where(TimetableSlot.teacher_id == teacher_id)
    if shift_id:
        query = query.where(TimetableSlot.shift_id == shift_id)
    if day_of_week is not None:
        query = query.where(TimetableSlot.day_of_week == day_of_week)

    res = await db.execute(query.order_by(TimetableSlot.day_of_week, TimetableSlot.start_time, TimetableSlot.period_number))
    slots = res.scalars().all()

    return [
        {
            "id": s.id,
            "class_id": s.class_id,
            "subject_id": s.subject_id,
            "subject_name": s.subject.name if s.subject else None,
            "shift_id": s.shift_id,
            "shift_name": s.shift.name if s.shift else None,
            "teacher_id": s.teacher_id,
            "teacher_name": s.teacher.full_name if s.teacher else None,
            "room_id": s.room_id,
            "room_number": s.room.room_number if s.room else None,
            "day_of_week": s.day_of_week,
            "period_number": s.period_number,
            "start_time": s.start_time,
            "end_time": s.end_time,
        }
        for s in slots
    ]


@router.post("", response_model=TimetableSlotOut, status_code=status.HTTP_201_CREATED)
async def create_timetable_slot(
    data: TimetableSlotCreate,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    # Every record the slot points to must belong to this institution.
    org_id = user.organization_id
    for model, value, label in (
        (SchoolClass, data.class_id, "Class"),
        (Subject, data.subject_id, "Subject"),
        (Shift, data.shift_id, "Shift"),
        (ClassRoom, data.room_id, "Room"),
        (User, data.teacher_id, "Faculty member"),
    ):
        if value is None:
            continue
        found = await db.execute(select(model.id).where(model.id == value, model.organization_id == org_id))
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"{label} not found")

    # ---------------- Collision & Conflict Detection ----------------
    # 1. Fetch all existing slots on this day_of_week for this institution
    day_slots_res = await db.execute(
        select(TimetableSlot)
        .options(
            selectinload(TimetableSlot.subject),
            selectinload(TimetableSlot.teacher),
            selectinload(TimetableSlot.room),
        )
        .where(
            TimetableSlot.organization_id == user.organization_id,
            TimetableSlot.day_of_week == data.day_of_week,
        )
    )
    existing_slots = day_slots_res.scalars().all()

    # Days mapping for error messages
    day_names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    day_label = day_names[data.day_of_week] if 0 <= data.day_of_week < len(day_names) else f"Day {data.day_of_week}"

    for es in existing_slots:
        # Check time overlap
        if times_overlap(data.start_time, data.end_time, es.start_time, es.end_time):
            # A) Teacher Clash
            if data.teacher_id and es.teacher_id == data.teacher_id:
                t_name = es.teacher.full_name if es.teacher else "This faculty member"
                sub_name = es.subject.name if es.subject else "another class"
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Faculty Clash: {t_name} is already scheduled for '{sub_name}' from {es.start_time} to {es.end_time} on {day_label}.",
                )

            # B) Room Clash
            if data.room_id and es.room_id == data.room_id:
                r_num = es.room.room_number if es.room else f"Room #{data.room_id}"
                sub_name = es.subject.name if es.subject else "another class"
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Room Collision: {r_num} is already occupied by '{sub_name}' from {es.start_time} to {es.end_time} on {day_label}.",
                )

            # C) Class / Batch Clash
            if es.class_id == data.class_id:
                sub_name = es.subject.name if es.subject else "another course"
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Batch Clash: This class/batch already has '{sub_name}' scheduled from {es.start_time} to {es.end_time} on {day_label}.",
                )

    slot = TimetableSlot(
        organization_id=user.organization_id,
        class_id=data.class_id,
        subject_id=data.subject_id,
        shift_id=data.shift_id,
        teacher_id=data.teacher_id,
        room_id=data.room_id,
        day_of_week=data.day_of_week,
        period_number=data.period_number,
        start_time=data.start_time.strip(),
        end_time=data.end_time.strip(),
    )
    db.add(slot)
    await db.commit()
    await db.refresh(slot)

    # Load details for response
    sub_res = await db.execute(select(Subject).where(Subject.id == data.subject_id))
    sub = sub_res.scalar_one_or_none()

    teacher_name = None
    if data.teacher_id:
        t_res = await db.execute(select(User).where(User.id == data.teacher_id))
        t_obj = t_res.scalar_one_or_none()
        teacher_name = t_obj.full_name if t_obj else None

    room_num = None
    if data.room_id:
        r_res = await db.execute(select(ClassRoom).where(ClassRoom.id == data.room_id))
        r_obj = r_res.scalar_one_or_none()
        room_num = r_obj.room_number if r_obj else None

    shift_name = None
    if data.shift_id:
        s_res = await db.execute(select(Shift).where(Shift.id == data.shift_id))
        s_obj = s_res.scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    return {
        "id": slot.id,
        "class_id": slot.class_id,
        "subject_id": slot.subject_id,
        "subject_name": sub.name if sub else None,
        "shift_id": slot.shift_id,
        "shift_name": shift_name,
        "teacher_id": slot.teacher_id,
        "teacher_name": teacher_name,
        "room_id": slot.room_id,
        "room_number": room_num,
        "day_of_week": slot.day_of_week,
        "period_number": slot.period_number,
        "start_time": slot.start_time,
        "end_time": slot.end_time,
    }


@router.delete("/{slot_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_timetable_slot(
    slot_id: int,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(TimetableSlot).where(
            TimetableSlot.id == slot_id,
            TimetableSlot.organization_id == user.organization_id,
        )
    )
    slot = res.scalar_one_or_none()
    if not slot:
        raise HTTPException(status_code=404, detail="Timetable slot not found")

    await db.delete(slot)
    await db.commit()
    return None


@router.get("/workload")
async def get_faculty_workload(
    campus_id: Optional[int] = None,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    """
    Computes faculty/lecturer workload metrics across all shifts and batches.
    Includes scheduled hours/week, capacity utilization %, and visiting faculty pay tally.
    """
    # 1. Fetch teachers
    t_query = (
        select(TeacherProfile)
        .options(selectinload(TeacherProfile.user), selectinload(TeacherProfile.department))
        .where(TeacherProfile.organization_id == user.organization_id)
    )
    if campus_id:
        t_query = t_query.where(TeacherProfile.campus_id == campus_id)

    teachers = (await db.execute(t_query)).scalars().all()

    # 2. Fetch all timetable slots
    slots_res = await db.execute(
        select(TimetableSlot).where(TimetableSlot.organization_id == user.organization_id)
    )
    all_slots = slots_res.scalars().all()

    # Map user_id to slots
    user_slots: Dict[int, List[TimetableSlot]] = {}
    for s in all_slots:
        if s.teacher_id:
            user_slots.setdefault(s.teacher_id, []).append(s)

    workload_report = []
    for tp in teachers:
        slots = user_slots.get(tp.user_id, [])
        total_hours = sum(duration_hours(s.start_time, s.end_time) for s in slots)
        max_hrs = tp.max_weekly_hours or 24.0
        utilization = round((total_hours / max_hrs * 100), 1) if max_hrs > 0 else 0.0

        workload_report.append({
            "teacher_id": tp.user_id,
            "full_name": tp.user.full_name if tp.user else "Unknown",
            "employee_code": tp.employee_code,
            "department": tp.department.name if tp.department else None,
            "designation": tp.designation,
            "employment_type": tp.employment_type or "permanent",
            "lectures_per_week": len(slots),
            "weekly_hours_scheduled": round(total_hours, 2),
            "max_weekly_hours": max_hrs,
            "utilization_pct": utilization,
            "is_overloaded": total_hours > max_hrs,
            "hourly_rate": tp.hourly_rate or 0.0,
            "estimated_weekly_compensation": round(total_hours * (tp.hourly_rate or 0.0), 2)
            if tp.employment_type in ("visiting_lecturer", "tutor") and tp.hourly_rate
            else None,
        })

    # Sort by highest workload utilization
    workload_report.sort(key=lambda x: x["utilization_pct"], reverse=True)
    return workload_report
