"""The parent-facing admission form: what a family can see and send without a login."""
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.db import get_db
from app.models import AdmissionApplication, AdmissionEnquiry, Organization, SchoolClass

router = APIRouter(prefix="/public/admissions", tags=["Public admissions form"])


class ApplicationIn(BaseModel):
    student_name: str = Field(min_length=2, max_length=120)
    date_of_birth: Optional[date] = None
    gender: Optional[str] = Field(default=None, max_length=20)
    guardian_name: Optional[str] = Field(default=None, max_length=120)
    phone: str = Field(min_length=6, max_length=40)
    email: Optional[EmailStr] = None
    class_applied_id: Optional[int] = None
    previous_school: Optional[str] = Field(default=None, max_length=150)
    message: Optional[str] = Field(default=None, max_length=600)


async def _org_by_slug(db: AsyncSession, slug: str) -> Organization:
    org = (
        await db.execute(
            select(Organization).where(Organization.slug == slug.strip().lower())
        )
    ).scalar_one_or_none()
    if not org or not org.is_active:
        raise HTTPException(status_code=404, detail="School not found")
    return org


@router.get("/{slug}")
async def form_info(slug: str, db: AsyncSession = Depends(get_db)):
    """What the public form needs: the school's name and the classes it is admitting into."""
    org = await _org_by_slug(db, slug)
    classes = (
        await db.execute(
            select(SchoolClass)
            .where(SchoolClass.organization_id == org.id)
            .order_by(SchoolClass.name)
        )
    ).scalars().all()
    return {
        "school": org.name,
        "slug": org.slug,
        "classes": [
            {"id": c.id, "name": c.name, "section": getattr(c, "section", None)}
            for c in classes
        ],
        "fields": ["student_name", "date_of_birth", "gender", "guardian_name",
                   "phone", "email", "class_applied_id", "previous_school", "message"],
        "note": "Applications are reviewed by the school. You will be contacted on the phone number you give.",
    }


@router.post("/{slug}")
async def apply(
    slug: str,
    data: ApplicationIn,
    request: Request,
    db: AsyncSession = Depends(get_db),
):
    """Takes an application from a family with no account.

    It lands as an enquiry and an application, so the school's existing admissions
    pipeline picks it up with everything else, and the family gets a number to quote.
    """
    org = await _org_by_slug(db, slug)

    if data.class_applied_id is not None:
        exists = (
            await db.execute(
                select(SchoolClass.id).where(
                    SchoolClass.id == data.class_applied_id,
                    SchoolClass.organization_id == org.id,
                )
            )
        ).scalar_one_or_none()
        if exists is None:
            raise HTTPException(status_code=422, detail="That class is not open at this school")

    enquiry = AdmissionEnquiry(
        organization_id=org.id,
        student_name=data.student_name.strip(),
        guardian_name=data.guardian_name,
        phone=data.phone.strip(),
        email=str(data.email) if data.email else None,
        source="web",
        interested_class_id=data.class_applied_id,
        notes=(data.message or None),
        status="new",
    )
    db.add(enquiry)
    await db.flush()

    count = (
        await db.execute(
            select(func.count(AdmissionApplication.id)).where(
                AdmissionApplication.organization_id == org.id
            )
        )
    ).scalar() or 0
    number = f"APP-{org.id}-{count + 1:05d}"
    application = AdmissionApplication(
        organization_id=org.id,
        application_number=number,
        student_name=data.student_name.strip(),
        date_of_birth=data.date_of_birth,
        guardian_name=data.guardian_name,
        phone=data.phone.strip(),
        email=str(data.email) if data.email else None,
        class_applied_id=data.class_applied_id,
        status="submitted",
        seat_status="none",
        enquiry_id=enquiry.id,
    )
    db.add(application)
    await db.commit()

    return {
        "application_number": number,
        "school": org.name,
        "status": "submitted",
        "note": "Keep this number. The school will contact you on the phone number you gave.",
    }
