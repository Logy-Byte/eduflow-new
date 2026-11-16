from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Campus, Shift, SchoolClass, StudentProfile, TeacherProfile, User
from app.schemas.schemas import ShiftCreate, ShiftUpdate, ShiftOut

router = APIRouter(prefix="/shifts", tags=["Shifts & Timing Management"])


@router.get("", response_model=List[ShiftOut])
async def list_shifts(
    campus_id: Optional[int] = None,
    shift_type: Optional[str] = None,
    include_inactive: bool = False,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """List all shifts/batches configured for the institution."""
    query = select(Shift).where(Shift.organization_id == user.organization_id)
    if campus_id:
        query = query.where(Shift.campus_id == campus_id)
    if shift_type:
        query = query.where(Shift.shift_type == shift_type)
    if not include_inactive:
        query = query.where(Shift.is_active == True)

    res = await db.execute(query.order_by(Shift.start_time, Shift.name))
    return res.scalars().all()


@router.post("", response_model=ShiftOut, status_code=status.HTTP_201_CREATED)
async def create_shift(
    data: ShiftCreate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Create a new shift or batch timing (e.g. Morning, Evening Crash Course, Weekend Batch)."""
    if data.campus_id is not None:
        found = await db.execute(
            select(Campus.id).where(Campus.id == data.campus_id, Campus.organization_id == user.organization_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=422, detail="campus_id does not exist in this institution")
    shift = Shift(
        organization_id=user.organization_id,
        campus_id=data.campus_id or user.campus_id,
        name=data.name.strip(),
        code=data.code.strip() if data.code else None,
        shift_type=data.shift_type or "regular",
        start_time=data.start_time.strip(),
        end_time=data.end_time.strip(),
        description=data.description,
        is_active=True,
    )
    db.add(shift)
    await db.commit()
    await db.refresh(shift)
    return shift


@router.get("/{shift_id}", response_model=ShiftOut)
async def get_shift(
    shift_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Shift).where(Shift.id == shift_id, Shift.organization_id == user.organization_id)
    )
    shift = res.scalar_one_or_none()
    if not shift:
        raise HTTPException(status_code=404, detail="Shift not found")
    return shift


@router.put("/{shift_id}", response_model=ShiftOut)
async def update_shift(
    shift_id: int,
    data: ShiftUpdate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Shift).where(Shift.id == shift_id, Shift.organization_id == user.organization_id)
    )
    shift = res.scalar_one_or_none()
    if not shift:
        raise HTTPException(status_code=404, detail="Shift not found")

    if data.name is not None:
        shift.name = data.name.strip()
    if data.code is not None:
        shift.code = data.code.strip()
    if data.shift_type is not None:
        shift.shift_type = data.shift_type
    if data.start_time is not None:
        shift.start_time = data.start_time.strip()
    if data.end_time is not None:
        shift.end_time = data.end_time.strip()
    if data.description is not None:
        shift.description = data.description
    if data.is_active is not None:
        shift.is_active = data.is_active

    await db.commit()
    await db.refresh(shift)
    return shift


@router.delete("/{shift_id}", status_code=status.HTTP_204_NO_CONTENT)
async def delete_shift(
    shift_id: int,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Shift).where(Shift.id == shift_id, Shift.organization_id == user.organization_id)
    )
    shift = res.scalar_one_or_none()
    if not shift:
        raise HTTPException(status_code=404, detail="Shift not found")

    shift.is_active = False
    await db.commit()
    return None


@router.get("/{shift_id}/stats")
async def get_shift_stats(
    shift_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Returns enrollment counts (classes, students, faculty) mapped to this shift."""
    res = await db.execute(
        select(Shift).where(Shift.id == shift_id, Shift.organization_id == user.organization_id)
    )
    shift = res.scalar_one_or_none()
    if not shift:
        raise HTTPException(status_code=404, detail="Shift not found")

    # Counts
    classes_cnt = (
        await db.execute(
            select(func.count(SchoolClass.id)).where(
                SchoolClass.shift_id == shift_id,
                SchoolClass.organization_id == user.organization_id,
            )
        )
    ).scalar_one()

    students_cnt = (
        await db.execute(
            select(func.count(StudentProfile.id)).where(
                StudentProfile.shift_id == shift_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one()

    teachers_cnt = (
        await db.execute(
            select(func.count(TeacherProfile.id)).where(
                TeacherProfile.shift_id == shift_id,
                TeacherProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one()

    return {
        "shift_id": shift.id,
        "name": shift.name,
        "shift_type": shift.shift_type,
        "timing": f"{shift.start_time} - {shift.end_time}",
        "classes_count": classes_cnt,
        "students_count": students_cnt,
        "teachers_count": teachers_cnt,
    }
