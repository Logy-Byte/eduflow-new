"""Internal platform-admin API: list schools and suspend or reactivate them.

Two things must both be true: the user has is_platform_admin in the database AND their email is in
the PLATFORM_ADMIN_EMAILS setting. With the setting empty (the default) nobody can use these routes. There is no delete: suspending
sets organizations.is_active to false, which blocks sign-in and makes get_current_user
refuse every existing access token on its next request. All data is kept.
"""
import hmac
import re
from datetime import date, datetime, timedelta, timezone
from typing import Literal, Optional

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, status
from fastapi.security import OAuth2PasswordBearer
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, record_activity
from app.core.config import settings
from app.core.db import get_db
from app.core.permissions import DEFAULT_ROLES
from app.core.tenancy import RESERVED_SLUGS
from app.api.invites import PENDING_HASH, issue_invite, send_invite_email
from app.models import AcademicYear, Campus, Organization, Plan, Role, User

router = APIRouter(prefix="/platform", tags=["Platform Admin"])
_optional_oauth2 = OAuth2PasswordBearer(tokenUrl="/api/auth/login", auto_error=False)


async def require_platform_admin(
    request: Request,
    token: Optional[str] = Depends(_optional_oauth2),
    x_platform_admin_key: Optional[str] = Header(default=None, alias="X-Platform-Admin-Key"),
    db: AsyncSession = Depends(get_db),
) -> Optional[User]:
    configured_key = (settings.PLATFORM_ADMIN_API_KEY or "").strip()
    if configured_key and x_platform_admin_key and hmac.compare_digest(x_platform_admin_key.strip(), configured_key):
        return None
    if not token:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Not authenticated")
    user = await get_current_user(request=request, token=token, db=db)
    if not user.is_platform_admin or (user.email or "").strip().lower() not in settings.platform_admin_emails:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Platform admin access required")
    return user


def _org_out(org: Organization, counts: Optional[dict] = None) -> dict:
    counts = counts or {}
    return {
        "id": org.id,
        "name": org.name,
        "slug": org.slug,
        "subdomain": org.slug,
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
    is_active: Optional[bool] = None,
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    page: Optional[int] = Query(None, ge=1),
    _: User = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    effective_active = is_active if is_active is not None else active
    effective_offset = (page - 1) * limit if page is not None else offset
    q = select(Organization).options(selectinload(Organization.plan))
    count_q = select(func.count(Organization.id))
    if search and search.strip():
        like = f"%{search.strip().lower()}%"
        cond = or_(func.lower(Organization.name).like(like), func.lower(Organization.slug).like(like),
                   func.lower(func.coalesce(Organization.email, "")).like(like))
        q, count_q = q.where(cond), count_q.where(cond)
    if effective_active is not None:
        q, count_q = q.where(Organization.is_active == effective_active), count_q.where(Organization.is_active == effective_active)
    total = (await db.execute(count_q)).scalar_one()
    orgs = (await db.execute(q.order_by(Organization.created_at.desc(), Organization.id.desc())
                             .limit(limit).offset(effective_offset))).scalars().all()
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


async def _set_active(org_id: int, active: bool, request: Request, admin: Optional[User], db: AsyncSession) -> dict:
    org = await _get_org(db, org_id)
    if not active and admin is not None and org.id == admin.organization_id:
        raise HTTPException(status_code=400, detail="You cannot suspend the school your own admin account belongs to")
    changed = bool(org.is_active) != active
    if changed:
        org.is_active = active
        await db.commit()
        await record_activity(
            db, org.id, admin.id if admin else None,
            "platform.school_reactivated" if active else "platform.school_suspended",
            entity_type="organization", entity_id=org.id,
            details={"by_platform_admin": admin.id if admin else "service"},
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


SUBDOMAIN_RE = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,46}[a-z0-9])?$")


class CreateSchoolRequest(BaseModel):
    """Every commercial and access choice is an explicit field: nothing here has a default."""
    school_name: str = Field(..., min_length=2, max_length=150)
    subdomain: str = Field(..., min_length=1, max_length=48)
    institution_type: Literal["k12_school", "college", "university", "institute"]
    owner_name: str = Field(..., min_length=2, max_length=100)
    owner_email: EmailStr
    phone: Optional[str] = Field(default=None, max_length=40)
    board_affiliation: Optional[str] = Field(default=None, max_length=100)
    plan_id: int
    trial_days: int = Field(..., ge=1, le=365)
    # The owner never gets a password from us. They set their own through an emailed, single-use link.
    send_invite_email: bool
    invite_valid_hours: int = Field(..., ge=1, le=168)


class ResendInviteRequest(BaseModel):
    invite_valid_hours: int = Field(..., ge=1, le=168)


