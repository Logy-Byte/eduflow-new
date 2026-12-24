"""Admissions with documents pending.

Admission never waits for paperwork: a student is created, enrolled and given a
class and roll number exactly as today, and the documents follow. Each
institution keeps a checklist of required documents; each student has a copy of
every line, moving pending -> received -> verified, or rejected with a reason
(the file stays, and the line returns to pending). Nothing here blocks admission.
"""
import csv
import io
import secrets
import os
import uuid
from datetime import date, datetime, timedelta, timezone
from typing import List, Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import FileResponse, StreamingResponse
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import (
    AdmissionApplication,
    AdmissionEnquiry,
    DocumentRequirement,
    FeeInvoice,
    Role,
    SchoolClass,
    StudentDocument,
    StudentProfile,
    User,
)

router = APIRouter(prefix="/admissions", tags=["Admissions & Documents"])

_DOC_DIR = os.environ.get("EDUFLOW_DOC_DIR", "/app/uploads/documents")
_ALLOWED_EXT = {".pdf", ".jpg", ".jpeg", ".png", ".webp", ".heic"}
_STATUSES = {"pending", "received", "verified", "rejected"}


class RequirementCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=120)
    description: Optional[str] = None
    is_required: bool = True
    due_days: Optional[int] = Field(default=None, ge=0, le=365)
    is_active: bool = True


class RejectBody(BaseModel):
    reason: str = Field(..., min_length=2, max_length=500)


def _requirement_row(r: DocumentRequirement) -> dict:
    return {
        "id": r.id,
        "name": r.name,
        "description": r.description,
        "is_required": bool(r.is_required),
        "due_days": r.due_days,
        "is_active": bool(r.is_active),
    }


def _document_row(d: StudentDocument) -> dict:
    return {
        "id": d.id,
        "student_id": d.student_id,
        "requirement_id": d.requirement_id,
        "name": d.name,
        "status": d.status,
        "file_name": d.file_name,
        "file_url": d.file_url,
        "due_date": d.due_date,
        "rejection_reason": d.rejection_reason,
        "uploaded_by": d.uploaded_by,
        "uploaded_at": d.uploaded_at,
        "verified_by": d.verified_by,
        "verified_at": d.verified_at,
    }


async def _student(db: AsyncSession, student_id: int, org_id: int) -> StudentProfile:
    row = (
        await db.execute(
            select(StudentProfile)
            .options(selectinload(StudentProfile.user))
            .where(StudentProfile.id == student_id, StudentProfile.organization_id == org_id)
        )
    ).scalar_one_or_none()
    if row is None:
        raise HTTPException(status_code=404, detail="Student not found")
    return row


async def _ensure_checklist(db: AsyncSession, student: StudentProfile) -> List[StudentDocument]:
    """Every active requirement gets a line for this student, created as pending."""
    requirements = (
        await db.execute(
            select(DocumentRequirement).where(
                DocumentRequirement.organization_id == student.organization_id,
                DocumentRequirement.is_active.is_(True),
            )
        )
    ).scalars().all()
    existing = (
        await db.execute(
            select(StudentDocument).where(
                StudentDocument.student_id == student.id,
                StudentDocument.organization_id == student.organization_id,
            )
        )
    ).scalars().all()
    have = {d.requirement_id for d in existing if d.requirement_id}
    created = False
    for req in requirements:
        if req.id in have:
            continue
        db.add(
            StudentDocument(
                organization_id=student.organization_id,
                student_id=student.id,
                requirement_id=req.id,
                name=req.name,
                status="pending",
            )
        )
        created = True
    if created:
        await db.commit()
        existing = (
            await db.execute(
                select(StudentDocument).where(
                    StudentDocument.student_id == student.id,
                    StudentDocument.organization_id == student.organization_id,
                )
            )
        ).scalars().all()
    return list(existing)


@router.get("/requirements")
async def list_requirements(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.execute(
            select(DocumentRequirement)
            .where(DocumentRequirement.organization_id == user.organization_id)
            .order_by(DocumentRequirement.id)
        )
    ).scalars().all()
    return [_requirement_row(r) for r in rows]


