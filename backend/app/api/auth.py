from datetime import datetime, date, timedelta, timezone
from typing import List, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request, status
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user
from app.core.config import settings
from app.core.db import get_db
from app.core.permissions import DEFAULT_ROLES, ALL_PERMISSIONS
from app.core.security import (
    create_access_token,
    create_handoff_token,
    create_refresh_token,
    create_reset_token,
    decode_reset_token,
    password_fingerprint,
    decode_token,
    get_password_hash,
    verify_password,
)
from app.core.tenancy import RESERVED_SLUGS, extract_custom_domain, extract_tenant_slug, slugify
from app.core.dns import (
    build_dns_instructions,
    generate_dns_token,
    normalize_custom_domain,
    validate_subdomain,
)
from app.models import AcademicYear, Campus, Organization, Plan, Role, User
from app.schemas.schemas import (
    ChangePasswordRequest,
    ForgotPasswordRequest,
    ResetPasswordRequest,
    LoginRequest,
    RegisterSchoolRequest,
    SwitchCampusRequest,
    TokenResponse,
)

public_router = APIRouter(prefix="/auth", tags=["Authentication"])
router = APIRouter(prefix="/auth", tags=["Authentication"])


@public_router.get("/tenant-context")
async def get_tenant_context(request: Request, db: AsyncSession = Depends(get_db)):
    """Resolve the current institution from request Host / X-Tenant-Host / X-Tenant-Slug before login."""
    host = (
        request.headers.get("x-tenant-host")
        or request.headers.get("x-forwarded-host")
        or request.headers.get("host")
        or ""
    ).split(",")[0].strip().split(":")[0].rstrip(".").lower()

    slug = extract_tenant_slug(request)
    if slug:
        org = (
            await db.execute(select(Organization).where(Organization.slug == slug))
        ).scalar_one_or_none()
        if org and org.is_active:
            return {
                "scoped": True,
                "mode": "subdomain",
                "host": host or f"{org.slug}.{settings.base_domain}",
                "slug": org.slug,
                "name": org.name,
                "institution_type": org.institution_type,
                "custom_domain": org.custom_domain if org.dns_verified else None,
                "dns_verified": bool(org.dns_verified),
            }
        return {
            "scoped": False,
            "mode": "portal",
            "host": host,
            "slug": None,
            "name": None,
            "reason": "Institution workspace not found or suspended" if org else "Institution not found",
        }

    custom_domain = extract_custom_domain(request)
    if custom_domain:
        org = (
            await db.execute(
                select(Organization).where(Organization.custom_domain == custom_domain)
            )
        ).scalar_one_or_none()
        if org and org.is_active and org.dns_verified:
            return {
                "scoped": True,
                "mode": "custom_domain",
                "host": custom_domain,
                "slug": org.slug,
                "name": org.name,
                "institution_type": org.institution_type,
                "custom_domain": org.custom_domain,
                "dns_verified": True,
            }
        return {
            "scoped": False,
            "mode": "portal",
            "host": custom_domain,
            "slug": None,
            "name": None,
            "unverified_custom_domain": bool(org and not org.dns_verified),
            "reason": (
                "Custom domain DNS is not verified yet."
                if (org and not org.dns_verified)
                else "Custom domain is not active."
            ),
        }

    return {
        "scoped": False,
        "mode": "portal",
        "host": host,
        "slug": None,
        "name": None,
    }


@public_router.get("/domain-allowed")
async def domain_allowed(
    domain: str,
    db: AsyncSession = Depends(get_db),
):
    """On-Demand TLS check (e.g. Caddy `ask`): allow SSL issuance only for verified custom domains."""
    host = (domain or "").strip().lower().split(":")[0].rstrip(".")
    if not host:
        raise HTTPException(status_code=403, detail="Domain not allowed")
    base = settings.base_domain
    if host == base or host == f"www.{base}" or (
        host.endswith(f".{base}") and "." not in host[: -len(base) - 1]
    ):
        return {"allowed": True, "domain": host}

    org = (
        await db.execute(
            select(Organization.id).where(
                Organization.custom_domain == host,
                Organization.dns_verified == True,
                Organization.is_active == True,
            )
        )
    ).first()
    if not org:
        raise HTTPException(status_code=403, detail="Domain not verified or inactive")
    return {"allowed": True, "domain": host}


