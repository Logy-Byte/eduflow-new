"""Certificates & Credentials Issuing API (Transfer, Bonafide, Character, Study, ID Card, Experience)."""
from datetime import date
import secrets
from typing import Any, Dict, Literal, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, own_student_ids, require_permission
from app.core.db import get_db
from app.core.notifications.comms_service import comms_service
from app.models import IssuedCertificate, Organization, StudentProfile, User

router = APIRouter(prefix="/certificates", tags=["Certificates & Credentials"])
public_router = APIRouter(prefix="/certificates", tags=["Certificates Verification"])

CERT_TYPES = Literal[
    "bonafide",
    "transfer_certificate",
    "character",
    "study",
    "id_card",
    "achievement",
    "experience_letter",
    "salary_certificate",
]


class CertificateIssueRequest(BaseModel):
    recipient_user_id: Optional[int] = None
    student_id: Optional[int] = None
    certificate_type: CERT_TYPES
    title: Optional[str] = Field(default=None, max_length=200)
    purpose: Optional[str] = Field(default=None, max_length=300)
    valid_until: Optional[date] = None
    metadata_json: Dict[str, Any] = Field(default_factory=dict)
    notify_recipient: bool = True


class CertificateRevokeRequest(BaseModel):
    reason: str = Field(..., min_length=3, max_length=255)


def _cert_out(c: IssuedCertificate) -> dict:
    return {
        "id": c.id,
        "recipient_user_id": c.recipient_user_id,
        "recipient_name": c.recipient.full_name if c.recipient else None,
        "student_id": c.student_id,
        "certificate_type": c.certificate_type,
        "certificate_number": c.certificate_number,
        "verification_code": c.verification_code,
        "title": c.title,
        "purpose": c.purpose,
        "issued_date": str(c.issued_date),
        "valid_until": str(c.valid_until) if c.valid_until else None,
        "metadata_json": c.metadata_json or {},
        "status": c.status,
        "revoked_reason": c.revoked_reason,
    }


@router.get("")
async def list_certificates(
    certificate_type: Optional[str] = Query(default=None),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    q = (
        select(IssuedCertificate)
        .options(selectinload(IssuedCertificate.recipient))
        .where(IssuedCertificate.organization_id == user.organization_id)
    )
    if not has_any_permission(user, "certificates.issue", "certificates.manage"):
        own = await own_student_ids(db, user)
        if own:
            q = q.where(
                (IssuedCertificate.recipient_user_id == user.id) | (IssuedCertificate.student_id.in_(own))
            )
        else:
            q = q.where(IssuedCertificate.recipient_user_id == user.id)

    if certificate_type:
        q = q.where(IssuedCertificate.certificate_type == certificate_type.strip().lower())

    rows = (await db.execute(q.order_by(IssuedCertificate.id.desc()))).scalars().all()
    return [_cert_out(r) for r in rows]


@router.post("/issue", status_code=201)
async def issue_certificate(
    body: CertificateIssueRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("certificates.issue")),
    db: AsyncSession = Depends(get_db),
):
    student = None
    target_user = None

    if body.student_id is not None:
        student = (
            await db.execute(
                select(StudentProfile)
                .options(selectinload(StudentProfile.user))
                .where(
                    StudentProfile.id == body.student_id,
                    StudentProfile.organization_id == user.organization_id,
                )
            )
        ).scalar_one_or_none()
        if not student:
            raise HTTPException(status_code=404, detail="Student not found")
        target_user = student.user
    elif body.recipient_user_id is not None:
        target_user = (
            await db.execute(
                select(User).where(
                    User.id == body.recipient_user_id,
                    User.organization_id == user.organization_id,
                )
            )
        ).scalar_one_or_none()
        if not target_user:
            raise HTTPException(status_code=404, detail="Recipient user not found")
    else:
        raise HTTPException(status_code=422, detail="Provide either student_id or recipient_user_id")

    serial = f"CERT-{date.today().strftime('%Y%m%d')}-{secrets.token_hex(3).upper()}"
    verify_code = secrets.token_urlsafe(12)
    default_title = f"{body.certificate_type.replace('_', ' ').title()} Certificate"

    cert = IssuedCertificate(
        organization_id=user.organization_id,
        recipient_user_id=target_user.id,
        student_id=student.id if student else None,
        certificate_type=body.certificate_type,
        certificate_number=serial,
        verification_code=verify_code,
        title=(body.title or default_title).strip(),
        purpose=body.purpose,
        issued_date=date.today(),
        valid_until=body.valid_until,
        metadata_json=body.metadata_json,
        status="issued",
        issued_by=user.id,
    )
    db.add(cert)
    await db.commit()

    cert = (
        await db.execute(
            select(IssuedCertificate)
            .options(selectinload(IssuedCertificate.recipient))
            .where(IssuedCertificate.id == cert.id)
        )
    ).scalar_one()

    if body.notify_recipient and target_user and target_user.email:
        background_tasks.add_task(
            comms_service.send_categorized_email,
            category="certificates",
            to_email=target_user.email,
            recipient_name=target_user.full_name,
            context={
                "first_name": target_user.full_name,
                "username": cert.certificate_number,
                "email": target_user.email,
                "login_url": f"/api/certificates/verify/{cert.verification_code}",
                "platform_name": user.organization.name if user.organization else "EduFlow",
            },
            action_key="document_issued",
        )
        if target_user.phone:
            background_tasks.add_task(
                comms_service.send_hub_message,
                channel="sms",
                to_phone=target_user.phone,
                category="certificates",
                recipient_name=target_user.full_name,
                text=f"{cert.title} ({cert.certificate_number}) has been issued. Verify code: {cert.verification_code}",
            )

    return _cert_out(cert)


@router.post("/{cert_id}/revoke")
async def revoke_certificate(
    cert_id: int,
    body: CertificateRevokeRequest,
    user: User = Depends(require_permission("certificates.manage")),
    db: AsyncSession = Depends(get_db),
):
    cert = (
        await db.execute(
            select(IssuedCertificate)
            .options(selectinload(IssuedCertificate.recipient))
            .where(IssuedCertificate.id == cert_id, IssuedCertificate.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not cert:
        raise HTTPException(status_code=404, detail="Certificate not found")
    cert.status = "revoked"
    cert.revoked_reason = body.reason.strip()
    await db.commit()
    return _cert_out(cert)


@public_router.get("/verify/{verification_code}")
async def verify_certificate_authenticity(
    verification_code: str,
    db: AsyncSession = Depends(get_db),
):
    """Public QR / serial verification endpoint to verify issued institutional certificates."""
    cert = (
        await db.execute(
            select(IssuedCertificate)
            .options(selectinload(IssuedCertificate.recipient))
            .where(IssuedCertificate.verification_code == verification_code.strip())
        )
    ).scalar_one_or_none()
    if not cert:
        raise HTTPException(status_code=404, detail="Certificate not found")

    org = (await db.execute(select(Organization).where(Organization.id == cert.organization_id))).scalar_one_or_none()
    return {
        "valid": cert.status == "issued",
        "status": cert.status,
        "certificate_number": cert.certificate_number,
        "certificate_type": cert.certificate_type,
        "title": cert.title,
        "recipient_name": cert.recipient.full_name if cert.recipient else None,
        "institution_name": org.name if org else None,
        "issued_date": str(cert.issued_date),
        "valid_until": str(cert.valid_until) if cert.valid_until else None,
        "revoked_reason": cert.revoked_reason,
    }
