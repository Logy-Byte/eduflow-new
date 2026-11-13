from typing import List
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import AcademicYear, User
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