@public_router.get("/check-subdomain")
async def check_subdomain(
    subdomain: str,
    db: AsyncSession = Depends(get_db),
):
    """Check whether a desired institution subdomain is valid, unreserved, and available."""
    try:
        slug = validate_subdomain(subdomain)
    except ValueError as exc:
        return {
            "subdomain": (subdomain or "").strip().lower(),
            "available": False,
            "reason": str(exc),
            "host": None,
            "tenant_url": None,
        }

    existing = (
        await db.execute(select(Organization.id).where(Organization.slug == slug))
    ).first()
    if existing:
        return {
            "subdomain": slug,
            "available": False,
            "reason": "That subdomain is already taken",
            "host": f"{slug}.{settings.base_domain}",
            "tenant_url": settings.tenant_url(slug),
        }

    return {
        "subdomain": slug,
        "available": True,
        "reason": None,
        "host": f"{slug}.{settings.base_domain}",
        "tenant_url": settings.tenant_url(slug),
    }


@public_router.post("/register-school")
async def register_school(
    req: RegisterSchoolRequest,
    background_tasks: BackgroundTasks,
    db: AsyncSession = Depends(get_db)
):
    """Creates a new School/Institute tenant with default campus, academic year, and owner."""
    explicit_sub = (req.desired_subdomain or "").strip()
    if explicit_sub:
        try:
            slug = validate_subdomain(explicit_sub)
        except ValueError as exc:
            raise HTTPException(status_code=422, detail=str(exc))
        res = await db.execute(select(Organization).where(Organization.slug == slug))
        if res.scalar_one_or_none():
            raise HTTPException(status_code=409, detail="That subdomain is already taken")
    else:
        slug = slugify(req.school_name)
        if slug in RESERVED_SLUGS:
            slug = f"{slug}-school"
        res = await db.execute(select(Organization).where(Organization.slug == slug))
        if res.scalar_one_or_none():
            slug = f"{slug}-{datetime.now().strftime('%M%S')}"

    try:
        custom_domain = normalize_custom_domain(req.custom_domain)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc))

    dns_token = None
    if custom_domain:
        existing_domain = (
            await db.execute(
                select(Organization.id).where(Organization.custom_domain == custom_domain)
            )
        ).first()
        if existing_domain:
            raise HTTPException(status_code=409, detail="That custom domain is already registered")
        dns_token = generate_dns_token()

    # Default Plan (Growth Academy or default)
    plan_res = await db.execute(select(Plan).where(Plan.is_active == True).order_by(Plan.id))
    default_plan = plan_res.scalars().first()

    now = datetime.now(timezone.utc)
    trial_ends = now + timedelta(days=14)

    # 1. Create Organization
    org = Organization(
        name=req.school_name,
        slug=slug,
        custom_domain=custom_domain,
        dns_verified=False,
        dns_verification_token=dns_token,
        institution_type=req.institution_type or "k12_school",
        board_affiliation=(req.board_affiliation or "").strip() or None,
        email=req.admin_email,
        phone=req.phone,
        plan_id=default_plan.id if default_plan else None,
        subscription_status="trial",
        trial_ends_at=trial_ends,
        theme_config={"primaryColor": "#4f46e5", "mode": "light"},
        is_active=True,
    )
    db.add(org)
    await db.flush()

    # 2. Create Built-in Roles
    roles_map = {}
    for role_key, role_data in DEFAULT_ROLES.items():
        role = Role(
            organization_id=org.id,
            name=role_data["name"],
            key=role_key,
            description=role_data["description"],
            permissions=role_data["permissions"],
            is_system=True,
        )
        db.add(role)
        await db.flush()
        roles_map[role_key] = role

    # 3. Create Default Campus
    main_campus = Campus(
        organization_id=org.id,
        name=f"{req.school_name} - Main Campus",
        code="CAMP-01",
        is_main=True,
        is_active=True,
    )
    db.add(main_campus)
    await db.flush()

    # 4. Create Default Academic Year (2026-2027)
    curr_year = datetime.now().year
    acad_year = AcademicYear(
        organization_id=org.id,
        name=f"{curr_year}-{curr_year + 1}",
        start_date=date(curr_year, 6, 1),
        end_date=date(curr_year + 1, 5, 31),
        is_current=True,
    )
    db.add(acad_year)
    await db.flush()

    # 5. No starter classes: a new institution starts empty and the admin adds classes.

    # 6. Create Owner User
    owner_role = roles_map["owner"]
    owner_user = User(
        organization_id=org.id,
        campus_id=main_campus.id,
        role_id=owner_role.id,
        email=req.admin_email.lower().strip(),
        hashed_password=get_password_hash(req.admin_password),
        full_name=req.admin_name,
        phone=req.phone,
        user_type="owner",
        is_platform_admin=False,
        is_active=True,
    )
    db.add(owner_user)
    await db.commit()
    await db.refresh(owner_user)

    handoff_token = create_handoff_token(owner_user.id, org.id, main_campus.id)
    tenant_url = settings.tenant_url(org.slug)

    # Queue Welcome Email via Mailflow
    try:
        from app.core.notifications.email_service import email_service
        first_name = req.admin_name.strip().split()[0] if req.admin_name else "Administrator"
        login_url = f"{tenant_url}/login"
        background_tasks.add_task(
            email_service.send_email,
            template_key="welcome_email",
            to_email=req.admin_email.lower().strip(),
            context={
                "first_name": first_name,
                "username": req.admin_email.lower().strip(),
                "email": req.admin_email.lower().strip(),
                "login_url": login_url,
                "platform_name": "EduFlow",
            },
        )
    except Exception as e:
        print(f"[EduFlow Register] Failed to queue welcome email: {e}", flush=True)

    # Optionally provision subdomain in cPanel when CPANELFLOW_AUTO_SUBDOMAIN=true
    try:
        from app.core.cpanel.cpanel_service import cpanel_service
        if cpanel_service.auto_subdomain_enabled():
            background_tasks.add_task(
                cpanel_service.create_subdomain,
                org.slug,
                root_domain=settings.base_domain,
            )
    except Exception as e:
        print(f"[EduFlow Register] Failed to queue cPanel subdomain: {e}", flush=True)

    return {
        "status": "success",
        "message": f"School '{req.school_name}' registered successfully with 14-day trial.",
        "slug": org.slug,
        "tenant_url": tenant_url,
        "handoff_token": handoff_token,
        "dns": build_dns_instructions(org),
    }


