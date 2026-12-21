"""Lesson plans: the chapter list a teacher works through, and how far it has got.

A plan row is one chapter of one subject for one class, with a target week and a status.
A head of department can review it. Progress is what a principal asks for: how much of
the syllabus is actually covered, per subject.
"""
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import record_activity, require_permission
from app.core.db import get_db
from app.models import LessonChapter, Subject, User

router = APIRouter(prefix="/lesson-plans", tags=["Lesson Plans"])

STATUSES = ("planned", "in_progress", "completed")


class ChapterIn(BaseModel):
    subject_id: int
    class_id: Optional[int] = None
    teacher_user_id: Optional[int] = None
    chapter: str = Field(min_length=1, max_length=200)
    sequence: int = Field(default=1, ge=1, le=500)
    target_week: Optional[int] = Field(default=None, ge=1, le=60)
    notes: Optional[str] = None


class ChapterPatch(BaseModel):
    chapter: Optional[str] = Field(default=None, min_length=1, max_length=200)
    sequence: Optional[int] = Field(default=None, ge=1, le=500)
    target_week: Optional[int] = Field(default=None, ge=1, le=60)
    status: Optional[str] = None
    notes: Optional[str] = None
    teacher_user_id: Optional[int] = None


class ReviewIn(BaseModel):
    decision: str = Field(pattern="^(approved|changes_asked)$")
    note: Optional[str] = None


def _out(row: LessonChapter) -> dict:
    return {
        "id": row.id,
        "subject_id": row.subject_id,
        "class_id": row.class_id,
        "teacher_user_id": row.teacher_user_id,
        "chapter": row.chapter,
        "sequence": row.sequence,
        "target_week": row.target_week,
        "status": row.status,
        "completed_on": row.completed_on,
        "notes": row.notes,
        "review_status": row.review_status,
        "reviewed_at": row.reviewed_at,
    }


async def _subject(db: AsyncSession, org_id: int, subject_id: int) -> Subject:
    row = await db.get(Subject, subject_id)
    if not row or row.organization_id != org_id:
        raise HTTPException(status_code=404, detail="Subject not found")
    return row


async def _chapter(db: AsyncSession, org_id: int, chapter_id: int) -> LessonChapter:
    row = await db.get(LessonChapter, chapter_id)
    if not row or row.organization_id != org_id:
        raise HTTPException(status_code=404, detail="Chapter not found")
    return row


@router.get("")
async def list_chapters(
    subject_id: Optional[int] = None,
    class_id: Optional[int] = None,
    status: Optional[str] = None,
    user: User = Depends(require_permission("subjects.view")),
    db: AsyncSession = Depends(get_db),
):
    query = select(LessonChapter).where(LessonChapter.organization_id == user.organization_id)
    if subject_id is not None:
        query = query.where(LessonChapter.subject_id == subject_id)
    if class_id is not None:
        query = query.where(LessonChapter.class_id == class_id)
    if status is not None:
        if status not in STATUSES:
            raise HTTPException(status_code=422, detail="status must be planned, in_progress or completed")
        query = query.where(LessonChapter.status == status)
    rows = (await db.execute(query.order_by(LessonChapter.subject_id, LessonChapter.sequence))).scalars().all()
    return [_out(r) for r in rows]


@router.post("", status_code=201)
async def add_chapter(
    data: ChapterIn,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    await _subject(db, user.organization_id, data.subject_id)
    row = LessonChapter(
        organization_id=user.organization_id,
        subject_id=data.subject_id,
        class_id=data.class_id,
        teacher_user_id=data.teacher_user_id,
        chapter=data.chapter.strip(),
        sequence=data.sequence,
        target_week=data.target_week,
        notes=data.notes,
    )
    db.add(row)
    await db.flush()
    await record_activity(
        db, user.organization_id, user.id, "lesson_plans.chapter_added",
        entity_type="lesson_plan", entity_id=row.id,
        details={"subject_id": data.subject_id, "chapter": row.chapter},
    )
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.patch("/{chapter_id}")
async def update_chapter(
    chapter_id: int,
    data: ChapterPatch,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = await _chapter(db, user.organization_id, chapter_id)
    if data.status is not None:
        if data.status not in STATUSES:
            raise HTTPException(status_code=422, detail="status must be planned, in_progress or completed")
        row.status = data.status
        if data.status == "completed" and row.completed_on is None:
            row.completed_on = date.today()
        if data.status != "completed":
            row.completed_on = None
    if data.chapter is not None:
        row.chapter = data.chapter.strip()
    if data.sequence is not None:
        row.sequence = data.sequence
    if data.target_week is not None:
        row.target_week = data.target_week
    if data.notes is not None:
        row.notes = data.notes
    if data.teacher_user_id is not None:
        row.teacher_user_id = data.teacher_user_id
    await record_activity(
        db, user.organization_id, user.id, "lesson_plans.chapter_updated",
        entity_type="lesson_plan", entity_id=row.id,
        details={"status": row.status},
    )
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.delete("/{chapter_id}")
async def delete_chapter(
    chapter_id: int,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = await _chapter(db, user.organization_id, chapter_id)
    await record_activity(
        db, user.organization_id, user.id, "lesson_plans.chapter_deleted",
        entity_type="lesson_plan", entity_id=row.id,
        details={"chapter": row.chapter, "status": row.status},
    )
    await db.delete(row)
    await db.commit()
    return {"deleted": True, "id": chapter_id}


@router.post("/{chapter_id}/review")
async def review_chapter(
    chapter_id: int,
    data: ReviewIn,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    """A head of department signs the plan off, or asks for changes."""
    row = await _chapter(db, user.organization_id, chapter_id)
    row.review_status = data.decision
    row.reviewed_by = user.id
    row.reviewed_at = sqlfunc.now()
    if data.note:
        row.notes = (row.notes + "\n" + data.note) if row.notes else data.note
    await record_activity(
        db, user.organization_id, user.id, "lesson_plans.reviewed",
        entity_type="lesson_plan", entity_id=row.id,
        details={"decision": data.decision},
    )
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.get("/progress")
async def syllabus_progress(
    subject_id: Optional[int] = None,
    user: User = Depends(require_permission("subjects.view")),
    db: AsyncSession = Depends(get_db),
):
    """How much of each subject's plan is done, in chapters and in percent."""
    query = select(
        LessonChapter.subject_id,
        LessonChapter.status,
        func.count(LessonChapter.id),
    ).where(LessonChapter.organization_id == user.organization_id)
    if subject_id is not None:
        query = query.where(LessonChapter.subject_id == subject_id)
    rows = (await db.execute(query.group_by(LessonChapter.subject_id, LessonChapter.status))).all()
    totals: dict = {}
    for subj, status, count in rows:
        entry = totals.setdefault(subj, {"planned": 0, "in_progress": 0, "completed": 0})
        entry[status] = count
    out = []
    for subj, counts in totals.items():
        total = sum(counts.values())
        subject = await db.get(Subject, subj)
        out.append({
            "subject_id": subj,
            "subject_name": subject.name if subject else None,
            "chapters": total,
            "counts": counts,
            "percent_complete": round(100 * counts["completed"] / total, 1) if total else 0.0,
        })
    return sorted(out, key=lambda r: r["subject_name"] or "")
