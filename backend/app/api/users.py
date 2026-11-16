from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.core.permissions import ALL_PERMISSIONS, PERMISSION_GROUPS
from app.core.security import get_password_hash
from app.models import Role, User
from app.schemas.schemas import RoleCreate, RoleOut, RoleUpdate

router = APIRouter(prefix="/users", tags=["Users & Access Governance"])


def _unknown_permissions(requested, already_held=()):
    """Keys that are not in the catalog. Keys a role already stores are left alone so an
    edit of an older role is not blocked by a value that was saved before this check."""
    allowed = set(ALL_PERMISSIONS) | set(already_held or [])
    return sorted({p for p in requested if p not in allowed})


@router.get("")
async def list_users(
    user_type: Optional[str] = None,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(User)
        .options(selectinload(User.role), selectinload(User.campus))
        .where(User.organization_id == user.organization_id, User.is_active == True)
    )
    if user_type:
        query = query.where(User.user_type == user_type)

    res = await db.execute(query.order_by(User.full_name))
    users = res.scalars().all()

    return [
        {
            "id": u.id,
            "email": u.email,
            "full_name": u.full_name,
            "phone": u.phone,
            "user_type": u.user_type,
            "role_name": u.role.name if u.role else "Staff",
            "role_key": u.role.key if u.role else "staff",
            "campus_name": u.campus.name if u.campus else "Main Campus",
            "created_at": u.created_at,
        }
        for u in users
    ]


@router.get("/roles", response_model=List[RoleOut])
async def list_roles(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Role)
        .where(Role.organization_id == user.organization_id)
        .order_by(Role.id)
    )
    return res.scalars().all()


@router.get("/permissions/catalog")
async def get_permissions_catalog(user: User = Depends(get_current_user)):
    return {
        "groups": PERMISSION_GROUPS,
        "all_keys": ALL_PERMISSIONS,
    }


@router.post("/roles", response_model=RoleOut)
async def create_role(
    data: RoleCreate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    bad = _unknown_permissions(data.permissions)
    if bad:
        raise HTTPException(status_code=400, detail=f"Unknown permission: {', '.join(bad)}")
    dup = await db.execute(
        select(Role.id).where(Role.organization_id == user.organization_id, Role.key == data.key)
    )
    if dup.scalar_one_or_none() is not None:
        raise HTTPException(status_code=409, detail="A role with this key already exists")
    role = Role(
        organization_id=user.organization_id,
        name=data.name,
        key=data.key,
        description=data.description or "",
        permissions=data.permissions,
        is_system=False,
    )
    db.add(role)
    await db.commit()
    await db.refresh(role)
    return role


@router.put("/roles/{role_id}", response_model=RoleOut)
async def update_role(
    role_id: int,
    data: RoleUpdate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Role).where(Role.id == role_id, Role.organization_id == user.organization_id)
    )
    role = res.scalar_one_or_none()
    if not role:
        raise HTTPException(status_code=404, detail="Role not found")
    if role.key == "owner":
        raise HTTPException(status_code=400, detail="Cannot alter Owner role")

    if data.name:
        role.name = data.name
    if data.description is not None:
        role.description = data.description
    if data.permissions is not None:
        bad = _unknown_permissions(data.permissions, role.permissions or [])
        if bad:
            raise HTTPException(status_code=400, detail=f"Unknown permission: {', '.join(bad)}")
        role.permissions = data.permissions

    await db.commit()
    await db.refresh(role)
    return role
