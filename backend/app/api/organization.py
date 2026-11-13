from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Organization, User
from app.schemas.schemas import OrganizationOut, OrganizationUpdate

router = APIRouter(prefix="/organization", tags=["Organization"])


@router.get("", response_model=OrganizationOut)
async def get_organization(user: User = Depends(get_current_user)):
    return user.organization


@router.put("", response_model=OrganizationOut)
async def update_organization(
    data: OrganizationUpdate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    org = user.organization
    for field, val in data.model_dump(exclude_unset=True).items():
        setattr(org, field, val)
    await db.commit()
    await db.refresh(org)
    return org
