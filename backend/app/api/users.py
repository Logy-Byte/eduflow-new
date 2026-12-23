from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.core.permissions import ALL_PERMISSIONS, PERMISSION_GROUPS
from app.core.security import get_password_hash
from app.models import InstitutionSettings, Role, User
from pydantic import BaseModel
from app.schemas.schemas import RoleCreate, RoleOut, RoleUpdate

router = APIRouter(prefix="/users", tags=["Users & Access Governance"])


class RoleAssign(BaseModel):
    role_id: int


def _unknown_permissions(requested, already_held=()):
    """Keys that are not in the catalog. Keys a role already stores are left alone so an
    edit of an older role is not blocked by a value that was saved before this check."""
    allowed = set(ALL_PERMISSIONS) | set(already_held or [])
    return sorted({p for p in requested if p not in allowed})


ROLES_SWITCH_OFF = (
    "Custom roles are switched off for this school. The built-in roles are listed as they "
    "are; a platform administrator turns custom roles on in institution settings before a "
    "role can be added, changed, deleted or handed to staff."
)


async def _roles_enabled(db: AsyncSession, org_id: int) -> bool:
    """A school that has never saved settings keeps the default, which is on.

    Only an explicit "off" turns custom roles off; a missing row is not a decision.
    """
    row = (
        await db.execute(
            select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
        )
    ).scalar_one_or_none()
    if row is None:
        return True
    return bool(row.custom_roles_enabled)


async def _require_roles_switch(db: AsyncSession, org_id: int) -> None:
    if not await _roles_enabled(db, org_id):
        raise HTTPException(status_code=403, detail=ROLES_SWITCH_OFF)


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


@router.get("/roles/state")
async def roles_state(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Whether this school may change roles at all, and how many staff hold each one."""
    enabled = await _roles_enabled(db, user.organization_id)
    counts = (
        await db.execute(
            select(User.role_id, func.count(User.id))
            .where(User.organization_id == user.organization_id, User.role_id.isnot(None))
            .group_by(User.role_id)
        )
    ).all()
    return {
        "custom_roles_enabled": enabled,
        "message": None if enabled else ROLES_SWITCH_OFF,
        "members": {str(role_id): count for role_id, count in counts},
    }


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
    await _require_roles_switch(db, user.organization_id)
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
    await _require_roles_switch(db, user.organization_id)
    if role.is_system or role.key == "owner":
        raise HTTPException(
            status_code=400,
            detail="A built-in role cannot be changed. Make a new role instead.",
        )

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


@router.delete("/roles/{role_id}")
async def delete_role(
    role_id: int,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Removes a role this school made. A built-in role stays, and so does one still in use."""
    res = await db.execute(
        select(Role).where(Role.id == role_id, Role.organization_id == user.organization_id)
    )
    role = res.scalar_one_or_none()
    if not role:
        raise HTTPException(status_code=404, detail="Role not found")
    await _require_roles_switch(db, user.organization_id)
    if role.is_system or role.key == "owner":
        raise HTTPException(status_code=400, detail="A built-in role cannot be deleted")
    holders = (
        await db.execute(select(func.count(User.id)).where(User.role_id == role.id))
    ).scalar_one()
    if holders:
        raise HTTPException(
            status_code=409,
            detail=f"{holders} staff member(s) still hold this role. Move them to another role first.",
        )
    from app.api.deps import record_activity

    await record_activity(
        db, user.organization_id, user.id, "roles.deleted",
        entity_type="role", entity_id=role.id,
        details={"key": role.key, "name": role.name},
    )
    await db.delete(role)
    await db.commit()
    return {"deleted": True, "id": role_id}


@router.put("/{user_id}/role")
async def set_user_role(
    user_id: int,
    data: RoleAssign,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Moves one staff member onto a role. Built-in roles can be handed out; none is edited."""
    target = await db.get(User, user_id)
    if not target or target.organization_id != user.organization_id:
        raise HTTPException(status_code=404, detail="Staff member not found")
    role = (
        await db.execute(
            select(Role).where(
                Role.id == data.role_id, Role.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not role:
        raise HTTPException(status_code=404, detail="Role not found")
    await _require_roles_switch(db, user.organization_id)
    if target.id == user.id:
        raise HTTPException(
            status_code=409, detail="You cannot change your own role. Ask another owner to do it."
        )
    previous = None
    if target.role_id:
        previous = (
            await db.execute(select(Role.key).where(Role.id == target.role_id))
        ).scalar_one_or_none()
    if previous == "owner":
        raise HTTPException(status_code=409, detail="The school owner's role cannot be changed")
    target.role_id = role.id
    from app.api.deps import record_activity

    await record_activity(
        db, user.organization_id, user.id, "roles.assigned",
        entity_type="user", entity_id=target.id,
        details={"from": previous, "to": role.key},
    )
    await db.commit()
    return {"user_id": target.id, "role": role.key, "previous": previous}
