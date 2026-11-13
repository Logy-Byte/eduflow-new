from datetime import datetime, timezone
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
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
    res = await db.execute(
        select(AssignmentSubmission)
        .options(
            selectinload(AssignmentSubmission.student).selectinload(StudentProfile.user)
        )
        .where(AssignmentSubmission.assignment_id == assignment_id)
        .order_by(AssignmentSubmission.submitted_at.desc())
    )
    subs = res.scalars().all()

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
    res = await db.execute(select(AssignmentSubmission).where(AssignmentSubmission.id == submission_id))
    sub = res.scalar_one_or_none()
    if not sub:
        raise HTTPException(status_code=404, detail="Submission not found")

    sub.marks_awarded = data.marks_awarded
    sub.feedback = data.feedback
    sub.status = "graded"
    await db.commit()
    return {"status": "success", "message": "Submission graded successfully"}
