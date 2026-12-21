"""A student's transcript: every published exam across every year, one document."""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, own_student_ids
from app.core.db import get_db
from app.models import (
    Exam,
    ExamSchedule,
    GradeScale,
    StudentGrade,
    StudentProfile,
    Subject,
    User,
)

router = APIRouter(prefix="/exams", tags=["Transcript"])


def _grade_for(percentage: float, scale: Optional[GradeScale]) -> Optional[dict]:
    if scale is None:
        return None
    for band in scale.bands or []:
        if band["min_percent"] <= percentage <= band["max_percent"]:
            return {
                "grade": band["grade"],
                "points": band.get("points"),
                "passed": percentage >= float(scale.pass_percent or 0),
            }
    return {"grade": None, "points": None, "passed": percentage >= float(scale.pass_percent or 0)}


@router.get("/students/{student_id}/transcript")
async def transcript(
    student_id: int,
    year: Optional[int] = None,
    include_unpublished: bool = False,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Everything a transfer certificate or a board application needs: each exam the
    student sat, the subjects and marks, the total, the percentage and the grade on the
    school's own scale, grouped by year.

    Only published exams are shown unless the caller is staff and asks for the rest.
    """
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

    staff = has_any_permission(user, "exams.manage", "reports.view", "students.manage")
    if not staff and student_id not in await own_student_ids(db, user):
        raise HTTPException(status_code=404, detail="Student not found")
    show_unpublished = bool(include_unpublished and staff)

    rows = (
        await db.execute(
            select(StudentGrade, ExamSchedule, Exam, Subject)
            .join(ExamSchedule, StudentGrade.exam_schedule_id == ExamSchedule.id)
            .join(Exam, ExamSchedule.exam_id == Exam.id)
            .outerjoin(Subject, ExamSchedule.subject_id == Subject.id)
            .where(
                StudentGrade.student_id == student_id,
                Exam.organization_id == user.organization_id,
            )
            .order_by(Exam.start_date, Subject.name)
        )
    ).all()

    scale = (
        await db.execute(
            select(GradeScale).where(
                GradeScale.organization_id == user.organization_id,
                GradeScale.is_default.is_(True),
            )
        )
    ).scalar_one_or_none()

    by_exam: dict = {}
    for mark, schedule, exam, subject in rows:
        if not exam.is_published and not show_unpublished:
            continue
        if year and exam.start_date and exam.start_date.year != year:
            continue
        entry = by_exam.setdefault(
            exam.id,
            {
                "exam_id": exam.id,
                "exam": exam.name,
                "exam_type": exam.exam_type,
                "start_date": exam.start_date,
                "end_date": exam.end_date,
                "published": bool(exam.is_published),
                "subjects": [],
                "total_obtained": 0.0,
                "total_max": 0.0,
            },
        )
        max_marks = float(schedule.max_marks or 0)
        entry["subjects"].append(
            {
                "subject": subject.name if subject else None,
                "subject_code": getattr(subject, "code", None) if subject else None,
                "marks_obtained": mark.marks_obtained,
                "max_marks": max_marks,
                "passing_marks": schedule.passing_marks,
                "grade_letter": mark.grade_letter,
                "passed": (mark.marks_obtained or 0) >= float(schedule.passing_marks or 0),
                "remarks": mark.remarks,
            }
        )
        entry["total_obtained"] = round(entry["total_obtained"] + float(mark.marks_obtained or 0), 2)
        entry["total_max"] = round(entry["total_max"] + max_marks, 2)

    exams = []
    for entry in by_exam.values():
        percentage = (
            round(entry["total_obtained"] / entry["total_max"] * 100, 2)
            if entry["total_max"]
            else 0.0
        )
        entry["percentage"] = percentage
        entry["grade"] = _grade_for(percentage, scale)
        entry["result"] = (
            "pass" if all(s["passed"] for s in entry["subjects"]) else "fail"
        ) if entry["subjects"] else None
        exams.append(entry)
    exams.sort(key=lambda e: (str(e["start_date"] or ""), e["exam_id"]))

    years: dict = {}
    for entry in exams:
        key = entry["start_date"].year if entry["start_date"] else "unknown"
        bucket = years.setdefault(key, {"year": key, "exams": 0, "best_percentage": None})
        bucket["exams"] += 1
        if bucket["best_percentage"] is None or entry["percentage"] > bucket["best_percentage"]:
            bucket["best_percentage"] = entry["percentage"]

    student_user = (
        await db.execute(select(User).where(User.id == profile.user_id))
    ).scalar_one_or_none()

    return {
        "student": {
            "id": profile.id,
            "name": student_user.full_name if student_user else None,
            "roll_number": profile.roll_number,
            "admission_number": profile.admission_number,
            "date_of_birth": profile.dob,
        },
        "grade_scale": scale.name if scale else None,
        "years": [years[k] for k in sorted(years, key=lambda k: str(k))],
        "exams": exams,
        "counts": {"exams": len(exams), "subjects": sum(len(e["subjects"]) for e in exams)},
    }
