from datetime import datetime, timezone
from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, get_user_permissions, require_permission
from app.core.db import get_db
from app.models import Assignment, AssignmentSubmission, SchoolClass, StudentProfile, Subject, User
from app.schemas.schemas import (
    AssignmentCreate,
    AssignmentOut,
    GradeSubmissionRequest,
    SubmissionCreate,
    SubmissionOut,
)

router = APIRouter(prefix="/assignments", tags=["Assignments & LMS"])


class AssignmentUpdate(BaseModel):
    class_id: Optional[int] = None
    subject_id: Optional[int] = None
    title: Optional[str] = Field(None, min_length=1, max_length=180)
    description: Optional[str] = None
    due_date: Optional[datetime] = None
    max_marks: Optional[float] = Field(None, gt=0, le=10000)
    attachment_url: Optional[str] = Field(None, max_length=500)


async def _check_class_and_subject(db: AsyncSession, user: User, class_id, subject_id) -> None:
    """The class and subject must belong to the caller's institution."""
    for field, model, value in (("class_id", SchoolClass, class_id), ("subject_id", Subject, subject_id)):
        if value is None:
            continue
        found = await db.execute(
            select(model.id).where(model.id == value, model.organization_id == user.organization_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=422, detail=f"{field} does not exist in this institution")


async def _get_own_assignment(db: AsyncSession, user: User, assignment_id: int) -> Assignment:
    res = await db.execute(
        select(Assignment)
        .options(
            selectinload(Assignment.subject),
            selectinload(Assignment.teacher),
            selectinload(Assignment.school_class),
        )
        .where(Assignment.id == assignment_id, Assignment.organization_id == user.organization_id)
    )
    a = res.scalar_one_or_none()
    if a is None:
        raise HTTPException(status_code=404, detail="Assignment not found")
    return a


def _can_change(user: User, assignment: Assignment) -> bool:
    """The teacher who published it, or someone who manages the institution settings."""
    return assignment.teacher_id == user.id or "settings.manage" in set(get_user_permissions(user))


@router.get("", response_model=List[AssignmentOut])
async def list_assignments(
    class_id: Optional[int] = None,
    subject_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(Assignment)
        .options(
            selectinload(Assignment.subject),
            selectinload(Assignment.teacher),
            selectinload(Assignment.school_class),
        )
        .where(Assignment.organization_id == user.organization_id)
    )
    if class_id:
        query = query.where(Assignment.class_id == class_id)
    if subject_id:
        query = query.where(Assignment.subject_id == subject_id)

    res = await db.execute(query.order_by(Assignment.due_date.desc()))
    assignments = res.scalars().all()

    output = []
    for a in assignments:
        # count submissions
        sub_count_res = await db.execute(
            select(func.count(AssignmentSubmission.id)).where(AssignmentSubmission.assignment_id == a.id)
        )
        sub_count = sub_count_res.scalar() or 0
        c_name = f"{a.school_class.name} - {a.school_class.section}" if a.school_class else None
        output.append({
            "id": a.id,
            "class_id": a.class_id,
            "class_name": c_name,
            "subject_id": a.subject_id,
            "subject_name": a.subject.name if a.subject else None,
            "teacher_id": a.teacher_id,
            "teacher_name": a.teacher.full_name if a.teacher else None,
            "title": a.title,
            "description": a.description,
            "due_date": a.due_date,
            "max_marks": a.max_marks,
            "created_at": a.created_at,
            "submissions_count": sub_count,
        })
    return output


@router.post("", response_model=AssignmentOut)
async def create_assignment(
    data: AssignmentCreate,
    user: User = Depends(require_permission("assignments.create")),
    db: AsyncSession = Depends(get_db),
):
    await _check_class_and_subject(db, user, data.class_id, data.subject_id)
    assignment = Assignment(
        organization_id=user.organization_id,
        class_id=data.class_id,
        subject_id=data.subject_id,
        teacher_id=user.id,
        title=data.title,
        description=data.description,
        due_date=data.due_date,
        max_marks=data.max_marks,
        attachment_url=data.attachment_url,
    )
    db.add(assignment)
    await db.commit()
    await db.refresh(assignment)

    # Fetch names
    c_res = await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id))
    sc = c_res.scalar_one_or_none()
    sub_res = await db.execute(select(Subject).where(Subject.id == data.subject_id))
    sub = sub_res.scalar_one_or_none()

    return {
        "id": assignment.id,
        "class_id": assignment.class_id,
        "class_name": f"{sc.name} - {sc.section}" if sc else None,
        "subject_id": assignment.subject_id,
        "subject_name": sub.name if sub else None,
        "teacher_id": user.id,
        "teacher_name": user.full_name,
        "title": assignment.title,
        "description": assignment.description,
        "due_date": assignment.due_date,
        "max_marks": assignment.max_marks,
        "created_at": assignment.created_at,
        "submissions_count": 0,
    }


