import re
from typing import List, Optional, Dict, Any
from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission, has_any_permission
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
    class_ids = {s.class_id for s in slots}
    class_map: Dict[int, str] = {}
    if class_ids:
        c_res = await db.execute(select(SchoolClass).where(SchoolClass.id.in_(class_ids)))
        for c in c_res.scalars().all():
            class_map[c.id] = f"{c.name} - {c.section}"

    return [
        {
            "id": s.id,
            "class_id": s.class_id,
            "class_name": class_map.get(s.class_id),
            "subject_id": s.subject_id,
            "subject_name": s.subject.name if s.subject else ("Leisure / Free Period" if (s.slot_type or "regular") == "leisure" else None),
            "subject_color_key": s.subject.color_key if s.subject else None,
            "supports_update": True,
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
            "slot_type": s.slot_type or "regular",
        }
        for s in slots
    ]


@router.get("/availability")
async def get_teacher_availability(
    day_of_week: int = Query(..., ge=0, le=6),
    period_number: Optional[int] = Query(default=None, ge=1, le=12),
    start_time: Optional[str] = Query(default=None),
    end_time: Optional[str] = Query(default=None),
    class_id: Optional[int] = Query(default=None),
    shift_id: Optional[int] = Query(default=None),
    exclude_slot_id: Optional[int] = Query(default=None),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Return every faculty member with shift compatibility and period/time clash status."""
    org_id = user.organization_id
    if exclude_slot_id is not None:
        if not has_any_permission(user, "timetable.manage"):
            raise HTTPException(status_code=403, detail="Timetable management required")
        own = await db.execute(select(TimetableSlot.id).where(TimetableSlot.id == exclude_slot_id, TimetableSlot.organization_id == org_id))
        if own.scalar_one_or_none() is None:
            raise HTTPException(status_code=404, detail="Timetable slot not found")
    target_shift_id = shift_id
    if target_shift_id is None and class_id is not None:
        cls_obj = (
            await db.execute(select(SchoolClass).where(SchoolClass.id == class_id, SchoolClass.organization_id == org_id))
        ).scalar_one_or_none()
        if cls_obj:
            target_shift_id = cls_obj.shift_id

    tp_res = await db.execute(
        select(TeacherProfile)
        .options(selectinload(TeacherProfile.user), selectinload(TeacherProfile.shift))
        .where(TeacherProfile.organization_id == org_id)
        .order_by(TeacherProfile.id)
    )
    teachers = tp_res.scalars().all()

    day_slots_res = await db.execute(
        select(TimetableSlot)
        .options(selectinload(TimetableSlot.subject))
        .where(TimetableSlot.organization_id == org_id, TimetableSlot.day_of_week == day_of_week)
    )
    day_slots = [s for s in day_slots_res.scalars().all() if s.id != exclude_slot_id]
    c_ids = {sl.class_id for sl in day_slots}
    c_map: Dict[int, str] = {}
    if c_ids:
        cm_res = await db.execute(select(SchoolClass).where(SchoolClass.id.in_(c_ids)))
        for c in cm_res.scalars().all():
            c_map[c.id] = f"{c.name} - {c.section}"

    out = []
    for tp in teachers:
        if not tp.user:
            continue
        reason = None
        busy_class = None

        if target_shift_id is not None and tp.shift_id is not None and tp.shift_id != target_shift_id:
            t_shift = tp.shift.name if tp.shift else f"Shift #{tp.shift_id}"
            reason = f"Assigned to {t_shift}"

        if reason is None:
            for es in day_slots:
                if es.teacher_id != tp.user_id:
                    continue
                same_period = period_number is not None and es.period_number == period_number and (
                    target_shift_id is None or es.shift_id is None or es.shift_id == target_shift_id
                )
                overlaps = bool(start_time and end_time and times_overlap(start_time, end_time, es.start_time, es.end_time))
                if same_period or overlaps:
                    busy_class = c_map.get(es.class_id, f"Class #{es.class_id}")
                    reason = f"Busy in {busy_class} (P{es.period_number})"
                    break

        out.append({
            "user_id": tp.user_id,
            "profile_id": tp.id,
            "full_name": tp.user.full_name,
            "shift_id": tp.shift_id,
            "shift_name": tp.shift.name if tp.shift else None,
            "available": reason is None,
            "conflict_reason": reason,
            "busy_class": busy_class,
        })
    return out


@router.post("", response_model=TimetableSlotOut, status_code=status.HTTP_201_CREATED)
async def create_timetable_slot(
    data: TimetableSlotCreate,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    return await _save_timetable_slot(data, user, db)


@router.put("/{slot_id}", response_model=TimetableSlotOut)
async def update_timetable_slot(
    slot_id: int,
    data: TimetableSlotCreate,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(select(TimetableSlot).where(
        TimetableSlot.id == slot_id, TimetableSlot.organization_id == user.organization_id
    ).with_for_update())
    slot = res.scalar_one_or_none()
    if slot is None:
        raise HTTPException(status_code=404, detail="Timetable slot not found")
    return await _save_timetable_slot(data, user, db, existing=slot)


async def _save_timetable_slot(
    data: TimetableSlotCreate,
    user: User,
    db: AsyncSession,
    existing: Optional[TimetableSlot] = None,
):
    if not 0 <= data.day_of_week <= 6 or not 1 <= data.period_number <= 12:
        raise HTTPException(status_code=422, detail="Invalid timetable day or period")
    clock = re.compile(r"^(?:[01]\d|2[0-3]):[0-5]\d$")
    if not clock.fullmatch(data.start_time.strip()) or not clock.fullmatch(data.end_time.strip()) or data.start_time.strip() >= data.end_time.strip():
        raise HTTPException(status_code=422, detail="Use ordered 24-hour start/end times")
    slot_type = (data.slot_type or "regular").strip().lower()
    if slot_type not in ("regular", "leisure"):
        raise HTTPException(status_code=422, detail="slot_type must be 'regular' or 'leisure'")
    if slot_type == "regular" and data.subject_id is None:
        raise HTTPException(status_code=422, detail="subject_id is required for regular timetable slots")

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

    cls_obj = (
        await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id, SchoolClass.organization_id == org_id))
    ).scalar_one_or_none()
    resolved_shift_id = data.shift_id or (cls_obj.shift_id if cls_obj else None)

    # Shift compatibility check for faculty member
    if data.teacher_id is not None and resolved_shift_id is not None:
        tp = (
            await db.execute(
                select(TeacherProfile)
                .options(selectinload(TeacherProfile.shift), selectinload(TeacherProfile.user))
                .where(TeacherProfile.user_id == data.teacher_id, TeacherProfile.organization_id == org_id)
            )
        ).scalar_one_or_none()
        if tp and tp.shift_id is not None and tp.shift_id != resolved_shift_id:
            t_name = tp.user.full_name if tp.user else "This faculty member"
            t_shift = tp.shift.name if tp.shift else f"Shift #{tp.shift_id}"
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Shift Conflict: {t_name} is assigned to {t_shift} and cannot be scheduled in a different shift.",
            )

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
        if existing is not None and es.id == existing.id:
            continue
        same_period = es.period_number == data.period_number and (
            resolved_shift_id is None or es.shift_id is None or es.shift_id == resolved_shift_id
        )
        # Check time overlap or same period in the same shift
        if same_period or times_overlap(data.start_time, data.end_time, es.start_time, es.end_time):
            # A) Teacher Clash
            if data.teacher_id and es.teacher_id == data.teacher_id:
                t_name = es.teacher.full_name if es.teacher else "This faculty member"
                sub_name = es.subject.name if es.subject else "another class"
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Faculty Clash: {t_name} is already scheduled for '{sub_name}' (Period {es.period_number}, {es.start_time}-{es.end_time}) on {day_label}.",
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
                sub_name = es.subject.name if es.subject else ("Leisure Period" if (es.slot_type or "regular") == "leisure" else "another course")
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail=f"Batch Clash: This class/batch already has '{sub_name}' scheduled for Period {es.period_number} ({es.start_time}-{es.end_time}) on {day_label}.",
                )

    values = dict(
        class_id=data.class_id,
        subject_id=None if slot_type == "leisure" else data.subject_id,
        shift_id=resolved_shift_id,
        teacher_id=None if slot_type == "leisure" else data.teacher_id,
        room_id=data.room_id,
        day_of_week=data.day_of_week,
        period_number=data.period_number,
        start_time=data.start_time.strip(),
        end_time=data.end_time.strip(),
        slot_type=slot_type,
    )
    if existing is None:
        slot = TimetableSlot(organization_id=user.organization_id, **values)
        db.add(slot)
    else:
        slot = existing
        for key, value in values.items():
            setattr(slot, key, value)
    await db.commit()
    await db.refresh(slot)

    # Load details for response
    sub = None
    if slot.subject_id is not None:
        sub_res = await db.execute(select(Subject).where(Subject.id == slot.subject_id))
        sub = sub_res.scalar_one_or_none()

    teacher_name = None
    if slot.teacher_id:
        t_res = await db.execute(select(User).where(User.id == slot.teacher_id))
        t_obj = t_res.scalar_one_or_none()
        teacher_name = t_obj.full_name if t_obj else None

    room_num = None
    if slot.room_id:
        r_res = await db.execute(select(ClassRoom).where(ClassRoom.id == slot.room_id))
        r_obj = r_res.scalar_one_or_none()
        room_num = r_obj.room_number if r_obj else None

    shift_name = None
    if slot.shift_id:
        s_res = await db.execute(select(Shift).where(Shift.id == slot.shift_id))
        s_obj = s_res.scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    return {
        "id": slot.id,
        "class_id": slot.class_id,
        "class_name": f"{cls_obj.name} - {cls_obj.section}" if cls_obj else None,
        "subject_id": slot.subject_id,
        "subject_name": sub.name if sub else ("Leisure / Free Period" if slot_type == "leisure" else None),
        "subject_color_key": sub.color_key if sub else None,
        "supports_update": True,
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
        "slot_type": slot_type,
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


class TimetableCopyDayRequest(BaseModel):
    class_id: int
    source_day: int = Field(..., ge=0, le=6)
    target_days: List[int] = Field(..., min_length=1)
    replace_existing: bool = True


@router.post("/copy-day")
async def copy_day_timetable(
    body: TimetableCopyDayRequest,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Repeat one day's timetable for a class across multiple target days, skipping conflicting teachers/rooms."""
    org_id = user.organization_id
    cls_obj = (
        await db.execute(select(SchoolClass).where(SchoolClass.id == body.class_id, SchoolClass.organization_id == org_id))
    ).scalar_one_or_none()
    if not cls_obj:
        raise HTTPException(status_code=404, detail="Class not found")

    src_slots = (
        await db.execute(
            select(TimetableSlot)
            .where(
                TimetableSlot.organization_id == org_id,
                TimetableSlot.class_id == body.class_id,
                TimetableSlot.day_of_week == body.source_day,
            )
            .order_by(TimetableSlot.period_number)
        )
    ).scalars().all()
    if not src_slots:
        raise HTTPException(status_code=400, detail="Source day has no timetable slots to copy")

    targets = sorted({d for d in body.target_days if 0 <= d <= 6 and d != body.source_day})
    if not targets:
        raise HTTPException(status_code=400, detail="Select at least one valid target day different from source day")

    copied_count = 0
    skipped = []
    day_names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    for t_day in targets:
        if body.replace_existing:
            existing_target = (
                await db.execute(
                    select(TimetableSlot).where(
                        TimetableSlot.organization_id == org_id,
                        TimetableSlot.class_id == body.class_id,
                        TimetableSlot.day_of_week == t_day,
                    )
                )
            ).scalars().all()
            for old in existing_target:
                await db.delete(old)
            await db.flush()

        day_slots = (
            await db.execute(
                select(TimetableSlot).where(
                    TimetableSlot.organization_id == org_id,
                    TimetableSlot.day_of_week == t_day,
                )
            )
        ).scalars().all()

        for src in src_slots:
            resolved_shift = src.shift_id or cls_obj.shift_id
            conflict = None
            for es in day_slots:
                same_period = es.period_number == src.period_number and (
                    resolved_shift is None or es.shift_id is None or es.shift_id == resolved_shift
                )
                if same_period or times_overlap(src.start_time, src.end_time, es.start_time, es.end_time):
                    if src.teacher_id and es.teacher_id == src.teacher_id:
                        conflict = f"{day_names[t_day]} P{src.period_number}: teacher already busy"
                        break
                    if src.room_id and es.room_id == src.room_id:
                        conflict = f"{day_names[t_day]} P{src.period_number}: room already occupied"
                        break
                    if es.class_id == body.class_id:
                        conflict = f"{day_names[t_day]} P{src.period_number}: slot already exists"
                        break
            if conflict:
                skipped.append(conflict)
                continue

            new_slot = TimetableSlot(
                organization_id=org_id,
                class_id=body.class_id,
                subject_id=src.subject_id,
                shift_id=resolved_shift,
                teacher_id=src.teacher_id,
                room_id=src.room_id,
                day_of_week=t_day,
                period_number=src.period_number,
                start_time=src.start_time,
                end_time=src.end_time,
                slot_type=src.slot_type or "regular",
            )
            db.add(new_slot)
            day_slots.append(new_slot)
            copied_count += 1

    await db.commit()
    return {
        "copied_count": copied_count,
        "target_days": targets,
        "skipped": skipped,
    }
