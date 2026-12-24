"""Staff documents and contracts: what a school must keep on file for each person.

A school has to hold a contract, the qualification certificates, an identity proof
and - in most states - a police verification for every member of staff, and has to
know when any of them lapses. This keeps the record, the file itself, and the
expiry, so the reminder comes before the lapse rather than after an inspection.
"""
import os
import uuid
from datetime import date, datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity, require_permission
from app.core.db import get_db
from app.models import StaffDocument, User

router = APIRouter(prefix="/staff-documents", tags=["Staff documents and contracts"])

KINDS = (
    "contract",
    "degree",
    "bed",
    "identity",
    "police_verification",
    "medical",
    "experience",
    "other",
)
_ALLOWED_EXT = {".pdf", ".jpg", ".jpeg", ".png", ".doc", ".docx"}
_DOC_DIR = os.environ.get("EDUFLOW_STAFF_DOC_DIR", "/app/uploads/staff_documents")


class StaffDocumentIn(BaseModel):
    user_id: int
    kind: str = "contract"
    title: str = Field(min_length=1, max_length=150)
    issued_on: Optional[date] = None
    expires_on: Optional[date] = None
    notes: Optional[str] = Field(default=None, max_length=600)


class StaffDocumentPatch(BaseModel):
    title: Optional[str] = Field(default=None, max_length=150)
    issued_on: Optional[date] = None
    expires_on: Optional[date] = None
    notes: Optional[str] = Field(default=None, max_length=600)


def _status(expires_on: Optional[date]) -> tuple:
    """valid, expiring (inside 60 days) or expired, plus the days left."""
    if expires_on is None:
        return "no_expiry", None
    days = (expires_on - date.today()).days
    if days < 0:
        return "expired", days
    if days <= 60:
        return "expiring", days
    return "valid", days


def _row(document: StaffDocument, staff_name: Optional[str]) -> dict:
    status, days = _status(document.expires_on)
    return {
        "id": document.id,
        "user_id": document.user_id,
        "staff_name": staff_name,
        "kind": document.kind,
        "title": document.title,
        "issued_on": document.issued_on,
        "expires_on": document.expires_on,
        "notes": document.notes,
        "file_name": document.file_name,
        "file_url": document.file_url,
        "status": status,
        "days_to_expiry": days,
        "created_at": document.created_at,
    }


async def _staff(db: AsyncSession, org_id: int, user_id: int) -> User:
    person = (
        await db.execute(
            select(User).where(User.id == user_id, User.organization_id == org_id)
        )
    ).scalar_one_or_none()
    if not person:
        raise HTTPException(status_code=404, detail="That person is not on this school's staff")
    return person


@router.get("")
async def list_documents(
    user_id: Optional[int] = None,
    kind: Optional[str] = None,
    expiring_days: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Every staff document, or the ones expiring within a number of days."""
    if not has_any_permission(user, "settings.manage", "students.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot read staff documents")
    query = select(StaffDocument).where(StaffDocument.organization_id == user.organization_id)
    if user_id:
        query = query.where(StaffDocument.user_id == user_id)
    if kind:
        if kind not in KINDS:
            raise HTTPException(status_code=422, detail="kind must be one of " + ", ".join(KINDS))
        query = query.where(StaffDocument.kind == kind)
    rows = (
        await db.execute(query.order_by(StaffDocument.expires_on.is_(None), StaffDocument.expires_on))
    ).scalars().all()
    names = {}
    if rows:
        people = (
            await db.execute(
                select(User.id, User.full_name).where(
                    User.organization_id == user.organization_id,
                    User.id.in_({row.user_id for row in rows}),
                )
            )
        ).all()
        names = {uid: full_name for uid, full_name in people}
    out = [_row(row, names.get(row.user_id)) for row in rows]
    if expiring_days is not None:
        out = [
            entry for entry in out
            if entry["days_to_expiry"] is not None and entry["days_to_expiry"] <= expiring_days
        ]
    return out


@router.post("")
async def add_document(
    data: StaffDocumentIn,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.kind not in KINDS:
        raise HTTPException(status_code=422, detail="kind must be one of " + ", ".join(KINDS))
    person = await _staff(db, user.organization_id, data.user_id)
    if data.issued_on and data.expires_on and data.expires_on < data.issued_on:
        raise HTTPException(status_code=422, detail="A document cannot expire before it was issued")
    row = StaffDocument(
        organization_id=user.organization_id,
        user_id=data.user_id,
        kind=data.kind,
        title=data.title.strip(),
        issued_on=data.issued_on,
        expires_on=data.expires_on,
        notes=data.notes,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "staff.document_added",
        entity_type="staff_document", entity_id=row.id,
        details={"kind": row.kind, "user_id": row.user_id},
    )
    await db.commit()
    return _row(row, person.full_name)


@router.patch("/{document_id}")
async def update_document(
    document_id: int,
    data: StaffDocumentPatch,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(StaffDocument).where(
                StaffDocument.id == document_id,
                StaffDocument.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Document not found")
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(row, field, value)
    if row.issued_on and row.expires_on and row.expires_on < row.issued_on:
        raise HTTPException(status_code=422, detail="A document cannot expire before it was issued")
    await db.commit()
    await db.refresh(row)
    person = (
        await db.execute(select(User.full_name).where(User.id == row.user_id))
    ).scalar_one_or_none()
    return _row(row, person)


@router.post("/{document_id}/file")
async def upload_file(
    document_id: int,
    file: UploadFile = File(...),
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(StaffDocument).where(
                StaffDocument.id == document_id,
                StaffDocument.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Document not found")
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in _ALLOWED_EXT:
        raise HTTPException(
            status_code=422,
            detail=f"Supported formats: {', '.join(sorted(_ALLOWED_EXT))}",
        )
    data = await file.read()
    if len(data) > 15 * 1024 * 1024:
        raise HTTPException(status_code=422, detail="Document too large (max 15MB)")
    os.makedirs(_DOC_DIR, exist_ok=True)
    stored = f"org{user.organization_id}_staff{row.user_id}_{uuid.uuid4().hex[:12]}{ext}"
    with open(os.path.join(_DOC_DIR, stored), "wb") as handle:
        handle.write(data)
    row.file_name = file.filename
    row.file_url = f"/api/staff-documents/file/{stored}"
    await db.commit()
    await db.refresh(row)
    person = (
        await db.execute(select(User.full_name).where(User.id == row.user_id))
    ).scalar_one_or_none()
    return _row(row, person)


@router.get("/file/{filename}")
async def get_file(filename: str, user: User = Depends(get_current_user)):
    safe = os.path.basename(filename)
    if not safe.startswith(f"org{user.organization_id}_"):
        raise HTTPException(status_code=404, detail="Document not found")
    path = os.path.join(_DOC_DIR, safe)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="Document not found")
    return FileResponse(path)


@router.delete("/{document_id}")
async def delete_document(
    document_id: int,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(StaffDocument).where(
                StaffDocument.id == document_id,
                StaffDocument.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Document not found")
    await db.delete(row)
    await db.commit()
    return {"id": document_id, "deleted": True}