@public_router.post("/login", response_model=TokenResponse)
async def login(req: LoginRequest, request: Request, db: AsyncSession = Depends(get_db)):
    email = req.email.lower().strip()
    slug = extract_tenant_slug(request)
    custom_domain = None if slug else extract_custom_domain(request)

    query = (
        select(User)
        .options(
            selectinload(User.role),
            selectinload(User.organization).selectinload(Organization.plan),
            selectinload(User.campus),
        )
        .join(Organization, User.organization_id == Organization.id)
        .where(User.email == email, User.is_active == True)
    )

    if slug:
        query = query.where(Organization.slug == slug)
    elif custom_domain:
        query = query.where(
            Organization.custom_domain == custom_domain,
            Organization.dns_verified == True,
        )

    res = await db.execute(query)
    users = res.scalars().all()

    if not users:
        raise HTTPException(status_code=401, detail="Invalid email or password")

    user = None
    for u in users:
        if verify_password(req.password, u.hashed_password):
            user = u
            break

    if not user:
        raise HTTPException(status_code=401, detail="Invalid email or password")

    if user.mfa_enabled:
        from app.core.totp import use_recovery_code, verify_code

        if not req.mfa_code:
            # A correct password is not a session when two-factor is on.
            raise HTTPException(status_code=401, detail="mfa_required")
        if not verify_code(user.mfa_secret, req.mfa_code):
            ok, left = use_recovery_code(req.mfa_code, user.mfa_recovery_codes)
            if not ok:
                raise HTTPException(status_code=401, detail="Invalid code")
            user.mfa_recovery_codes = left
            await db.commit()

    org = user.organization
    if not org.is_active:
        raise HTTPException(status_code=403, detail="School account is suspended")

    # Get campuses for this org
    campuses_res = await db.execute(select(Campus).where(Campus.organization_id == org.id, Campus.is_active == True))
    campuses = [
        {"id": c.id, "name": c.name, "code": c.code, "is_main": c.is_main}
        for c in campuses_res.scalars().all()
    ]

    active_campus_id = user.campus_id or (campuses[0]["id"] if campuses else None)

    token_data = {
        "sub": str(user.id),
        "org_id": org.id,
        "campus_id": active_campus_id,
        "email": user.email,
        "role_key": user.role.key if user.role else "teacher",
        "pv": password_fingerprint(user.hashed_password),
    }
    access_token = create_access_token(token_data)
    refresh_token = create_refresh_token(token_data)

    permissions = list(ALL_PERMISSIONS) if (user.is_platform_admin or (user.role and user.role.key == "owner")) else list(user.role.permissions or [])

    return {
        "access_token": access_token,
        "token_type": "bearer",
        "refresh_token": refresh_token,
        "user": {
            "id": user.id,
            "email": user.email,
            "full_name": user.full_name,
            "user_type": user.user_type,
            "role_key": user.role.key if user.role else "staff",
            "role_name": user.role.name if user.role else "Staff",
            "campus_id": active_campus_id,
            "permissions": permissions,
        },
        "organization": {
            "id": org.id,
            "name": org.name,
            "slug": org.slug,
            "custom_domain": org.custom_domain,
            "dns_verified": bool(org.dns_verified),
            "dns_verification_token": org.dns_verification_token,
            "institution_type": org.institution_type,
            "board_affiliation": org.board_affiliation,
            "currency": org.currency,
            "timezone": org.timezone,
            "subscription_status": org.subscription_status,
            "plan_name": org.plan.name if org.plan else "Trial",
        },
        "campuses": campuses,
    }


