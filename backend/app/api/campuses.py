from typing import List
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Campus, User
from app.schemas.schemas import CampusCreate, CampusOut

router = APIRouter(prefix="/campuses", tags=["Campuses"])


@router.get("", response_model=List[CampusOut])
async def list_campuses(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Campus)
        .where(Campus.organization_id == user.organization_id, Campus.is_active == True)
        .order_by(Campus.is_main.desc(), Campus.name)
    )
    return res.scalars().all()


@router.post("", response_model=CampusOut)
async def create_campus(
    data: CampusCreate,
    user: User = Depends(require_permission("campuses.manage")),
    db: AsyncSession = Depends(get_db),
):
    campus = Campus(
        organization_id=user.organization_id,
        name=data.name,
        code=data.code,
        address=data.address,
        phone=data.phone,
        is_main=data.is_main,
        is_active=True,
    )
    db.add(campus)
    await db.commit()
    await db.refresh(campus)
    return campus
