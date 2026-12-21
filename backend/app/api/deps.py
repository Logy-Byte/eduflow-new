from datetime import datetime, timezone
from typing import List, Optional
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import OAuth2PasswordBearer
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.db import get_db
from app.core.permissions import ALL_PERMISSIONS
import hmac

from app.core.security import decode_token, password_fingerprint
from app.core.tenancy import extract_custom_domain, extract_tenant_slug
from app.models import ActivityLog, Campus, Organization, Role, StudentProfile, User

# auto_error=False so a request carrying only an API key is not rejected before the
# key is looked at; a request with neither still gets a 401 below.
oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/auth/login", auto_error=False)


async def get_request_org(request: Request, db: AsyncSession = Depends(get_db)) -> Optional[Organization]:
    slug = extract_tenant_slug(request)
    if slug:
        res = await db.execute(select(Organization).where(Organization.slug == slug, Organization.is_active == True))
        return res.scalar_one_or_none()
    custom_domain = extract_custom_domain(request)
    if custom_domain:
        res = await db.execute(
            select(Organization).where(
                Organization.custom_domain == custom_domain,
                Organization.dns_verified == True,
                Organization.is_active == True,
            )
        )
        return res.scalar_one_or_none()
    return None


async def get_current_user(
    request: Request,
    token: Optional[str] = Depends(oauth2_scheme),
    db: AsyncSession = Depends(get_db),
) -> User:
    payload = decode_token(token) if token else None
    if not payload and request.headers.get("x-api-key"):
        # A school's own integration can present an API key instead of a login. The key
        # acts as the person who created it, so its reach is their permissions.
        from app.api.api_keys import hash_key
        from app.models import ApiKey

        key_row = (
            await db.execute(
                select(ApiKey).where(
                    ApiKey.key_hash == hash_key(request.headers["x-api-key"].strip()),
                    ApiKey.revoked_at.is_(None),
                )
            )
        ).scalar_one_or_none()
        if not key_row or not key_row.created_by:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid API key")
        owner = (
            await db.execute(
                select(User)
                .options(selectinload(User.role), selectinload(User.organization).selectinload(Organization.plan))
                .where(User.id == key_row.created_by, User.organization_id == key_row.organization_id)
            )
        ).scalar_one_or_none()
        if not owner or not owner.is_active or not owner.organization or not owner.organization.is_active:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid API key")
        key_row.last_used_at = datetime.now()
        await db.commit()
        return owner
    if not payload or payload.get("type") != "access":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid or expired token")

    user_id = payload.get("sub")
    org_id = payload.get("org_id")
    if not user_id or not org_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid token claims")

    res = await db.execute(
        select(User)
        .options(selectinload(User.role), selectinload(User.organization).selectinload(Organization.plan))
        .where(User.id == int(user_id), User.organization_id == int(org_id))
    )
    user = res.scalar_one_or_none()
    if not user or not user.is_active:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="User not found or inactive")

    # Sessions issued after the password-change protection carry a `pv` claim that
    # must match the current password. Older tokens (no `pv`) are accepted until
    # they expire (access tokens last one day), so nobody is forced out on release.
    pv = payload.get("pv")
    if pv is not None and not hmac.compare_digest(str(pv), password_fingerprint(user.hashed_password)):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Session expired. Please sign in again.")

    if not user.organization or not user.organization.is_active:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Institution workspace is suspended")

    # Strict cross-tenant host check
    host_slug = extract_tenant_slug(request)
    if host_slug and host_slug != user.organization.slug:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Token does not belong to this institution")
    custom_host = extract_custom_domain(request)
    if custom_host and (not user.organization.dns_verified or user.organization.custom_domain != custom_host):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Token does not belong to this institution")

    return user


def get_user_permissions(user: User) -> List[str]:
    if user.is_platform_admin:
        return list(ALL_PERMISSIONS)
    if user.role:
        if user.role.key == "owner":
            return list(ALL_PERMISSIONS)
        return list(user.role.permissions or [])
    return []


def require_permission(permission: str):
    async def _guard(user: User = Depends(get_current_user)) -> User:
        perms = set(get_user_permissions(user))
        if permission not in perms:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Missing required permission: {permission}",
            )
        return user

    return _guard


def require_active_subscription(user: User = Depends(get_current_user)) -> User:
    org = user.organization
    if not org:
        raise HTTPException(status_code=403, detail="No institution found")
    now = datetime.now(timezone.utc)
    if org.subscription_status == "active":
        if org.subscription_ends_at and org.subscription_ends_at.replace(tzinfo=timezone.utc) < now:
            raise HTTPException(status_code=402, detail="Subscription expired. Please renew your plan.")
        return user
    if org.subscription_status == "trial":
        if org.trial_ends_at and org.trial_ends_at.replace(tzinfo=timezone.utc) < now:
            raise HTTPException(status_code=402, detail="Trial period ended. Please upgrade to a plan.")
        return user
    raise HTTPException(status_code=402, detail="No active institution subscription")


async def get_campus_context(
    request: Request,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> Optional[int]:
    """Resolves campus_id from request header or user's assigned campus."""
    header_val = request.headers.get("x-campus-id")
    if header_val:
        try:
            return int(header_val)
        except ValueError:
            pass
    return user.campus_id


async def record_activity(
    db: AsyncSession,
    org_id: int,
    user_id: Optional[int],
    action: str,
    entity_type: Optional[str] = None,
    entity_id: Optional[int] = None,
    details: Optional[dict] = None,
    ip_address: Optional[str] = None,
):
    try:
        log = ActivityLog(
            organization_id=org_id,
            user_id=user_id,
            action=action,
            entity_type=entity_type,
            entity_id=entity_id,
            details=details or {},
            ip_address=ip_address,
        )
        db.add(log)
        await db.commit()
    except Exception as e:
        print(f"[EduFlow ActivityLog] Error writing audit log: {e}")



def has_any_permission(user: User, *permissions: str) -> bool:
    """True when the user holds at least one of the listed permissions."""
    held = set(get_user_permissions(user))
    return any(p in held for p in permissions)


def require_any_permission(*permissions: str):
    async def _guard(user: User = Depends(get_current_user)) -> User:
        if not has_any_permission(user, *permissions):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"Missing required permission: {' or '.join(permissions)}",
            )
        return user

    return _guard


OWN_RECORDS_ONLY_USER_TYPES = ("parent", "student")


def is_own_records_only(user: User) -> bool:
    """True for logins that may only ever see their own linked records.

    This is a role rule, not a permission rule: a parent or student sees only
    their own children or their own profile even if their role happens to carry
    a broad permission such as students.view.
    """
    return (user.user_type or "").strip().lower() in OWN_RECORDS_ONLY_USER_TYPES


async def own_student_ids(db: AsyncSession, user: User) -> set:
    """Student profile ids this login may see as its own.

    A student sees their own profile. A parent sees the children explicitly
    linked through parent_user_id. A shared parent_email is not a link: it is
    free text on the student record and anyone could set it.
    """
    cond = (StudentProfile.user_id == user.id) | (StudentProfile.parent_user_id == user.id)

    res = await db.execute(
        select(StudentProfile.id).where(
            StudentProfile.organization_id == user.organization_id,
            cond,
        )
    )
    return set(res.scalars().all())
