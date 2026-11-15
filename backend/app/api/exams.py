from typing import List, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Exam, ExamSchedule, StudentGrade, StudentProfile, Subject, User
from app.schemas.schemas import (
    BatchGradeRequest,
    ExamCreate,
    ExamOut,
    ExamScheduleCreate,
    StudentGradeOut,
)

router = APIRouter(prefix="/exams", tags=["Examinations & Grading"])


@router.get("", response_model=List[ExamOut])
async def list_exams(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Exam)
        .where(Exam.organization_id == user.organization_id)
        .order_by(Exam.start_date.desc())
    )
    return res.scalars().all()


@router.post("", response_model=ExamOut)
async def create_exam(
    data: ExamCreate,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    exam = Exam(
        organization_id=user.organization_id,
        academic_year_id=data.academic_year_id,
        name=data.name,
        exam_type=data.exam_type or "term",
        start_date=data.start_date,
        end_date=data.end_date,
        is_published=False,
    )
    db.add(exam)
    await db.commit()
    await db.refresh(exam)

    # Broadcast exam_notification email
    try:
        from app.core.notifications.email_service import email_service
        # Notify user/admin
        if user.email:
            background_tasks.add_task(
                email_service.send_email,
                template_key="exam_notification",
                to_email=user.email,
                context={
                    "student_name": "Students & Parents",
                    "school_name": "EduFlow Academy",
                    "exam_title": exam.name,
                    "class_name": "All Batches",
                    "start_date": str(exam.start_date),
                    "instructions": f"{exam.exam_type.capitalize()} examination scheduled. Check timetable in student portal.",
                    "portal_url": f"/exams",
                },
            )
    except Exception as e:
        print(f"[EduFlow Exams] Exam notification email failed: {e}", flush=True)

    return exam


@router.post("/schedules")
async def create_exam_schedule(
    data: ExamScheduleCreate,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    sch = ExamSchedule(
        exam_id=data.exam_id,
        class_id=data.class_id,
        subject_id=data.subject_id,
        exam_date=data.exam_date,
        start_time=data.start_time,
        end_time=data.end_time,
        max_marks=data.max_marks,
        passing_marks=data.passing_marks,
    )
    db.add(sch)
    await db.commit()
    await db.refresh(sch)
    return {"status": "success", "id": sch.id}


@router.get("/{exam_id}/grades", response_model=List[StudentGradeOut])
async def list_exam_grades(
    exam_id: int,
    class_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(StudentGrade)
        .options(
            selectinload(StudentGrade.exam_schedule).selectinload(ExamSchedule.subject),
            selectinload(StudentGrade.student).selectinload(StudentProfile.user),
        )
        .join(ExamSchedule, StudentGrade.exam_schedule_id == ExamSchedule.id)
        .where(ExamSchedule.exam_id == exam_id)
    )
    if class_id:
        query = query.where(ExamSchedule.class_id == class_id)

    res = await db.execute(query)
    grades = res.scalars().all()

    return [
        {
            "id": g.id,
            "exam_schedule_id": g.exam_schedule_id,
            "subject_name": g.exam_schedule.subject.name if g.exam_schedule and g.exam_schedule.subject else None,
            "student_id": g.student_id,
            "student_name": g.student.user.full_name if g.student and g.student.user else None,
            "marks_obtained": g.marks_obtained,
            "grade_letter": g.grade_letter,
            "remarks": g.remarks,
        }
        for g in grades
    ]


@router.post("/grades/batch")
async def batch_enter_grades(
    data: BatchGradeRequest,
    user: User = Depends(require_permission("exams.grade")),
    db: AsyncSession = Depends(get_db),
):
    for entry in data.grades:
        existing = await db.execute(
            select(StudentGrade).where(
                StudentGrade.exam_schedule_id == data.exam_schedule_id,
                StudentGrade.student_id == entry.student_id,
            )
        )
        rec = existing.scalar_one_or_none()
        if rec:
            rec.marks_obtained = entry.marks_obtained
            rec.grade_letter = entry.grade_letter or "A"
            rec.remarks = entry.remarks
        else:
            rec = StudentGrade(
                exam_schedule_id=data.exam_schedule_id,
                student_id=entry.student_id,
                marks_obtained=entry.marks_obtained,
                grade_letter=entry.grade_letter or "A",
                remarks=entry.remarks,
            )
            db.add(rec)

    await db.commit()
    return {"status": "success", "message": f"Entered grades for {len(data.grades)} students"}
