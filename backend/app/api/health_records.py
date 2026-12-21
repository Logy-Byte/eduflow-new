"""Health and counselling records: what the school needs to know, and who may see it."""
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, own_student_ids, record_activity
from app.core.db import get_db
from app.models import StudentHealthRecord, StudentProfile, User

router = APIRouter(prefix="/health", tags=["Health and counselling"])

KINDS = ("immunisation", "allergy", "condition", "clinic_visit", "counselling", "note")
CONFIDENTIAL_KINDS = ("counselling",)


class RecordIn(BaseModel):
    kind: str
    recorded_on: Optional[date] = None
    title: str = Field(min_length=1, max_length=150)
    details: Optional[str] = Field(default=None, max_length=2000)
    follow_up_on: Optional[date] = None
    is_confidential: Optional[bool] = None


def _out(row: StudentHealthRecord) -> dict:
    return {
        "id": row.id,
        "student_id": row.student_id,
        "kind": row.kind,
        "recorded_on": row.recorded_on,
        "title": row.title,
        "details": row.details,
        "follow_up_on": row.follow_up_on,
        "confidential": bool(row.is_confidential),
        "recorded_by": row.recorded_by,
    }


def _may_see_confidential(user: User) -> bool:
    """Counselling notes are for the people who deal with them, not every staff login."""
    return has_any_permission(user, "students.manage", "settings.manage")


async def _student(db: AsyncSession, student_id: int, user: User) -> StudentProfile:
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
    staff = has_any_permission(user, "students.manage", "reports.view", "attendance.mark")
    if not staff and student_id not in await own_student_ids(db, user):
        raise HTTPException(status_code=404, detail="Student not found")
    return profile


@router.get("/students/{student_id}")
async def list_records(
    student_id: int,
    kind: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await _student(db, student_id, user)
    query = select(StudentHealthRecord).where(
        StudentHealthRecord.organization_id == user.organization_id,
        StudentHealthRecord.student_id == student_id,
    )
    if kind:
        query = query.where(StudentHealthRecord.kind == kind)
    rows = (
        await db.execute(query.order_by(StudentHealthRecord.recorded_on.desc()))
    ).scalars().all()
    if not _may_see_confidential(user):
        rows = [r for r in rows if not r.is_confidential]
    return [_out(r) for r in rows]


@router.post("/students/{student_id}")
async def add_record(
    student_id: int,
    data: RecordIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await _student(db, student_id, user)
    if data.kind not in KINDS:
        raise HTTPException(status_code=422, detail=f"kind must be one of {', '.join(KINDS)}")
    confidential = data.is_confidential
    if confidential is None:
        confidential = data.kind in CONFIDENTIAL_KINDS
    if confidential and not _may_see_confidential(user):
        raise HTTPException(
            status_code=403, detail="Only staff who manage student records can keep a confidential note"
        )
    row = StudentHealthRecord(
        organization_id=user.organization_id,
        student_id=student_id,
        kind=data.kind,
        recorded_on=data.recorded_on or date.today(),
        title=data.title.strip(),
        details=data.details,
        follow_up_on=data.follow_up_on,
        is_confidential=bool(confidential),
        recorded_by=user.id,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "students.health_recorded",
        entity_type="student_health", entity_id=row.id,
        details={"student_id": student_id, "kind": row.kind, "confidential": bool(row.is_confidential)},
    )
    await db.commit()
    return _out(row)


@router.delete("/records/{record_id}")
async def delete_record(
    record_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(StudentHealthRecord).where(
                StudentHealthRecord.id == record_id,
                StudentHealthRecord.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Record not found")
    if row.is_confidential and not _may_see_confidential(user):
        raise HTTPException(status_code=404, detail="Record not found")
    if not has_any_permission(user, "students.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot delete a health record")
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id, "students.health_record_deleted",
        entity_type="student_health", entity_id=record_id,
        details={"student_id": row.student_id, "kind": row.kind},
    )
    await db.commit()
    return {"id": record_id, "deleted": True}


@router.get("/summary")
async def summary(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """What the school is tracking: counts by kind, and follow-ups that are due."""
    if not has_any_permission(user, "students.manage", "reports.view", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot see the health summary")
    rows = (
        await db.execute(
            select(StudentHealthRecord).where(
                StudentHealthRecord.organization_id == user.organization_id
            )
        )
    ).scalars().all()
    if not _may_see_confidential(user):
        rows = [r for r in rows if not r.is_confidential]
    today = date.today()
    by_kind: dict = {}
    for row in rows:
        by_kind[row.kind] = by_kind.get(row.kind, 0) + 1
    due = [
        {"id": r.id, "student_id": r.student_id, "title": r.title, "follow_up_on": r.follow_up_on}
        for r in rows
        if r.follow_up_on and r.follow_up_on <= today
    ]
    return {
        "records": len(rows),
        "by_kind": by_kind,
        "students_with_allergies": len({r.student_id for r in rows if r.kind == "allergy"}),
        "follow_ups_due": due,
    }
