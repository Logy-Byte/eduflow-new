"""Internal platform-admin API: list schools and suspend or reactivate them.

Two things must both be true: the user has is_platform_admin in the database AND their email is in
the PLATFORM_ADMIN_EMAILS setting. With the setting empty (the default) nobody can use these routes. There is no delete: suspending
sets organizations.is_active to false, which blocks sign-in and makes get_current_user
refuse every existing access token on its next request. All data is kept.
"""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, record_activity
from app.core.config import settings
from app.core.db import get_db
from app.models import Organization, User

router = APIRouter(prefix="/platform", tags=["Platform Admin"])


async def require_platform_admin(user: User = Depends(get_current_user)) -> User:
    if not user.is_platform_admin or (user.email or "").strip().lower() not in settings.platform_admin_emails:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Platform admin access required")
    return user


def _org_out(org: Organization, counts: Optional[dict] = None) -> dict:
    counts = counts or {}
    return {
        "id": org.id,
        "name": org.name,
        "slug": org.slug,
        "institution_type": org.institution_type,
        "email": org.email,
        "phone": org.phone,
        "plan": org.plan.name if org.plan else None,
        "subscription_status": org.subscription_status,
        "trial_ends_at": org.trial_ends_at.isoformat() if org.trial_ends_at else None,
        "subscription_ends_at": org.subscription_ends_at.isoformat() if org.subscription_ends_at else None,
        "is_active": bool(org.is_active),
        "created_at": org.created_at.isoformat() if org.created_at else None,
        "user_counts": counts,
    }


async def _counts(db: AsyncSession, org_ids: list) -> dict:
    out = {i: {} for i in org_ids}
    if not org_ids:
        return out
    res = await db.execute(
        select(User.organization_id, User.user_type, func.count(User.id))
        .where(User.organization_id.in_(org_ids))
        .group_by(User.organization_id, User.user_type)
    )
    for org_id, user_type, n in res.all():
        out[org_id][user_type or "staff"] = n
    return out


async def _get_org(db: AsyncSession, org_id: int) -> Organization:
    res = await db.execute(
        select(Organization).options(selectinload(Organization.plan)).where(Organization.id == org_id)
    )
    org = res.scalar_one_or_none()
    if not org:
        raise HTTPException(status_code=404, detail="School not found")
    return org


@router.get("/organizations")
async def list_organizations(
    search: Optional[str] = Query(None, max_length=100),
    active: Optional[bool] = None,
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    _: User = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    q = select(Organization).options(selectinload(Organization.plan))
    count_q = select(func.count(Organization.id))
    if search and search.strip():
        like = f"%{search.strip().lower()}%"
        cond = or_(func.lower(Organization.name).like(like), func.lower(Organization.slug).like(like),
                   func.lower(func.coalesce(Organization.email, "")).like(like))
        q, count_q = q.where(cond), count_q.where(cond)
    if active is not None:
        q, count_q = q.where(Organization.is_active == active), count_q.where(Organization.is_active == active)
    total = (await db.execute(count_q)).scalar_one()
    orgs = (await db.execute(q.order_by(Organization.created_at.desc(), Organization.id.desc())
                             .limit(limit).offset(offset))).scalars().all()
    counts = await _counts(db, [o.id for o in orgs])
    return {"total": total, "items": [_org_out(o, counts.get(o.id)) for o in orgs]}


@router.get("/organizations/{org_id}")
async def get_organization(
    org_id: int,
    _: User = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    org = await _get_org(db, org_id)
    counts = await _counts(db, [org.id])
    return _org_out(org, counts.get(org.id))


async def _set_active(org_id: int, active: bool, request: Request, admin: User, db: AsyncSession) -> dict:
    org = await _get_org(db, org_id)
    if not active and org.id == admin.organization_id:
        raise HTTPException(status_code=400, detail="You cannot suspend the school your own admin account belongs to")
    changed = bool(org.is_active) != active
    if changed:
        org.is_active = active
        await db.commit()
        await record_activity(
            db, org.id, admin.id,
            "platform.school_reactivated" if active else "platform.school_suspended",
            entity_type="organization", entity_id=org.id,
            details={"by_platform_admin": admin.id},
            ip_address=request.client.host if request.client else None,
        )
    org = await _get_org(db, org_id)
    counts = await _counts(db, [org.id])
    return {**_org_out(org, counts.get(org.id)), "changed": changed}


@router.post("/organizations/{org_id}/suspend")
async def suspend_organization(
    org_id: int, request: Request,
    admin: User = Depends(require_platform_admin), db: AsyncSession = Depends(get_db),
):
    return await _set_active(org_id, False, request, admin, db)


@router.post("/organizations/{org_id}/reactivate")
async def reactivate_organization(
    org_id: int, request: Request,
    admin: User = Depends(require_platform_admin), db: AsyncSession = Depends(get_db),
):
    return await _set_active(org_id, True, request, admin, db)
