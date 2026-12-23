"""Attendance corrections: a wrong mark is fixed through a request that leaves a trail."""
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import (
    AttendanceCorrection,
    SchoolClass,
    StudentAttendance,
    StudentProfile,
    User,
)

router = APIRouter(prefix="/attendance/corrections", tags=["Attendance corrections"])

STATUSES = ("present", "absent", "late", "excused")


class CorrectionIn(BaseModel):
    attendance_id: int
    new_status: str
    reason: str = Field(min_length=3, max_length=300)


class ReviewIn(BaseModel):
    note: Optional[str] = Field(default=None, max_length=300)


def _out(row: AttendanceCorrection) -> dict:
    return {
        "id": row.id,
        "attendance_id": row.attendance_id,
        "student_id": row.student_id,
        "class_id": row.class_id,
        "att_date": row.att_date,
        "old_status": row.old_status,
        "new_status": row.new_status,
        "reason": row.reason,
        "status": row.status,
        "requested_by": row.requested_by,
        "requested_at": row.requested_at,
        "reviewed_by": row.reviewed_by,
        "reviewed_at": row.reviewed_at,
        "review_note": row.review_note,
    }


@router.post("")
async def request_correction(
    data: CorrectionIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Anyone who marks attendance can ask for a correction; it changes nothing until
    someone with the permission approves it."""
    if not has_any_permission(user, "attendance.mark", "attendance.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot request attendance corrections")
    if data.new_status not in STATUSES:
        raise HTTPException(status_code=422, detail=f"new_status must be one of {', '.join(STATUSES)}")

    mark = (
        await db.execute(
            select(StudentAttendance).where(
                StudentAttendance.id == data.attendance_id,
                StudentAttendance.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not mark:
        raise HTTPException(status_code=404, detail="Attendance record not found")
    if mark.status == data.new_status:
        raise HTTPException(status_code=422, detail="That is already the recorded status")

    pending = (
        await db.execute(
            select(AttendanceCorrection).where(
                AttendanceCorrection.attendance_id == mark.id,
                AttendanceCorrection.status == "pending",
            )
        )
    ).scalar_one_or_none()
    if pending:
        raise HTTPException(
            status_code=409, detail="There is already a pending correction for this record"
        )

    row = AttendanceCorrection(
        organization_id=user.organization_id,
        attendance_id=mark.id,
        student_id=mark.student_id,
        class_id=mark.class_id,
        att_date=mark.date,
        old_status=mark.status,
        new_status=data.new_status,
        reason=data.reason.strip(),
        status="pending",
        requested_by=user.id,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.get("")
async def list_corrections(
    status: Optional[str] = None,
    class_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(AttendanceCorrection).where(
        AttendanceCorrection.organization_id == user.organization_id
    )
    if status:
        query = query.where(AttendanceCorrection.status == status)
    if class_id:
        query = query.where(AttendanceCorrection.class_id == class_id)
    rows = (
        await db.execute(query.order_by(AttendanceCorrection.requested_at.desc()).limit(300))
    ).scalars().all()
    if not rows:
        return []
    # A correction queue has to name the child and the class, not just ids.
    students = {
        sid: (full_name, roll)
        for sid, full_name, roll in (
            await db.execute(
                select(StudentProfile.id, User.full_name, StudentProfile.roll_number)
                .join(User, StudentProfile.user_id == User.id)
                .where(StudentProfile.organization_id == user.organization_id)
            )
        ).all()
    }
    classes = {
        cid: (name, section)
        for cid, name, section in (
            await db.execute(
                select(SchoolClass.id, SchoolClass.name, SchoolClass.section).where(
                    SchoolClass.organization_id == user.organization_id
                )
            )
        ).all()
    }
    out = []
    for row in rows:
        student = students.get(row.student_id)
        klass = classes.get(row.class_id)
        out.append(
            {
                **_out(row),
                "student_name": student[0] if student else None,
                "roll_number": student[1] if student else None,
                "class_name": (
                    f"{klass[0]} - {klass[1]}" if klass and klass[1] else (klass[0] if klass else None)
                ),
            }
        )
    return out


@router.post("/{correction_id}/approve")
async def approve(
    correction_id: int,
    data: ReviewIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Approving applies the new status to the record and keeps the old one on the request."""
    if not has_any_permission(user, "attendance.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot approve attendance corrections")
    row = await _load(db, correction_id, user)
    if row.status != "pending":
        raise HTTPException(status_code=409, detail=f"This request is already {row.status}")

    mark = (
        await db.execute(
            select(StudentAttendance).where(StudentAttendance.id == row.attendance_id)
        )
    ).scalar_one_or_none()
    if not mark:
        raise HTTPException(status_code=409, detail="The attendance record no longer exists")

    mark.status = row.new_status
    row.status = "approved"
    row.reviewed_by = user.id
    row.reviewed_at = datetime.now()
    row.review_note = data.note
    await record_activity(
        db, user.organization_id, user.id, "attendance.corrected",
        entity_type="student_attendance", entity_id=row.attendance_id,
        details={
            "student_id": row.student_id,
            "date": str(row.att_date),
            "from": row.old_status,
            "to": row.new_status,
            "reason": row.reason,
            "requested_by": row.requested_by,
            "self_approved": row.requested_by == user.id,
        },
    )
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.post("/{correction_id}/reject")
async def reject(
    correction_id: int,
    data: ReviewIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "attendance.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot reject attendance corrections")
    row = await _load(db, correction_id, user)
    if row.status != "pending":
        raise HTTPException(status_code=409, detail=f"This request is already {row.status}")
    row.status = "rejected"
    row.reviewed_by = user.id
    row.reviewed_at = datetime.now()
    row.review_note = data.note
    await record_activity(
        db, user.organization_id, user.id, "attendance.correction_rejected",
        entity_type="student_attendance", entity_id=row.attendance_id,
        details={"student_id": row.student_id, "reason": row.reason, "note": data.note},
    )
    await db.commit()
    await db.refresh(row)
    return _out(row)


async def _load(db: AsyncSession, correction_id: int, user: User) -> AttendanceCorrection:
    row = (
        await db.execute(
            select(AttendanceCorrection).where(
                AttendanceCorrection.id == correction_id,
                AttendanceCorrection.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Correction request not found")
    return row