@router.get("/{assignment_id}/submissions", response_model=List[SubmissionOut])
async def list_submissions(
    assignment_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await _get_own_assignment(db, user, assignment_id)
    res = await db.execute(
        select(AssignmentSubmission)
        .options(
            selectinload(AssignmentSubmission.student).selectinload(StudentProfile.user)
        )
        .where(AssignmentSubmission.assignment_id == assignment_id)
        .order_by(AssignmentSubmission.submitted_at.desc())
    )
    subs = res.scalars().all()
    # Reviewers (assignments.grade) see everyone; anyone else sees only their own work.
    if "assignments.grade" not in set(get_user_permissions(user)):
        subs = [s for s in subs if s.student is not None and s.student.user_id == user.id]

    return [
        {
            "id": s.id,
            "assignment_id": s.assignment_id,
            "student_id": s.student_id,
            "student_name": s.student.user.full_name if s.student and s.student.user else None,
            "roll_number": s.student.roll_number if s.student else None,
            "submitted_at": s.submitted_at,
            "content": s.content,
            "file_url": s.file_url,
            "marks_awarded": s.marks_awarded,
            "feedback": s.feedback,
            "status": s.status,
        }
        for s in subs
    ]


@router.post("/{assignment_id}/submit", response_model=SubmissionOut)
async def submit_assignment(
    assignment_id: int,
    data: SubmissionCreate,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Lookup student profile
    sp_res = await db.execute(select(StudentProfile).where(StudentProfile.user_id == user.id))
    profile = sp_res.scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=403, detail="Only enrolled students can submit assignments")

    # Check assignment
    a_res = await db.execute(select(Assignment).where(Assignment.id == assignment_id, Assignment.organization_id == user.organization_id))
    assignment = a_res.scalar_one_or_none()
    if not assignment:
        raise HTTPException(status_code=404, detail="Assignment not found")

    if not (data.content or "").strip() and not (data.file_url or "").strip():
        raise HTTPException(status_code=422, detail="Write your answer or attach a file before submitting")

    # One submission per student per assignment: resubmitting replaces it until it is graded.
    prev_res = await db.execute(
        select(AssignmentSubmission).where(
            AssignmentSubmission.assignment_id == assignment_id,
            AssignmentSubmission.student_id == profile.id,
        )
    )
    sub = prev_res.scalars().first()
    if sub is not None:
        if sub.status == "graded":
            raise HTTPException(status_code=409, detail="This work has already been graded and can no longer be changed")
        sub.content = data.content
        sub.file_url = data.file_url
        sub.submitted_at = datetime.now(timezone.utc)
    else:
        sub = AssignmentSubmission(
            assignment_id=assignment_id,
            student_id=profile.id,
            content=data.content,
            file_url=data.file_url,
            status="submitted",
        )
        db.add(sub)
    await db.commit()
    await db.refresh(sub)

    return {
        "id": sub.id,
        "assignment_id": sub.assignment_id,
        "student_id": profile.id,
        "student_name": user.full_name,
        "roll_number": profile.roll_number,
        "submitted_at": sub.submitted_at,
        "content": sub.content,
        "file_url": sub.file_url,
        "marks_awarded": None,
        "feedback": None,
        "status": sub.status,
    }


@router.put("/submissions/{submission_id}/grade")
async def grade_submission(
    submission_id: int,
    data: GradeSubmissionRequest,
    user: User = Depends(require_permission("assignments.grade")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(AssignmentSubmission)
        .join(Assignment, Assignment.id == AssignmentSubmission.assignment_id)
        .where(
            AssignmentSubmission.id == submission_id,
            Assignment.organization_id == user.organization_id,
        )
    )
    sub = res.scalar_one_or_none()
    if not sub:
        raise HTTPException(status_code=404, detail="Submission not found")

    max_marks = (
        await db.execute(select(Assignment.max_marks).where(Assignment.id == sub.assignment_id))
    ).scalar_one_or_none()
    if data.marks_awarded < 0 or (max_marks is not None and data.marks_awarded > max_marks):
        raise HTTPException(status_code=422, detail="Marks must be between 0 and the assignment's maximum marks")

    sub.marks_awarded = data.marks_awarded
    sub.feedback = data.feedback
    sub.status = "graded"
    await db.commit()
    return {"status": "success", "message": "Submission graded successfully"}


def _assignment_out(a: Assignment, submissions_count: int) -> dict:
    return {
        "id": a.id,
        "class_id": a.class_id,
        "class_name": f"{a.school_class.name} - {a.school_class.section}" if a.school_class else None,
        "subject_id": a.subject_id,
        "subject_name": a.subject.name if a.subject else None,
        "teacher_id": a.teacher_id,
        "teacher_name": a.teacher.full_name if a.teacher else None,
        "title": a.title,
        "description": a.description,
        "due_date": a.due_date,
        "max_marks": a.max_marks,
        "created_at": a.created_at,
        "submissions_count": submissions_count,
    }


async def _submission_count(db: AsyncSession, assignment_id: int) -> int:
    res = await db.execute(
        select(func.count(AssignmentSubmission.id)).where(AssignmentSubmission.assignment_id == assignment_id)
    )
    return res.scalar() or 0


@router.put("/{assignment_id}", response_model=AssignmentOut)
async def update_assignment(
    assignment_id: int,
    data: AssignmentUpdate,
    user: User = Depends(require_permission("assignments.create")),
    db: AsyncSession = Depends(get_db),
):
    a = await _get_own_assignment(db, user, assignment_id)
    if not _can_change(user, a):
        raise HTTPException(status_code=403, detail="Only the teacher who published this can change it")
    changes = data.model_dump(exclude_unset=True)
    for required in ("class_id", "subject_id", "title", "due_date", "max_marks"):
        if required in changes and changes[required] is None:
            raise HTTPException(status_code=422, detail=f"{required} cannot be empty")
    await _check_class_and_subject(db, user, changes.get("class_id"), changes.get("subject_id"))
    for key, value in changes.items():
        setattr(a, key, value)
    await db.commit()
    a = await _get_own_assignment(db, user, assignment_id)
    return _assignment_out(a, await _submission_count(db, a.id))


@router.delete("/{assignment_id}")
async def delete_assignment(
    assignment_id: int,
    user: User = Depends(require_permission("assignments.create")),
    db: AsyncSession = Depends(get_db),
):
    a = await _get_own_assignment(db, user, assignment_id)
    if not _can_change(user, a):
        raise HTTPException(status_code=403, detail="Only the teacher who published this can delete it")
    count = await _submission_count(db, a.id)
    if count:
        raise HTTPException(
            status_code=409,
            detail=f"{count} submission(s) already exist for this assignment, so it cannot be deleted.",
        )
    await db.delete(a)
    await db.commit()
    return {"deleted": True, "id": assignment_id}