@router.post("/organizations", status_code=status.HTTP_201_CREATED)
async def create_organization(
    req: CreateSchoolRequest,
    request: Request,
    admin: User = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    slug = req.subdomain.strip().lower()
    if not SUBDOMAIN_RE.match(slug) or "--" in slug:
        raise HTTPException(status_code=422, detail="Subdomain may use lowercase letters, numbers and single hyphens only")
    if slug in RESERVED_SLUGS:
        raise HTTPException(status_code=422, detail="That subdomain is reserved")
    if (await db.execute(select(Organization.id).where(Organization.slug == slug))).first():
        raise HTTPException(status_code=409, detail="That subdomain is already taken")
    plan = (await db.execute(select(Plan).where(Plan.id == req.plan_id, Plan.is_active == True))).scalar_one_or_none()  # noqa: E712
    if not plan:
        raise HTTPException(status_code=422, detail="Unknown or inactive plan")

    email = req.owner_email.lower().strip()
    now = datetime.now(timezone.utc)
    try:
        org = Organization(
            name=req.school_name.strip(), slug=slug, institution_type=req.institution_type,
            board_affiliation=(req.board_affiliation or "").strip() or None,
            email=email, phone=req.phone, plan_id=plan.id,
            subscription_status="trial", trial_ends_at=now + timedelta(days=req.trial_days),
            theme_config={"primaryColor": "#4f46e5", "mode": "light"}, is_active=True,
        )
        db.add(org)
        await db.flush()
        roles = {}
        for key, data in DEFAULT_ROLES.items():
            role = Role(organization_id=org.id, name=data["name"], key=key, description=data["description"],
                        permissions=data["permissions"], is_system=True)
            db.add(role)
            await db.flush()
            roles[key] = role
        campus = Campus(organization_id=org.id, name=f"{org.name} - Main Campus", code="CAMP-01", is_main=True, is_active=True)
        db.add(campus)
        await db.flush()
        year = now.year
        db.add(AcademicYear(organization_id=org.id, name=f"{year}-{year + 1}", start_date=date(year, 6, 1),
                            end_date=date(year + 1, 5, 31), is_current=True))
        await db.flush()
        # PENDING_HASH is not a valid password hash, so nobody can sign in as this owner until
        # they accept an invite and set their own password.
        owner = User(organization_id=org.id, campus_id=campus.id, role_id=roles["owner"].id, email=email,
                     hashed_password=PENDING_HASH, full_name=req.owner_name.strip(), phone=req.phone,
                     user_type="owner", is_platform_admin=False, is_active=True)
        db.add(owner)
        await db.commit()
    except IntegrityError:
        await db.rollback()
        raise HTTPException(status_code=409, detail="That subdomain is already taken")

    ip = request.client.host if request.client else None
    await record_activity(
        db, org.id, admin.id if admin else None, "platform.school_created", entity_type="organization", entity_id=org.id,
        details={"by_platform_admin": admin.id if admin else "service", "plan_id": plan.id, "trial_days": req.trial_days,
                 "invite_email": req.send_invite_email},
        ip_address=ip,
    )

    invite_sent = None
    if req.send_invite_email:
        invite_sent = await issue_and_send(db, org, owner, admin, req.invite_valid_hours, ip)

    org = await _get_org(db, org.id)
    counts = await _counts(db, [org.id])
    return {**_org_out(org, counts.get(org.id)), "owner_email": email, "owner_password_set": False,
            "invite_email_sent": invite_sent}


async def issue_and_send(db: AsyncSession, org: Organization, owner: User, admin: Optional[User], hours: int, ip) -> bool:
    token, invite_id = await issue_invite(db, org, owner, admin.id if admin else None, hours)
    sent = await send_invite_email(org, owner, token, invite_id, hours)
    await record_activity(
        db, org.id, admin.id if admin else None, "platform.owner_invite_sent" if sent else "platform.owner_invite_failed",
        entity_type="organization", entity_id=org.id,
        details={"by_platform_admin": admin.id if admin else "service", "valid_hours": hours}, ip_address=ip,
    )
    return sent


@router.post("/organizations/{org_id}/invite")
async def resend_owner_invite(
    org_id: int, req: ResendInviteRequest, request: Request,
    admin: Optional[User] = Depends(require_platform_admin), db: AsyncSession = Depends(get_db),
):
    """Send a fresh invite (older unused ones stop working). Only while the owner has not set a password:
    this route can never be used to take over an account that is already in use."""
    org = await _get_org(db, org_id)
    owner = (await db.execute(
        select(User).join(Role, User.role_id == Role.id)
        .where(User.organization_id == org.id, Role.key == "owner").order_by(User.id)
    )).scalars().first()
    if not owner:
        raise HTTPException(status_code=404, detail="This school has no owner account")
    if owner.hashed_password != PENDING_HASH:
        raise HTTPException(status_code=409, detail="The owner has already set a password")
    sent = await issue_and_send(db, org, owner, admin, req.invite_valid_hours,
                                request.client.host if request.client else None)
    return {"owner_email": owner.email, "invite_email_sent": sent}


class SubscriptionOverrideRequest(BaseModel):
    subscription_status: Optional[Literal["trial", "active", "expired", "cancelled", "suspended"]] = None
    extend_days: Optional[int] = Field(default=None, ge=1, le=3650)
    plan_id: Optional[int] = None


@router.get("/organizations/{org_id}/users")
async def list_organization_users(
    org_id: int,
    search: Optional[str] = Query(default=None, max_length=100),
    _: Optional[User] = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    await _get_org(db, org_id)
    q = select(User).options(selectinload(User.role)).where(User.organization_id == org_id)
    if search and search.strip():
        like = f"%{search.strip().lower()}%"
        q = q.where(or_(func.lower(User.email).like(like), func.lower(User.full_name).like(like)))
    rows = (await db.execute(q.order_by(User.id))).scalars().all()
    return [
        {
            "id": u.id,
            "organization_id": u.organization_id,
            "email": u.email,
            "full_name": u.full_name,
            "phone": u.phone,
            "user_type": u.user_type,
            "role_key": u.role.key if u.role else None,
            "is_active": bool(u.is_active),
            "created_at": u.created_at.isoformat() if u.created_at else None,
        }
        for u in rows
    ]


@router.post("/users/{user_id}/block")
async def block_user_account(
    user_id: int,
    request: Request,
    admin: Optional[User] = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    target = (await db.execute(select(User).where(User.id == user_id))).scalar_one_or_none()
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    if admin is not None and target.id == admin.id:
        raise HTTPException(status_code=400, detail="You cannot block your own account")
    changed = bool(target.is_active)
    target.is_active = False
    await db.commit()
    await record_activity(
        db, target.organization_id, admin.id if admin else None, "platform.user_blocked",
        entity_type="user", entity_id=target.id,
        details={"email": target.email, "by": admin.id if admin else "service"},
        ip_address=request.client.host if request.client else None,
    )
    return {"id": target.id, "email": target.email, "is_active": False, "changed": changed}


@router.post("/users/{user_id}/unblock")
async def unblock_user_account(
    user_id: int,
    request: Request,
    admin: Optional[User] = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    target = (await db.execute(select(User).where(User.id == user_id))).scalar_one_or_none()
    if not target:
        raise HTTPException(status_code=404, detail="User not found")
    changed = not bool(target.is_active)
    target.is_active = True
    await db.commit()
    await record_activity(
        db, target.organization_id, admin.id if admin else None, "platform.user_unblocked",
        entity_type="user", entity_id=target.id,
        details={"email": target.email, "by": admin.id if admin else "service"},
        ip_address=request.client.host if request.client else None,
    )
    return {"id": target.id, "email": target.email, "is_active": True, "changed": changed}


@router.post("/organizations/{org_id}/subscription")
async def override_subscription(
    org_id: int,
    body: SubscriptionOverrideRequest,
    request: Request,
    admin: Optional[User] = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    org = await _get_org(db, org_id)
    if body.plan_id is not None:
        plan = (await db.execute(select(Plan).where(Plan.id == body.plan_id))).scalar_one_or_none()
        if not plan:
            raise HTTPException(status_code=404, detail="Plan not found")
        org.plan_id = plan.id
    if body.subscription_status is not None:
        org.subscription_status = body.subscription_status
    if body.extend_days is not None:
        now = datetime.now(timezone.utc)
        if org.subscription_status == "trial":
            base = org.trial_ends_at if (org.trial_ends_at and org.trial_ends_at > now) else now
            org.trial_ends_at = base + timedelta(days=body.extend_days)
        else:
            base = org.subscription_ends_at if (org.subscription_ends_at and org.subscription_ends_at > now) else now
            org.subscription_ends_at = base + timedelta(days=body.extend_days)
    await db.commit()
    await record_activity(
        db, org.id, admin.id if admin else None, "platform.subscription_updated",
        entity_type="organization", entity_id=org.id,
        details=body.model_dump(exclude_none=True),
        ip_address=request.client.host if request.client else None,
    )
    org = await _get_org(db, org_id)
    counts = await _counts(db, [org.id])
    return _org_out(org, counts.get(org.id))


@router.get("/users/by-email")
async def find_users_by_email(
    email: str = Query(..., min_length=3),
    _: Optional[User] = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    clean = email.strip().lower()
    rows = (
        await db.execute(
            select(User).options(selectinload(User.organization)).where(func.lower(User.email) == clean)
        )
    ).scalars().all()
    return [
        {
            "id": u.id,
            "email": u.email,
            "full_name": u.full_name,
            "is_active": bool(u.is_active),
            "organization_id": u.organization_id,
            "organization_name": u.organization.name if u.organization else None,
            "organization_active": bool(u.organization.is_active) if u.organization else None,
        }
        for u in rows
    ]
