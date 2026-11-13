from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import ClassRoom, Subject, TimetableSlot, User
from app.schemas.schemas import TimetableSlotCreate, TimetableSlotOut

router = APIRouter(prefix="/timetable", tags=["Timetable & Schedules"])


@router.get("", response_model=List[TimetableSlotOut])
async def list_timetable(
    class_id: Optional[int] = None,
    teacher_id: Optional[int] = None,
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
        )
        .where(TimetableSlot.organization_id == user.organization_id)
    )
    if class_id:
        query = query.where(TimetableSlot.class_id == class_id)
    if teacher_id:
        query = query.where(TimetableSlot.teacher_id == teacher_id)
    if day_of_week is not None:
        query = query.where(TimetableSlot.day_of_week == day_of_week)

    res = await db.execute(query.order_by(TimetableSlot.day_of_week, TimetableSlot.period_number))
    slots = res.scalars().all()

    return [
        {
            "id": s.id,
            "class_id": s.class_id,
            "subject_id": s.subject_id,
            "subject_name": s.subject.name if s.subject else None,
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


@router.post("", response_model=TimetableSlotOut)
async def create_timetable_slot(
    data: TimetableSlotCreate,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    slot = TimetableSlot(
        organization_id=user.organization_id,
        class_id=data.class_id,
        subject_id=data.subject_id,
        teacher_id=data.teacher_id,
        room_id=data.room_id,
        day_of_week=data.day_of_week,
        period_number=data.period_number,
        start_time=data.start_time,
        end_time=data.end_time,
    )
    db.add(slot)
    await db.commit()
    await db.refresh(slot)

    # Load details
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

    return {
        "id": slot.id,
        "class_id": slot.class_id,
        "subject_id": slot.subject_id,
        "subject_name": sub.name if sub else None,
        "teacher_id": slot.teacher_id,
        "teacher_name": teacher_name,
        "room_id": slot.room_id,
        "room_number": room_num,
        "day_of_week": slot.day_of_week,
        "period_number": slot.period_number,
        "start_time": slot.start_time,
        "end_time": slot.end_time,
    }