def _preferred_tenant_url(org: Organization) -> str:
    if org.custom_domain and org.dns_verified:
        return f"{settings.public_scheme}://{org.custom_domain}"
    return settings.tenant_url(org.slug)


@public_router.get("/find-school")
async def find_school(q: str, db: AsyncSession = Depends(get_db)):
    """Allows user to find their school by email, school slug, or verified custom domain."""
    term = q.strip().lower()
    if len(term) < 2:
        return {"found": False, "institutions": []}

    # Check if term is slug or verified custom domain
    res_slug = await db.execute(
        select(Organization).where(
            ((Organization.slug == term) | ((Organization.custom_domain == term) & (Organization.dns_verified == True))),
            Organization.is_active == True,
        )
    )
    org_by_slug = res_slug.scalar_one_or_none()
    if org_by_slug:
        return {
            "found": True,
            "institutions": [{
                "id": org_by_slug.id,
                "name": org_by_slug.name,
                "slug": org_by_slug.slug,
                "custom_domain": org_by_slug.custom_domain if org_by_slug.dns_verified else None,
                "tenant_url": _preferred_tenant_url(org_by_slug),
            }]
        }

    # Search by user email
    res_users = await db.execute(
        select(Organization)
        .where(
            Organization.id.in_(select(User.organization_id).where(User.email == term)),
            Organization.is_active == True,
        )
        .order_by(Organization.id)
    )
    orgs = res_users.scalars().all()
    return {
        "found": len(orgs) > 0,
        "institutions": [
            {
                "id": o.id,
                "name": o.name,
                "slug": o.slug,
                "custom_domain": o.custom_domain if o.dns_verified else None,
                "tenant_url": _preferred_tenant_url(o),
            }
            for o in orgs
        ]
    }


