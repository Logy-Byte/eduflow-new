from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Assignment, ExamSchedule, SchoolClass, Subject, TimetableSlot, User
from app.schemas.schemas import SubjectCreate, SubjectOut, SubjectColorKey

router = APIRouter(prefix="/subjects", tags=["Subjects & Curriculum"])


class SubjectUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=100)
    code: Optional[str] = Field(None, max_length=30)
    class_id: Optional[int] = None
    credits: Optional[float] = Field(None, ge=0, le=100)
    teacher_id: Optional[int] = None
    syllabus_description: Optional[str] = None
    color_key: Optional[SubjectColorKey] = None


async def _check_same_org(db: AsyncSession, user: User, values: dict) -> None:
    """The class and teacher must belong to the caller's organization."""
    for field, model in (("class_id", SchoolClass), ("teacher_id", User)):
        value = values.get(field)
        if value is None:
            continue
        found = await db.execute(
            select(model.id).where(model.id == value, model.organization_id == user.organization_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=422, detail=f"{field} does not exist in this institution")


async def _get_own_subject(db: AsyncSession, user: User, subject_id: int) -> Subject:
    res = await db.execute(
        select(Subject)
        .options(selectinload(Subject.teacher), selectinload(Subject.school_class))
        .where(Subject.id == subject_id, Subject.organization_id == user.organization_id)
    )
    s = res.scalar_one_or_none()
    if s is None:
        raise HTTPException(status_code=404, detail="Subject not found")
    return s


def _subject_out(s: Subject) -> dict:
    return {
        "id": s.id,
        "name": s.name,
        "code": s.code,
        "class_id": s.class_id,
        "class_name": f"{s.school_class.name} - {s.school_class.section}" if s.school_class else None,
        "credits": s.credits,
        "teacher_id": s.teacher_id,
        "teacher_name": s.teacher.full_name if s.teacher else None,
        "syllabus_description": s.syllabus_description,
        "color_key": s.color_key,
    }


@router.get("", response_model=List[SubjectOut])
async def list_subjects(
    class_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(Subject)
        .options(
            selectinload(Subject.teacher),
            selectinload(Subject.school_class),
        )
        .where(Subject.organization_id == user.organization_id)
    )
    if class_id:
        query = query.where(Subject.class_id == class_id)

    res = await db.execute(query.order_by(Subject.name))
    subjects = res.scalars().all()

    return [
        {
            "id": s.id,
            "name": s.name,
            "code": s.code,
            "class_id": s.class_id,
            "class_name": f"{s.school_class.name} - {s.school_class.section}" if s.school_class else None,
            "credits": s.credits,
            "teacher_id": s.teacher_id,
            "teacher_name": s.teacher.full_name if s.teacher else None,
            "syllabus_description": s.syllabus_description,
            "color_key": s.color_key,
        }
        for s in subjects
    ]


@router.post("", response_model=SubjectOut)
async def create_subject(
    data: SubjectCreate,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    await _check_same_org(db, user, data.model_dump())
    subject = Subject(
        organization_id=user.organization_id,
        class_id=data.class_id,
        name=data.name,
        code=data.code,
        credits=data.credits,
        teacher_id=data.teacher_id,
        syllabus_description=data.syllabus_description,
        color_key=data.color_key,
    )
    db.add(subject)
    await db.commit()
    await db.refresh(subject)

    teacher_name = None
    if data.teacher_id:
        t_res = await db.execute(select(User).where(User.id == data.teacher_id))
        t_obj = t_res.scalar_one_or_none()
        teacher_name = t_obj.full_name if t_obj else None

    class_name = None
    if data.class_id:
        c_res = await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id))
        c_obj = c_res.scalar_one_or_none()
        class_name = f"{c_obj.name} - {c_obj.section}" if c_obj else None

    return {
        "id": subject.id,
        "name": subject.name,
        "code": subject.code,
        "class_id": subject.class_id,
        "class_name": class_name,
        "credits": subject.credits,
        "teacher_id": subject.teacher_id,
        "teacher_name": teacher_name,
        "syllabus_description": subject.syllabus_description,
        "color_key": subject.color_key,
    }


@router.put("/{subject_id}", response_model=SubjectOut)
async def update_subject(
    subject_id: int,
    data: SubjectUpdate,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    subject = await _get_own_subject(db, user, subject_id)
    changes = data.model_dump(exclude_unset=True)
    for required in ("name", "credits"):
        if required in changes and changes[required] is None:
            raise HTTPException(status_code=422, detail=f"{required} cannot be empty")
    await _check_same_org(db, user, changes)
    for key, value in changes.items():
        setattr(subject, key, value)
    await db.commit()
    return _subject_out(await _get_own_subject(db, user, subject_id))


@router.delete("/{subject_id}")
async def delete_subject(
    subject_id: int,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    subject = await _get_own_subject(db, user, subject_id)
    used = []
    for label, model in (
        ("timetable slots", TimetableSlot),
        ("assignments", Assignment),
        ("exam schedules", ExamSchedule),
    ):
        n = (await db.execute(select(func.count()).select_from(model).where(model.subject_id == subject.id))).scalar_one()
        if n:
            used.append(f"{n} {label}")
    if used:
        raise HTTPException(
            status_code=409,
            detail="This subject is still used by " + ", ".join(used) + ". Remove them first.",
        )
    await db.delete(subject)
    await db.commit()
    return {"deleted": True, "id": subject_id}
