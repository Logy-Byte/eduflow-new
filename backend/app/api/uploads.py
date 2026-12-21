"""Uploads: student photos and assignment files, with limits and a clear off switch."""
import secrets
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import Response
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, own_student_ids, record_activity
from app.core import storage
from app.core.db import get_db
from app.models import StudentProfile, UploadedFile, User

router = APIRouter(prefix="/uploads", tags=["Uploads"])

# What a school can upload, and the limits per purpose.
PURPOSES = {
    "student_photo": {"max_bytes": 2 * 1024 * 1024,
                      "types": ("image/jpeg", "image/png", "image/webp")},
    "assignment": {"max_bytes": 10 * 1024 * 1024,
                   "types": ("application/pdf", "application/zip", "image/jpeg", "image/png",
                             "text/plain", "application/msword",
                             "application/vnd.openxmlformats-officedocument.wordprocessingml.document")},
    "document": {"max_bytes": 10 * 1024 * 1024,
                 "types": ("application/pdf", "image/jpeg", "image/png")},
}


def _out(row: UploadedFile) -> dict:
    return {
        "id": row.id,
        "purpose": row.purpose,
        "filename": row.filename,
        "content_type": row.content_type,
        "size": row.size,
        "backend": row.backend,
        "url": f"/api/uploads/{row.id}",
        "created_at": row.created_at,
    }


def _require_storage():
    info = storage.describe()
    if not info["configured"]:
        raise HTTPException(
            status_code=503,
            detail=(
                "Uploads are switched off on this server. Set STORAGE_BACKEND=local with "
                "STORAGE_LOCAL_PATH, or STORAGE_BACKEND=s3 with S3_BUCKET and credentials."
            ),
        )


@router.get("/status")
async def upload_status(user: User = Depends(get_current_user)):
    """Whether uploads work here, and where files would go."""
    info = storage.describe()
    return {
        "configured": info["configured"],
        "backend": info["backend"],
        "purposes": {k: {"max_bytes": v["max_bytes"], "types": list(v["types"])}
                     for k, v in PURPOSES.items()},
        "message": None if info["configured"] else (
            "Uploads are switched off. Set STORAGE_BACKEND and its settings to turn them on."
        ),
    }


@router.post("")
async def upload(
    file: UploadFile = File(...),
    purpose: str = Form("document"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Takes one file. The type and size limits are per purpose, and a file over the limit
    is refused before anything is written."""
    _require_storage()
    if purpose not in PURPOSES:
        raise HTTPException(status_code=422, detail=f"purpose must be one of {', '.join(PURPOSES)}")
    rules = PURPOSES[purpose]
    content_type = (file.content_type or "").split(";")[0].strip().lower()
    if content_type not in rules["types"]:
        raise HTTPException(
            status_code=422,
            detail=f"{purpose} accepts {', '.join(rules['types'])}, not {content_type or 'that'}",
        )
    data = await file.read()
    if len(data) > rules["max_bytes"]:
        raise HTTPException(
            status_code=413,
            detail=f"That file is {len(data) // 1024} KB; {purpose} allows {rules['max_bytes'] // 1024} KB",
        )
    if not data:
        raise HTTPException(status_code=422, detail="The file is empty")

    safe_name = "".join(c for c in (file.filename or "file") if c.isalnum() or c in "._- ")[:120] or "file"
    key = f"{user.organization_id}/{purpose}/{datetime.now():%Y/%m}/{secrets.token_hex(8)}-{safe_name}"
    try:
        locator = storage.save(key, data, content_type)
    except storage.StorageNotConfigured as exc:
        raise HTTPException(status_code=503, detail=str(exc))

    row = UploadedFile(
        organization_id=user.organization_id,
        uploaded_by=user.id,
        purpose=purpose,
        filename=safe_name,
        content_type=content_type,
        size=len(data),
        storage_key=locator,
        backend=storage.backend(),
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.get("/{file_id}")
async def download(
    file_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Serves the file back to someone in the same school who may see it."""
    row = (
        await db.execute(
            select(UploadedFile).where(
                UploadedFile.id == file_id,
                UploadedFile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="File not found")
    staff = has_any_permission(user, "students.manage", "reports.view", "assignments.manage")
    if not staff and row.uploaded_by != user.id and row.purpose != "student_photo":
        own = await own_student_ids(db, user)
        if not own:
            raise HTTPException(status_code=403, detail="You cannot open this file")
    try:
        data = storage.read(row.storage_key)
    except storage.StorageNotConfigured as exc:
        raise HTTPException(status_code=503, detail=str(exc))
    if data is None:
        raise HTTPException(status_code=404, detail="The stored file is missing")
    return Response(content=data, media_type=row.content_type,
                    headers={"Content-Disposition": f'inline; filename="{row.filename}"'})


@router.delete("/{file_id}")
async def delete_file(
    file_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(UploadedFile).where(
                UploadedFile.id == file_id,
                UploadedFile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="File not found")
    if row.uploaded_by != user.id and not has_any_permission(user, "students.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="Only the uploader or a manager can remove this file")
    try:
        storage.delete(row.storage_key)
    except storage.StorageNotConfigured:
        pass
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id, "uploads.deleted",
        entity_type="uploaded_file", entity_id=file_id,
        details={"purpose": row.purpose, "filename": row.filename},
    )
    await db.commit()
    return {"id": file_id, "deleted": True}


@router.post("/students/{student_id}/photo")
async def set_student_photo(
    student_id: int,
    file: UploadFile = File(...),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The photo an ID card prints. Same storage and limits as any other upload."""
    if not has_any_permission(user, "students.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot change a student photo")
    profile = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student not found")

    saved = await upload(file=file, purpose="student_photo", user=user, db=db)
    student_user = (
        await db.execute(select(User).where(User.id == profile.user_id))
    ).scalar_one_or_none()
    if student_user is not None:
        student_user.avatar_url = saved["url"]
        await db.commit()
    return {"student_id": student_id, "photo": saved["url"], "upload": saved}
