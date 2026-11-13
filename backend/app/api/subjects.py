from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import SchoolClass, Subject, User
from app.schemas.schemas import SubjectCreate, SubjectOut

router = APIRouter(prefix="/subjects", tags=["Subjects & Curriculum"])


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
        }
        for s in subjects
    ]


@router.post("", response_model=SubjectOut)
async def create_subject(
    data: SubjectCreate,
    user: User = Depends(require_permission("subjects.manage")),
    db: AsyncSession = Depends(get_db),
):
    subject = Subject(
        organization_id=user.organization_id,
        class_id=data.class_id,
        name=data.name,
        code=data.code,
        credits=data.credits,
        teacher_id=data.teacher_id,
        syllabus_description=data.syllabus_description,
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
    }
