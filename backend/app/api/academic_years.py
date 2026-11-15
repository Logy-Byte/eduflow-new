from datetime import date
from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import AcademicYear, Exam, SchoolClass, User
from app.schemas.schemas import AcademicYearCreate, AcademicYearOut

router = APIRouter(prefix="/academic-years", tags=["Academic Years"])


@router.get("", response_model=List[AcademicYearOut])
async def list_academic_years(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(AcademicYear)
        .where(AcademicYear.organization_id == user.organization_id)
        .order_by(AcademicYear.start_date.desc())
    )
    return res.scalars().all()


@router.post("", response_model=AcademicYearOut)
async def create_academic_year(
    data: AcademicYearCreate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.is_current:
        # unset others
        await db.execute(
            select(AcademicYear)
            .where(AcademicYear.organization_id == user.organization_id)
        )
        # update query
        res = await db.execute(select(AcademicYear).where(AcademicYear.organization_id == user.organization_id))
        for y in res.scalars().all():
            y.is_current = False

    ay = AcademicYear(
        organization_id=user.organization_id,
        name=data.name,
        start_date=data.start_date,
        end_date=data.end_date,
        is_current=data.is_current,
    )
    db.add(ay)
    await db.commit()
    await db.refresh(ay)
    return ay


class AcademicYearUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=50)
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    is_current: Optional[bool] = None


async def _get_own_year(db: AsyncSession, user: User, year_id: int) -> AcademicYear:
    res = await db.execute(
        select(AcademicYear).where(
            AcademicYear.id == year_id, AcademicYear.organization_id == user.organization_id
        )
    )
    year = res.scalar_one_or_none()
    if year is None:
        raise HTTPException(status_code=404, detail="Academic year not found")
    return year


@router.put("/{year_id}", response_model=AcademicYearOut)
async def update_academic_year(
    year_id: int,
    data: AcademicYearUpdate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    year = await _get_own_year(db, user, year_id)
    changes = data.model_dump(exclude_unset=True)
    for required in ("name", "start_date", "end_date", "is_current"):
        if required in changes and changes[required] is None:
            raise HTTPException(status_code=422, detail=f"{required} cannot be empty")
    start = changes.get("start_date", year.start_date)
    end = changes.get("end_date", year.end_date)
    if end < start:
        raise HTTPException(status_code=422, detail="End date must not be before the start date")
    if changes.get("is_current"):
        others = await db.execute(
            select(AcademicYear).where(
                AcademicYear.organization_id == user.organization_id, AcademicYear.id != year.id
            )
        )
        for other in others.scalars().all():
            other.is_current = False
    elif changes.get("is_current") is False and year.is_current:
        raise HTTPException(
            status_code=409,
            detail="Make another year current instead. An institution needs one current year.",
        )
    for key, value in changes.items():
        setattr(year, key, value)
    await db.commit()
    await db.refresh(year)
    return year


@router.delete("/{year_id}")
async def delete_academic_year(
    year_id: int,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    year = await _get_own_year(db, user, year_id)
    if year.is_current:
        raise HTTPException(
            status_code=409,
            detail="This is the current academic year. Make another year current first.",
        )
    used = []
    for label, model in (("classes", SchoolClass), ("exams", Exam)):
        n = (
            await db.execute(
                select(func.count()).select_from(model).where(model.academic_year_id == year.id)
            )
        ).scalar_one()
        if n:
            used.append(f"{n} {label}")
    if used:
        raise HTTPException(
            status_code=409,
            detail="This academic year is still used by " + ", ".join(used) + ". Move or remove them first.",
        )
    await db.delete(year)
    await db.commit()
    return {"deleted": True, "id": year_id}