@router.post("/switch-campus")
async def switch_campus(
    req: SwitchCampusRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # verify campus belongs to org
    res = await db.execute(select(Campus).where(Campus.id == req.campus_id, Campus.organization_id == current_user.organization_id))
    campus = res.scalar_one_or_none()
    if not campus:
        raise HTTPException(status_code=404, detail="Campus not found")

    current_user.campus_id = campus.id
    await db.commit()

    token_data = {
        "sub": str(current_user.id),
        "org_id": current_user.organization_id,
        "campus_id": campus.id,
        "email": current_user.email,
        "role_key": current_user.role.key if current_user.role else "teacher",
        "pv": password_fingerprint(current_user.hashed_password),
    }
    return {
        "status": "success",
        "campus_id": campus.id,
        "campus_name": campus.name,
        "access_token": create_access_token(token_data),
    }


@router.post("/change-password")
async def change_password(
    req: ChangePasswordRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Self-service only: changes the signed-in user's own password."""
    if not verify_password(req.current_password, current_user.hashed_password):
        raise HTTPException(status_code=400, detail="Current password is incorrect")
    if req.new_password == req.current_password:
        raise HTTPException(status_code=400, detail="New password must be different")
    current_user.hashed_password = get_password_hash(req.new_password)
    await db.commit()
    # Other sessions stop working (their `pv` no longer matches). Give this device a
    # fresh token so the person who just changed the password stays signed in.
    token_data = {
        "sub": str(current_user.id),
        "org_id": current_user.organization_id,
        "campus_id": current_user.campus_id,
        "email": current_user.email,
        "role_key": current_user.role.key if current_user.role else "teacher",
        "pv": password_fingerprint(current_user.hashed_password),
    }
    return {
        "status": "success",
        "access_token": create_access_token(token_data),
        "refresh_token": create_refresh_token(token_data),
    }


@router.get("/me")
async def me(user: User = Depends(get_current_user)):
    perms = ALL_PERMISSIONS if (user.is_platform_admin or (user.role and user.role.key == "owner")) else (user.role.permissions if user.role else [])

    return {
        "id": user.id,
        "email": user.email,
        "full_name": user.full_name,
        "user_type": user.user_type,
        "phone": user.phone,
        "avatar_url": user.avatar_url,
        "role_key": user.role.key if user.role else "staff",
        "role_name": user.role.name if user.role else "Staff",
        "campus_id": user.campus_id,
        "permissions": list(perms),
        "organization": {
            "id": user.organization.id,
            "name": user.organization.name,
            "slug": user.organization.slug,
            "custom_domain": user.organization.custom_domain,
            "dns_verified": bool(user.organization.dns_verified),
            "dns_verification_token": user.organization.dns_verification_token,
            "institution_type": user.organization.institution_type,
            "board_affiliation": user.organization.board_affiliation,
            "subscription_status": user.organization.subscription_status,
        }
    }

# --- Self-service password reset -------------------------------------------------
# The reset link carries a short-lived token bound to the current password hash
# (`pv`), so it works once: changing the password makes the token stale.

RESET_TOKEN_MINUTES = 30


def _reset_link(slug: Optional[str], token: str) -> str:
    base = settings.tenant_url(slug) if slug else f"{settings.public_scheme}://{settings.base_domain}"
    return f"{base}/?reset_token={token}"


async def _find_user_for_reset(db: AsyncSession, email: str, slug: Optional[str]):
    normalized = (email or "").strip().lower()
    stmt = select(User).where(func.lower(User.email) == normalized)
    if slug:
        stmt = stmt.join(Organization, User.organization_id == Organization.id).where(
            Organization.slug == slug
        )
    return (await db.execute(stmt.limit(1))).scalar_one_or_none()


@public_router.post("/forgot-password")
async def forgot_password(
    req: ForgotPasswordRequest,
    request: Request,
    db: AsyncSession = Depends(get_db),
):
    """Send a reset link. The answer is the same whether or not the address exists,
    so the screen cannot be used to discover who has an account."""
    slug = extract_tenant_slug(request)
    user = await _find_user_for_reset(db, req.email, slug)
    if user and user.is_active:
        token = create_reset_token(user)
        org = await db.get(Organization, user.organization_id)
        first = (user.full_name or "").strip().split()[0] if (user.full_name or "").strip() else "there"
        try:
            from app.core.notifications.email_service import email_service
            await email_service.send_email(
                template_key="password_reset",
                to_email=user.email,
                context={
                    "name": user.full_name,
                    "first_name": first,
                    "username": user.email,
                    "email": user.email,
                    "reset_url": _reset_link(slug or (org.slug if org else None), token),
                    "reset_link": _reset_link(slug or (org.slug if org else None), token),
                    "valid_minutes": RESET_TOKEN_MINUTES,
                    "expires_minutes": RESET_TOKEN_MINUTES,
                    "platform_name": "EduFlow",
                    "school_name": org.name if org else "",
                },
                idempotency_key=email_service.new_idempotency_key("password-reset", user.id),
            )
        except Exception as exc:  # the request itself must not fail on a mail problem
            print(f"[EduFlow Auth] Password reset email failed: {type(exc).__name__}", flush=True)
    return {"status": "sent", "message": "If that address has an account, a reset link is on its way."}


@public_router.post("/reset-password")
async def reset_password(req: ResetPasswordRequest, db: AsyncSession = Depends(get_db)):
    payload = decode_reset_token(req.token)
    if not payload:
        raise HTTPException(status_code=400, detail="This reset link is invalid or has expired. Ask for a new one.")
    user = await db.get(User, int(payload.get("sub") or 0))
    if not user or not user.is_active:
        raise HTTPException(status_code=400, detail="This reset link is invalid or has expired. Ask for a new one.")
    if payload.get("pv") != password_fingerprint(user.hashed_password):
        raise HTTPException(status_code=400, detail="This reset link has already been used. Ask for a new one.")
    if len(req.new_password) < 8:
        raise HTTPException(status_code=400, detail="Password must be at least 8 characters")
    user.hashed_password = get_password_hash(req.new_password)
    await db.commit()
    return {"status": "success", "message": "Password changed. Sign in with the new password."}
