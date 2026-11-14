from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import ClassRoom, SchoolClass, Shift, User
from app.schemas.schemas import ClassRoomCreate, ClassRoomOut, SchoolClassCreate, SchoolClassOut

router = APIRouter(prefix="/classes", tags=["Classes, Batches & Rooms"])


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
