"""Admissions with documents pending.

Admission never waits for paperwork: a student is created, enrolled and given a
class and roll number exactly as today, and the documents follow. Each
institution keeps a checklist of required documents; each student has a copy of
every line, moving pending -> received -> verified, or rejected with a reason
(the file stays, and the line returns to pending). Nothing here blocks admission.
"""
import csv
import io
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
    DocumentRequirement,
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
