from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.api.deps import get_current_user, require_permission, get_campus_context
from app.core.db import get_db
from app.models import ClassRoom, SchoolClass, User
from app.schemas.schemas import ClassRoomCreate, ClassRoomOut, SchoolClassCreate, SchoolClassOut

router = APIRouter(prefix="/classes", tags=["Classes & Rooms"])


@router.get("", response_model=List[SchoolClassOut])
async def list_classes(
    campus_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(SchoolClass).where(SchoolClass.organization_id == user.organization_id)
    if campus_id:
        query = query.where(SchoolClass.campus_id == campus_id)
    res = await db.execute(query.order_by(SchoolClass.name, SchoolClass.section))
    return res.scalars().all()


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
        name=data.name,
        section=data.section,
        room_id=data.room_id,
        class_teacher_id=data.class_teacher_id,
        capacity=data.capacity,
    )
    db.add(c)
    await db.commit()
    await db.refresh(c)
    return c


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
