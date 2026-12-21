"""Revaluation and post-publish correction: a mark is changed through a request, with the
old value kept and the decision on record."""
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import Exam, ExamSchedule, RevaluationRequest, StudentGrade, User

router = APIRouter(prefix="/exams/revaluations", tags=["Revaluation"])


class RequestIn(BaseModel):
    exam_schedule_id: int
    student_id: int
    reason: str = Field(min_length=3, max_length=300)


class DecisionIn(BaseModel):
    new_marks: Optional[float] = Field(default=None, ge=0)
    note: Optional[str] = Field(default=None, max_length=300)


def _out(row: RevaluationRequest) -> dict:
    return {
        "id": row.id,
        "exam_id": row.exam_id,
        "exam_schedule_id": row.exam_schedule_id,
        "student_id": row.student_id,
        "old_marks": row.old_marks,
        "new_marks": row.new_marks,
        "reason": row.reason,
        "status": row.status,
        "requested_by": row.requested_by,
        "requested_at": row.requested_at,
        "reviewed_by": row.reviewed_by,
        "reviewed_at": row.reviewed_at,
        "review_note": row.review_note,
    }


@router.post("")
async def request_revaluation(
    data: RequestIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """A parent or teacher asks for a paper to be looked at again. The mark does not move
    until someone with exams.manage decides."""
    if not has_any_permission(user, "exams.manage", "exams.grade", "reports.view", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot request a revaluation")

    schedule = (
        await db.execute(
            select(ExamSchedule)
            .join(Exam, ExamSchedule.exam_id == Exam.id)
            .where(
                ExamSchedule.id == data.exam_schedule_id,
                Exam.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not schedule:
        raise HTTPException(status_code=404, detail="Exam paper not found")

    mark = (
        await db.execute(
            select(StudentGrade).where(
                StudentGrade.exam_schedule_id == schedule.id,
                StudentGrade.student_id == data.student_id,
            )
        )
    ).scalar_one_or_none()
    if not mark:
        raise HTTPException(status_code=404, detail="No marks recorded for that student on that paper")

    pending = (
        await db.execute(
            select(RevaluationRequest).where(
                RevaluationRequest.exam_schedule_id == schedule.id,
                RevaluationRequest.student_id == data.student_id,
                RevaluationRequest.status == "pending",
            )
        )
    ).scalar_one_or_none()
    if pending:
        raise HTTPException(status_code=409, detail="A revaluation for this paper is already pending")

    row = RevaluationRequest(
        organization_id=user.organization_id,
        exam_id=schedule.exam_id,
        exam_schedule_id=schedule.id,
        student_id=data.student_id,
        old_marks=mark.marks_obtained,
        reason=data.reason.strip(),
        status="pending",
        requested_by=user.id,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.get("")
async def list_requests(
    status: Optional[str] = None,
    exam_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "exams.manage", "exams.grade", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot see revaluation requests")
    query = select(RevaluationRequest).where(
        RevaluationRequest.organization_id == user.organization_id
    )
    if status:
        query = query.where(RevaluationRequest.status == status)
    if exam_id:
        query = query.where(RevaluationRequest.exam_id == exam_id)
    rows = (
        await db.execute(query.order_by(RevaluationRequest.requested_at.desc()).limit(300))
    ).scalars().all()
    return [_out(r) for r in rows]


@router.post("/{request_id}/decide")
async def decide(
    request_id: int,
    data: DecisionIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Applies the corrected mark, even after the results were published, and records the
    change so a report card printed earlier can be explained."""
    if not has_any_permission(user, "exams.manage"):
        raise HTTPException(status_code=403, detail="You cannot decide a revaluation")
    row = await _load(db, request_id, user)
    if row.status != "pending":
        raise HTTPException(status_code=409, detail=f"This request is already {row.status}")
    if data.new_marks is None:
        raise HTTPException(status_code=422, detail="Give the corrected marks, or reject the request instead")

    schedule = (
        await db.execute(select(ExamSchedule).where(ExamSchedule.id == row.exam_schedule_id))
    ).scalar_one_or_none()
    if schedule and data.new_marks > float(schedule.max_marks or 0):
        raise HTTPException(
            status_code=422,
            detail=f"More than the paper's maximum of {schedule.max_marks:g}",
        )

    mark = (
        await db.execute(
            select(StudentGrade).where(
                StudentGrade.exam_schedule_id == row.exam_schedule_id,
                StudentGrade.student_id == row.student_id,
            )
        )
    ).scalar_one_or_none()
    if not mark:
        raise HTTPException(status_code=409, detail="The marks record no longer exists")

    old = mark.marks_obtained
    mark.marks_obtained = round(float(data.new_marks), 2)
    row.new_marks = mark.marks_obtained
    row.status = "approved"
    row.reviewed_by = user.id
    row.reviewed_at = datetime.now()
    row.review_note = data.note

    exam = (await db.execute(select(Exam).where(Exam.id == row.exam_id))).scalar_one_or_none()
    await record_activity(
        db, user.organization_id, user.id, "exams.revaluated",
        entity_type="student_grade", entity_id=mark.id,
        details={
            "student_id": row.student_id,
            "exam": exam.name if exam else None,
            "exam_id": row.exam_id,
            "exam_schedule_id": row.exam_schedule_id,
            "from": old,
            "to": mark.marks_obtained,
            "reason": row.reason,
            "after_publication": bool(exam.is_published) if exam else None,
        },
    )
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.post("/{request_id}/reject")
async def reject(
    request_id: int,
    data: DecisionIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "exams.manage"):
        raise HTTPException(status_code=403, detail="You cannot decide a revaluation")
    row = await _load(db, request_id, user)
    if row.status != "pending":
        raise HTTPException(status_code=409, detail=f"This request is already {row.status}")
    row.status = "rejected"
    row.reviewed_by = user.id
    row.reviewed_at = datetime.now()
    row.review_note = data.note
    await record_activity(
        db, user.organization_id, user.id, "exams.revaluation_rejected",
        entity_type="student_grade", entity_id=None,
        details={"student_id": row.student_id, "exam_id": row.exam_id, "reason": row.reason},
    )
    await db.commit()
    await db.refresh(row)
    return _out(row)


async def _load(db: AsyncSession, request_id: int, user: User) -> RevaluationRequest:
    row = (
        await db.execute(
            select(RevaluationRequest).where(
                RevaluationRequest.id == request_id,
                RevaluationRequest.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Revaluation request not found")
    return row
