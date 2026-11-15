from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import (
    AcademicYear, Assignment, Campus, ClassRoom, ExamSchedule, FeeStructure,
    SchoolClass, Shift, StudentAttendance, StudentProfile, Subject,
    TimetableSlot, User,
)
from app.schemas.schemas import ClassRoomCreate, ClassRoomOut, SchoolClassCreate, SchoolClassOut

router = APIRouter(prefix="/classes", tags=["Classes, Batches & Rooms"])


class SchoolClassUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=80)
    section: Optional[str] = Field(None, min_length=1, max_length=20)
    campus_id: Optional[int] = None
    shift_id: Optional[int] = None
    academic_year_id: Optional[int] = None
    room_id: Optional[int] = None
    class_teacher_id: Optional[int] = None
    capacity: Optional[int] = Field(None, ge=1, le=1000)


async def _check_same_org(db: AsyncSession, user: User, values: dict) -> None:
    """Every related id must belong to the caller's organization."""
    checks = {
        "campus_id": Campus,
        "shift_id": Shift,
        "academic_year_id": AcademicYear,
        "room_id": ClassRoom,
        "class_teacher_id": User,
    }
    for field, model in checks.items():
        value = values.get(field)
        if value is None:
            continue
        found = await db.execute(
            select(model.id).where(model.id == value, model.organization_id == user.organization_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=422, detail=f"{field} does not exist in this institution")


async def _get_own_class(db: AsyncSession, user: User, class_id: int) -> SchoolClass:
    res = await db.execute(
        select(SchoolClass)
        .options(selectinload(SchoolClass.shift))
        .where(SchoolClass.id == class_id, SchoolClass.organization_id == user.organization_id)
    )
    c = res.scalar_one_or_none()
    if c is None:
        raise HTTPException(status_code=404, detail="Class not found")
    return c


def _class_out(c: SchoolClass) -> dict:
    return {
        "id": c.id,
        "name": c.name,
        "section": c.section,
        "campus_id": c.campus_id,
        "shift_id": c.shift_id,
        "shift_name": c.shift.name if c.shift else None,
        "room_id": c.room_id,
        "class_teacher_id": c.class_teacher_id,
        "capacity": c.capacity,
    }


@router.get("", response_model=List[SchoolClassOut])
async def list_classes(
    campus_id: Optional[int] = None,
    shift_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(SchoolClass)
        .options(selectinload(SchoolClass.shift))
        .where(SchoolClass.organization_id == user.organization_id)
    )
    if campus_id:
        query = query.where(SchoolClass.campus_id == campus_id)
    if shift_id:
        query = query.where(SchoolClass.shift_id == shift_id)

    res = await db.execute(query.order_by(SchoolClass.name, SchoolClass.section))
    classes = res.scalars().all()
    return [
        {
            "id": c.id,
            "name": c.name,
            "section": c.section,
            "campus_id": c.campus_id,
            "shift_id": c.shift_id,
            "shift_name": c.shift.name if c.shift else None,
            "room_id": c.room_id,
            "class_teacher_id": c.class_teacher_id,
            "capacity": c.capacity,
        }
        for c in classes
    ]


@router.post("", response_model=SchoolClassOut)
async def create_class(
    data: SchoolClassCreate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    await _check_same_org(db, user, data.model_dump())
    c = SchoolClass(
        organization_id=user.organization_id,
        campus_id=data.campus_id or user.campus_id,
        academic_year_id=data.academic_year_id,
        shift_id=data.shift_id,
        name=data.name,
        section=data.section,
        room_id=data.room_id,
        class_teacher_id=data.class_teacher_id,
        capacity=data.capacity,
    )
    db.add(c)
    await db.commit()
    await db.refresh(c)

    shift_name = None
    if c.shift_id:
        s_res = await db.execute(select(Shift).where(Shift.id == c.shift_id))
        s_obj = s_res.scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    return {
        "id": c.id,
        "name": c.name,
        "section": c.section,
        "campus_id": c.campus_id,
        "shift_id": c.shift_id,
        "shift_name": shift_name,
        "room_id": c.room_id,
        "class_teacher_id": c.class_teacher_id,
        "capacity": c.capacity,
    }


@router.get("/rooms", response_model=List[ClassRoomOut])
async def list_rooms(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(ClassRoom)
        .where(ClassRoom.organization_id == user.organization_id)
        .order_by(ClassRoom.building, ClassRoom.room_number)
    )
    return res.scalars().all()


@router.post("/rooms", response_model=ClassRoomOut)
async def create_room(
    data: ClassRoomCreate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    r = ClassRoom(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        room_number=data.room_number,
        building=data.building,
        capacity=data.capacity,
        room_type=data.room_type,
    )
    db.add(r)
    await db.commit()
    await db.refresh(r)
    return r


@router.put("/{class_id}", response_model=SchoolClassOut)
async def update_class(
    class_id: int,
    data: SchoolClassUpdate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    c = await _get_own_class(db, user, class_id)
    changes = data.model_dump(exclude_unset=True)
    for required in ("name", "section", "capacity"):
        if required in changes and changes[required] is None:
            raise HTTPException(status_code=422, detail=f"{required} cannot be empty")
    await _check_same_org(db, user, changes)
    for key, value in changes.items():
        setattr(c, key, value)
    await db.commit()
    c = await _get_own_class(db, user, class_id)
    return _class_out(c)


@router.delete("/{class_id}")
async def delete_class(
    class_id: int,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    c = await _get_own_class(db, user, class_id)
    dependents = {
        "students": StudentProfile,
        "subjects": Subject,
        "timetable slots": TimetableSlot,
        "attendance records": StudentAttendance,
        "assignments": Assignment,
        "exam schedules": ExamSchedule,
        "fee structures": FeeStructure,
    }
    used = []
    for label, model in dependents.items():
        n = (await db.execute(select(func.count()).select_from(model).where(model.class_id == c.id))).scalar_one()
        if n:
            used.append(f"{n} {label}")
    if used:
        raise HTTPException(
            status_code=409,
            detail="This class is still used by " + ", ".join(used) + ". Move or remove them first.",
        )
    await db.delete(c)
    await db.commit()
    return {"deleted": True, "id": class_id}
