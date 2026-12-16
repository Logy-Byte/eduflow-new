from datetime import datetime, timezone
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.api.deps import get_current_user, require_permission
from app.core.config import settings
from app.core.cpanel.cpanel_service import cpanel_service
from app.core.db import get_db
from app.core.dns import (
    build_dns_instructions,
    generate_dns_token,
    normalize_custom_domain,
    verify_domain_dns,
)
from app.models import Organization, User
from app.schemas.schemas import DomainUpdateRequest, OrganizationOut, OrganizationUpdate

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


@router.get("/dns")
async def get_organization_dns(user: User = Depends(get_current_user)):
    """Return the institution's subdomain URL, custom domain, and DNS verification records."""
    return build_dns_instructions(user.organization)


@router.put("/dns")
async def update_organization_dns(
    data: DomainUpdateRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Set or clear the institution's custom DNS domain."""
    org = user.organization
    try:
        domain = normalize_custom_domain(data.custom_domain)
    except ValueError as exc:
        raise HTTPException(status_code=422, detail=str(exc))

    previous_domain = org.custom_domain
    was_verified = bool(org.dns_verified)

    if domain is None:
        org.custom_domain = None
        org.dns_verified = False
        org.dns_verification_token = None
        org.dns_verified_at = None
        await db.commit()
        await db.refresh(org)
        if previous_domain and was_verified and cpanel_service.is_configured():
            background_tasks.add_task(cpanel_service.deprovision_custom_domain, previous_domain)
        return build_dns_instructions(org)

    existing = (
        await db.execute(
            select(Organization.id).where(
                Organization.custom_domain == domain,
                Organization.id != org.id,
            )
        )
    ).first()
    if existing:
        raise HTTPException(status_code=409, detail="That custom domain is already used by another institution")

    if org.custom_domain != domain or not org.dns_verification_token:
        org.custom_domain = domain
        org.dns_verified = False
        org.dns_verified_at = None
        org.dns_verification_token = generate_dns_token()
        await db.commit()
        await db.refresh(org)
        if previous_domain and previous_domain != domain and was_verified and cpanel_service.is_configured():
            background_tasks.add_task(cpanel_service.deprovision_custom_domain, previous_domain)

    return build_dns_instructions(org)


@router.post("/dns/verify")
async def verify_organization_dns(
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Verify CNAME and TXT DNS records for the institution's configured custom domain."""
    org = user.organization
    if not org.custom_domain:
        raise HTTPException(status_code=400, detail="Configure a custom domain before verifying DNS")

    if not org.dns_verification_token:
        org.dns_verification_token = generate_dns_token()
        await db.commit()
        await db.refresh(org)

    expected_cname = f"{org.slug}.{settings.base_domain}"
    result = await verify_domain_dns(
        org.custom_domain,
        expected_cname,
        org.dns_verification_token,
    )
    cpanel_queued = False
    if result.get("verified"):
        org.dns_verified = True
        org.dns_verified_at = datetime.now(timezone.utc)
        await db.commit()
        await db.refresh(org)
        if cpanel_service.is_configured():
            background_tasks.add_task(
                cpanel_service.provision_custom_domain,
                org.custom_domain,
                topdomain=settings.base_domain,
                trigger_autossl=True,
            )
            cpanel_queued = True
    elif org.dns_verified:
        org.dns_verified = False
        org.dns_verified_at = None
        await db.commit()
        await db.refresh(org)

    return {
        **build_dns_instructions(org),
        "verification": result,
        "cpanel_provisioning_queued": cpanel_queued,
    }