@router.post("/requirements")
async def create_requirement(
    data: RequirementCreate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = DocumentRequirement(
        organization_id=user.organization_id,
        name=data.name.strip(),
        description=data.description,
        is_required=data.is_required,
        due_days=data.due_days,
        is_active=data.is_active,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _requirement_row(row)


@router.put("/requirements/{requirement_id}")
async def update_requirement(
    requirement_id: int,
    data: RequirementCreate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(DocumentRequirement).where(
                DocumentRequirement.id == requirement_id,
                DocumentRequirement.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if row is None:
        raise HTTPException(status_code=404, detail="Checklist item not found")
    row.name = data.name.strip()
    row.description = data.description
    row.is_required = data.is_required
    row.due_days = data.due_days
    row.is_active = data.is_active
    await db.commit()
    await db.refresh(row)
    return _requirement_row(row)


@router.get("/documents/{student_id}")
async def student_checklist(
    student_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    student = await _student(db, student_id, user.organization_id)
    docs = await _ensure_checklist(db, student)
    return {
        "student_id": student.id,
        "student_name": student.user.full_name if student.user else None,
        "documents": [_document_row(d) for d in docs],
        "pending": sum(1 for d in docs if d.status in ("pending", "rejected")),
    }


@router.post("/documents/{student_id}/upload")
async def upload_document(
    student_id: int,
    file: UploadFile = File(...),
    requirement_id: Optional[int] = Form(default=None),
    name: Optional[str] = Form(default=None),
    due_date: Optional[str] = Form(default=None),
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    student = await _student(db, student_id, user.organization_id)
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in _ALLOWED_EXT:
        raise HTTPException(
            status_code=422,
            detail=f"Supported document formats: {', '.join(sorted(_ALLOWED_EXT))}",
        )
    data = await file.read()
    if len(data) > 15 * 1024 * 1024:
        raise HTTPException(status_code=422, detail="Document too large (max 15MB)")
    os.makedirs(_DOC_DIR, exist_ok=True)
    fname = f"org{user.organization_id}_stu{student.id}_{uuid.uuid4().hex[:12]}{ext}"
    with open(os.path.join(_DOC_DIR, fname), "wb") as f:
        f.write(data)

    doc = None
    if requirement_id is not None:
        doc = (
            await db.execute(
                select(StudentDocument).where(
                    StudentDocument.student_id == student.id,
                    StudentDocument.requirement_id == requirement_id,
                    StudentDocument.organization_id == user.organization_id,
                )
            )
        ).scalar_one_or_none()
    if doc is None:
        doc = StudentDocument(
            organization_id=user.organization_id,
            student_id=student.id,
            requirement_id=requirement_id,
            name=(name or file.filename or "Document").strip()[:120],
            status="pending",
        )
        db.add(doc)
    parsed_due = None
    if due_date:
        try:
            parsed_due = date.fromisoformat(due_date)
        except ValueError:
            parsed_due = None
    doc.status = "received"
    doc.file_name = file.filename
    doc.file_url = f"/api/admissions/documents/file/{fname}"
    doc.uploaded_by = user.id
    doc.uploaded_at = datetime.now(timezone.utc)
    doc.rejection_reason = None
    if parsed_due is not None:
        doc.due_date = parsed_due
    await db.commit()
    await db.refresh(doc)
    return _document_row(doc)


@router.get("/documents/file/{filename}")
async def get_document_file(filename: str, user: User = Depends(get_current_user)):
    safe = os.path.basename(filename)
    if not safe.startswith(f"org{user.organization_id}_"):
        raise HTTPException(status_code=404, detail="Document not found")
    path = os.path.join(_DOC_DIR, safe)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="Document not found")
    return FileResponse(path)


async def _own_document(db: AsyncSession, doc_id: int, org_id: int) -> StudentDocument:
    doc = (
        await db.execute(
            select(StudentDocument).where(
                StudentDocument.id == doc_id, StudentDocument.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    if doc is None:
        raise HTTPException(status_code=404, detail="Document not found")
    return doc


@router.post("/documents/{doc_id}/verify")
async def verify_document(
    doc_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    doc = await _own_document(db, doc_id, user.organization_id)
    if not doc.file_url:
        raise HTTPException(status_code=422, detail="Nothing has been uploaded for this document yet")
    doc.status = "verified"
    doc.verified_by = user.id
    doc.verified_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(doc)
    return _document_row(doc)


@router.post("/documents/{doc_id}/reject")
async def reject_document(
    doc_id: int,
    data: RejectBody,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    doc = await _own_document(db, doc_id, user.organization_id)
    # The file stays for the record; the line goes back to pending.
    doc.status = "rejected"
    doc.rejection_reason = data.reason.strip()
    doc.verified_by = user.id
    doc.verified_at = datetime.now(timezone.utc)
    await db.commit()
    await db.refresh(doc)
    return _document_row(doc)


@router.get("/missing")
async def missing_documents(
    class_id: Optional[int] = None,
    format: str = "json",
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Who is still missing which required document, filterable and exportable."""
    q = (
        select(StudentProfile)
        .options(selectinload(StudentProfile.user))
        .where(StudentProfile.organization_id == user.organization_id)
    )
    if class_id is not None:
        q = q.where(StudentProfile.class_id == class_id)
    students = (await db.execute(q)).scalars().all()

    required_ids = {
        r.id
        for r in (
            await db.execute(
                select(DocumentRequirement).where(
                    DocumentRequirement.organization_id == user.organization_id,
                    DocumentRequirement.is_active.is_(True),
                    DocumentRequirement.is_required.is_(True),
                )
            )
        ).scalars().all()
    }

    rows = []
    for student in students:
        docs = await _ensure_checklist(db, student)
        missing = [
            d.name for d in docs
            if d.requirement_id in required_ids and d.status in ("pending", "rejected")
        ]
        if not missing:
            continue
        rows.append(
            {
                "student_id": student.id,
                "student_name": student.user.full_name if student.user else None,
                "roll_number": student.roll_number,
                "class_id": student.class_id,
                "missing": missing,
            }
        )

    if format == "csv":
        buf = io.StringIO()
        writer = csv.writer(buf)
        writer.writerow(["student_id", "student_name", "roll_number", "class_id", "missing_documents"])
        for r in rows:
            writer.writerow(
                [r["student_id"], r["student_name"], r["roll_number"], r["class_id"], "; ".join(r["missing"])]
            )
        buf.seek(0)
        return StreamingResponse(
            iter([buf.getvalue()]),
            media_type="text/csv",
            headers={"Content-Disposition": "attachment; filename=missing-documents.csv"},
        )
    return rows

# --- Enquiries and applications ------------------------------------------------
# Everything below records what happened before a child becomes a student, and
# nothing here creates or changes a student record.

_ENQUIRY_STATUSES = {"new", "contacted", "visit", "applied", "admitted", "lost"}
_APP_STATUSES = {"submitted", "test", "interview", "offered", "admitted", "rejected"}
_QUOTAS = {"general", "management", "sports", "staff", "rte"}


class EnquiryCreate(BaseModel):
    student_name: str = Field(min_length=1, max_length=120)
    guardian_name: Optional[str] = None
    phone: Optional[str] = None
    email: Optional[str] = None
    source: str = "walk_in"
    interested_class_id: Optional[int] = None
    owner_user_id: Optional[int] = None
    next_follow_up: Optional[date] = None
    notes: Optional[str] = None


class EnquiryUpdate(BaseModel):
    status: Optional[str] = None
    owner_user_id: Optional[int] = None
    next_follow_up: Optional[date] = None
    notes: Optional[str] = None


class ApplicationCreate(BaseModel):
    student_name: str = Field(min_length=1, max_length=120)
    date_of_birth: Optional[date] = None
    guardian_name: Optional[str] = None
    phone: Optional[str] = None
    email: Optional[str] = None
    class_applied_id: Optional[int] = None
    academic_year: Optional[str] = None
    quota: str = "general"
    enquiry_id: Optional[int] = None


class ApplicationDecision(BaseModel):
    status: Optional[str] = None
    score: Optional[float] = None
    decision_note: Optional[str] = None
    seat_status: Optional[str] = None


def _enquiry_row(e) -> dict:
    return {
        "id": e.id,
        "student_name": e.student_name,
        "guardian_name": e.guardian_name,
        "phone": e.phone,
        "email": e.email,
        "source": e.source,
        "interested_class_id": e.interested_class_id,
        "status": e.status,
        "owner_user_id": e.owner_user_id,
        "next_follow_up": e.next_follow_up,
        "notes": e.notes,
        "created_at": e.created_at,
    }


def _application_row(a) -> dict:
    return {
        "id": a.id,
        "application_number": a.application_number,
        "student_name": a.student_name,
        "date_of_birth": a.date_of_birth,
        "guardian_name": a.guardian_name,
        "phone": a.phone,
        "email": a.email,
        "class_applied_id": a.class_applied_id,
        "academic_year": a.academic_year,
        "quota": a.quota,
        "status": a.status,
        "score": a.score,
        "decision_note": a.decision_note,
        "seat_status": a.seat_status,
        "student_id": a.student_id,
        "created_at": a.created_at,
    }


@router.post("/enquiries")
async def create_enquiry(
    data: EnquiryCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.source not in {"walk_in", "phone", "web", "referral", "event"}:
        raise HTTPException(status_code=422, detail="source must be walk_in, phone, web, referral or event")
    row = AdmissionEnquiry(
        organization_id=user.organization_id,
        student_name=data.student_name.strip(),
        guardian_name=data.guardian_name,
        phone=data.phone,
        email=data.email,
        source=data.source,
        interested_class_id=data.interested_class_id,
        owner_user_id=data.owner_user_id or user.id,
        next_follow_up=data.next_follow_up,
        notes=data.notes,
        status="new",
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _enquiry_row(row)


@router.get("/enquiries")
async def list_enquiries(
    status: Optional[str] = None,
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    query = select(AdmissionEnquiry).where(AdmissionEnquiry.organization_id == user.organization_id)
    if status:
        query = query.where(AdmissionEnquiry.status == status)
    rows = (await db.execute(query.order_by(AdmissionEnquiry.created_at.desc()))).scalars().all()
    return [_enquiry_row(r) for r in rows]


@router.put("/enquiries/{enquiry_id}")
async def update_enquiry(
    enquiry_id: int,
    data: EnquiryUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(AdmissionEnquiry).where(
                AdmissionEnquiry.id == enquiry_id,
                AdmissionEnquiry.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Enquiry not found")
    if data.status is not None:
        if data.status not in _ENQUIRY_STATUSES:
            raise HTTPException(status_code=422, detail=f"status must be one of {sorted(_ENQUIRY_STATUSES)}")
        row.status = data.status
    if data.owner_user_id is not None:
        row.owner_user_id = data.owner_user_id
    if data.next_follow_up is not None:
        row.next_follow_up = data.next_follow_up
    if data.notes is not None:
        row.notes = data.notes
    await db.commit()
    await db.refresh(row)
    return _enquiry_row(row)


@router.post("/applications")
async def create_application(
    data: ApplicationCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.quota not in _QUOTAS:
        raise HTTPException(status_code=422, detail=f"quota must be one of {sorted(_QUOTAS)}")
    prefix = f"APP-{datetime.now().strftime('%Y%m')}-"
    existing = set(
        (
            await db.execute(
                select(AdmissionApplication.application_number).where(
                    AdmissionApplication.organization_id == user.organization_id,
                    AdmissionApplication.application_number.like(f"{prefix}%"),
                )
            )
        ).scalars().all()
    )
    seq = len(existing) + 1
    number = f"{prefix}{seq:04d}"
    while number in existing:
        seq += 1
        number = f"{prefix}{seq:04d}"

    row = AdmissionApplication(
        organization_id=user.organization_id,
        application_number=number,
        student_name=data.student_name.strip(),
        date_of_birth=data.date_of_birth,
        guardian_name=data.guardian_name,
        phone=data.phone,
        email=data.email,
        class_applied_id=data.class_applied_id,
        academic_year=data.academic_year,
        quota=data.quota,
        status="submitted",
        seat_status="none",
        enquiry_id=data.enquiry_id,
    )
    db.add(row)
    if data.enquiry_id:
        enquiry = (
            await db.execute(
                select(AdmissionEnquiry).where(
                    AdmissionEnquiry.id == data.enquiry_id,
                    AdmissionEnquiry.organization_id == user.organization_id,
                )
            )
        ).scalar_one_or_none()
        if enquiry:
            enquiry.status = "applied"
    await db.commit()
    await db.refresh(row)
    return _application_row(row)


@router.get("/applications")
async def list_applications(
    class_applied_id: Optional[int] = None,
    status: Optional[str] = None,
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    query = select(AdmissionApplication).where(
        AdmissionApplication.organization_id == user.organization_id
    )
    if class_applied_id:
        query = query.where(AdmissionApplication.class_applied_id == class_applied_id)
    if status:
        query = query.where(AdmissionApplication.status == status)
    rows = (await db.execute(query.order_by(AdmissionApplication.created_at.desc()))).scalars().all()
    return [_application_row(r) for r in rows]


@router.put("/applications/{application_id}")
async def decide_application(
    application_id: int,
    data: ApplicationDecision,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Record a test score, a decision, or a seat. The application is never deleted,
    so a rejected or waitlisted family stays on record."""
    row = (
        await db.execute(
            select(AdmissionApplication).where(
                AdmissionApplication.id == application_id,
                AdmissionApplication.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Application not found")
    if data.status is not None:
        if data.status not in _APP_STATUSES:
            raise HTTPException(status_code=422, detail=f"status must be one of {sorted(_APP_STATUSES)}")
        row.status = data.status
    if data.score is not None:
        row.score = data.score
    if data.decision_note is not None:
        row.decision_note = data.decision_note
    if data.seat_status is not None:
        if data.seat_status not in {"none", "allotted", "waitlisted", "declined"}:
            raise HTTPException(status_code=422, detail="seat_status must be none, allotted, waitlisted or declined")
        row.seat_status = data.seat_status
    await db.commit()
    await db.refresh(row)
    return _application_row(row)


class AdmitIn(BaseModel):
    """Confirm the seat and raise the first fee, in one action."""
    class_id: Optional[int] = None
    email: Optional[str] = None
    admission_number: Optional[str] = None
    roll_number: Optional[str] = None
    fee_amount: float = Field(gt=0)
    fee_title: str = "Admission fee"
    fee_due_date: Optional[date] = None


@router.post("/applications/{application_id}/admit")
async def admit_application(
    application_id: int,
    data: AdmitIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Confirm the seat, create the student and raise the admission fee together.

    Doing it in one action is the point: an admitted child with no invoice is a
    seat the school forgets to charge for, and an invoice with no student is a
    payment nobody can trace. The student account is created **inactive** with a
    random password, so admitting a child never hands out a login; the office sets
    the password when the family collects it.
    """
    application = (
        await db.execute(
            select(AdmissionApplication).where(
                AdmissionApplication.id == application_id,
                AdmissionApplication.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not application:
        raise HTTPException(status_code=404, detail="Application not found")
    if application.student_id:
        raise HTTPException(
            status_code=409,
            detail=(
                "That application already has a student. The seat was confirmed earlier "
                f"(student {application.student_id})."
            ),
        )

    class_id = data.class_id or application.class_applied_id
    if not class_id:
        raise HTTPException(
            status_code=422, detail="Say which class the child is joining before confirming the seat")
    school_class = (
        await db.execute(
            select(SchoolClass).where(
                SchoolClass.id == class_id, SchoolClass.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not school_class:
        raise HTTPException(status_code=404, detail="That class is not at this school")

    email = (data.email or application.email or "").strip().lower()
    if not email:
        raise HTTPException(
            status_code=422, detail="An email address is needed for the student account")
    taken = (
        await db.execute(
            select(User.id).where(
                User.organization_id == user.organization_id, func.lower(User.email) == email
            )
        )
    ).scalar_one_or_none()
    if taken:
        raise HTTPException(status_code=409, detail="Someone at this school already uses that email")

    role = (
        await db.execute(
            select(Role).where(Role.organization_id == user.organization_id, Role.key == "student")
        )
    ).scalars().first()

    from app.core.security import get_password_hash

    person = User(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        role_id=role.id if role else None,
        email=email,
        hashed_password=get_password_hash(secrets.token_urlsafe(32)),
        full_name=application.student_name,
        phone=application.phone,
        user_type="student",
        is_active=False,
    )
    db.add(person)
    await db.flush()

    profile = StudentProfile(
        user_id=person.id,
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        class_id=class_id,
        roll_number=data.roll_number,
        admission_number=data.admission_number,
        dob=application.date_of_birth,
        parent_name=application.guardian_name,
        parent_phone=application.phone,
        status="active",
    )
    db.add(profile)
    await db.flush()

    # The invoice number follows the same per-institution monthly sequence as fees.
    prefix = f"INV-{datetime.now().strftime('%Y%m')}-"
    existing = set(
        (
            await db.execute(
                select(FeeInvoice.invoice_number).where(
                    FeeInvoice.organization_id == user.organization_id,
                    FeeInvoice.invoice_number.like(f"{prefix}%"),
                )
            )
        ).scalars().all()
    )
    seq = len(existing) + 1
    number = f"{prefix}{seq:04d}"
    while number in existing:
        seq += 1
        number = f"{prefix}{seq:04d}"

    invoice = FeeInvoice(
        organization_id=user.organization_id,
        student_id=profile.id,
        invoice_number=number,
        title=data.fee_title.strip() or "Admission fee",
        total_amount=round(float(data.fee_amount), 2),
        paid_amount=0.0,
        due_date=data.fee_due_date or (date.today() + timedelta(days=14)),
        status="unpaid",
    )
    db.add(invoice)

    application.status = "admitted"
    application.seat_status = "allotted"
    application.student_id = profile.id
    await db.commit()
    await db.refresh(invoice)

    from app.api.deps import record_activity
    await record_activity(
        db, user.organization_id, user.id, "admissions.seat_confirmed",
        entity_type="admission_application", entity_id=application.id,
        details={"student_id": profile.id, "invoice_id": invoice.id,
                 "fee_amount": invoice.total_amount},
    )
    await db.commit()
    return {
        "application_id": application.id,
        "application_number": application.application_number,
        "student_id": profile.id,
        "student_name": application.student_name,
        "class_id": class_id,
        "seat_status": application.seat_status,
        "status": application.status,
        "invoice_id": invoice.id,
        "invoice_number": invoice.invoice_number,
        "fee_amount": invoice.total_amount,
        "fee_due_date": invoice.due_date,
        "account_active": False,
        "next_step": (
            "The student record and the admission fee are both created. The student's "
            "login is inactive until the office sets a password for the family."
        ),
    }


@router.get("/merit")
async def merit_list(
    class_applied_id: Optional[int] = None,
    quota: Optional[str] = None,
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    """Applicants ranked by score, highest first, with unscored ones last. A quota
    filter lets a school run the management or sports list on its own."""
    query = select(AdmissionApplication).where(
        AdmissionApplication.organization_id == user.organization_id
    )
    if class_applied_id:
        query = query.where(AdmissionApplication.class_applied_id == class_applied_id)
    if quota:
        query = query.where(AdmissionApplication.quota == quota)
    rows = (await db.execute(query)).scalars().all()
    ranked = sorted(rows, key=lambda r: (r.score is None, -(r.score or 0), r.created_at))
    return [{"rank": i, **_application_row(r)} for i, r in enumerate(ranked, start=1)]
