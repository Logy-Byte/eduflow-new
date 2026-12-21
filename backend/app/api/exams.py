from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, is_own_records_only, own_student_ids, require_permission
from app.core.db import get_db
from app.models import AcademicYear, Exam, ExamSchedule, SchoolClass, StudentGrade, StudentProfile, Subject, User
from app.schemas.schemas import (
    BatchGradeRequest,
    ExamCreate,
    ExamOut,
    ExamScheduleCreate,
    ExamScheduleUpdate,
    ExamUpdate,
    StudentGradeOut,
)

router = APIRouter(prefix="/exams", tags=["Examinations & Grading"])


def _valid_clock(value: str) -> bool:
    parts = (value or "").strip().split(":")
    if len(parts) != 2 or not all(p.isdigit() for p in parts):
        return False
    return 0 <= int(parts[0]) <= 23 and 0 <= int(parts[1]) <= 59


def _clock_minutes(value: str) -> int:
    h, m = value.strip().split(":")
    return int(h) * 60 + int(m)


async def _own_row(db: AsyncSession, user: User, model, row_id, label: str):
    """The row must belong to the caller's institution; otherwise 404."""
    res = await db.execute(
        select(model).where(model.id == row_id, model.organization_id == user.organization_id)
    )
    row = res.scalar_one_or_none()
    if row is None:
        raise HTTPException(status_code=404, detail=f"{label} not found")
    return row


async def _get_own_exam(db: AsyncSession, user: User, exam_id: int) -> Exam:
    return await _own_row(db, user, Exam, exam_id, "Exam")


async def _get_own_schedule(db: AsyncSession, user: User, schedule_id: int) -> ExamSchedule:
    res = await db.execute(
        select(ExamSchedule)
        .join(Exam, ExamSchedule.exam_id == Exam.id)
        .where(ExamSchedule.id == schedule_id, Exam.organization_id == user.organization_id)
    )
    sch = res.scalar_one_or_none()
    if sch is None:
        raise HTTPException(status_code=404, detail="Exam schedule not found")
    return sch


def _check_dates(start, end):
    if end < start:
        raise HTTPException(status_code=422, detail="End date must not be before the start date")


def _check_schedule_values(start_time, end_time, max_marks, passing_marks):
    if not _valid_clock(start_time) or not _valid_clock(end_time):
        raise HTTPException(status_code=422, detail="Times must be in 24-hour HH:MM format")
    if _clock_minutes(end_time) <= _clock_minutes(start_time):
        raise HTTPException(status_code=422, detail="End time must be after the start time")
    if max_marks <= 0:
        raise HTTPException(status_code=422, detail="Maximum marks must be more than zero")
    if passing_marks < 0 or passing_marks > max_marks:
        raise HTTPException(status_code=422, detail="Passing marks must be between zero and the maximum marks")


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
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    _check_dates(data.start_date, data.end_date)
    if data.academic_year_id is not None:
        await _own_row(db, user, AcademicYear, data.academic_year_id, "Academic year")
    exam = Exam(
        organization_id=user.organization_id,
        academic_year_id=data.academic_year_id,
        name=data.name.strip(),
        exam_type=data.exam_type or "term",
        start_date=data.start_date,
        end_date=data.end_date,
        is_published=False,
    )
    db.add(exam)
    await db.commit()
    await db.refresh(exam)
    return exam


@router.put("/{exam_id}", response_model=ExamOut)
async def update_exam(
    exam_id: int,
    data: ExamUpdate,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    exam = await _get_own_exam(db, user, exam_id)
    values = data.model_dump(exclude_unset=True)
    if "academic_year_id" in values and values["academic_year_id"] is not None:
        await _own_row(db, user, AcademicYear, values["academic_year_id"], "Academic year")
    start = values.get("start_date", exam.start_date)
    end = values.get("end_date", exam.end_date)
    _check_dates(start, end)
    if "name" in values:
        exam.name = values["name"].strip()
    if "exam_type" in values and values["exam_type"]:
        exam.exam_type = values["exam_type"]
    if "academic_year_id" in values:
        exam.academic_year_id = values["academic_year_id"]
    exam.start_date = start
    exam.end_date = end
    await db.commit()
    await db.refresh(exam)
    return exam


@router.delete("/{exam_id}")
async def delete_exam(
    exam_id: int,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    exam = await _get_own_exam(db, user, exam_id)
    count = (
        await db.execute(select(func.count(ExamSchedule.id)).where(ExamSchedule.exam_id == exam.id))
    ).scalar_one()
    if count:
        raise HTTPException(
            status_code=409,
            detail="This exam has subject schedules. Remove them first.",
        )
    await db.delete(exam)
    await db.commit()
    return {"status": "deleted"}


@router.post("/schedules")
async def create_exam_schedule(
    data: ExamScheduleCreate,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    await _get_own_exam(db, user, data.exam_id)
    await _own_row(db, user, SchoolClass, data.class_id, "Class")
    await _own_row(db, user, Subject, data.subject_id, "Subject")
    _check_schedule_values(data.start_time, data.end_time, data.max_marks, data.passing_marks)
    sch = ExamSchedule(
        exam_id=data.exam_id,
        class_id=data.class_id,
        subject_id=data.subject_id,
        exam_date=data.exam_date,
        start_time=data.start_time.strip(),
        end_time=data.end_time.strip(),
        max_marks=data.max_marks,
        passing_marks=data.passing_marks,
    )
    db.add(sch)
    await db.commit()
    await db.refresh(sch)
    return {"status": "success", "id": sch.id}


def _schedule_out(sch: ExamSchedule) -> dict:
    return {
        "id": sch.id,
        "exam_id": sch.exam_id,
        "class_id": sch.class_id,
        "subject_id": sch.subject_id,
        "exam_date": str(sch.exam_date),
        "start_time": sch.start_time,
        "end_time": sch.end_time,
        "max_marks": sch.max_marks,
        "passing_marks": sch.passing_marks,
    }


@router.get("/{exam_id}/schedules")
async def list_exam_schedules(
    exam_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    exam = await _get_own_exam(db, user, exam_id)
    res = await db.execute(
        select(ExamSchedule)
        .where(ExamSchedule.exam_id == exam.id)
        .order_by(ExamSchedule.exam_date, ExamSchedule.start_time)
    )
    return [_schedule_out(x) for x in res.scalars().all()]


@router.put("/schedules/{schedule_id}")
async def update_exam_schedule(
    schedule_id: int,
    data: ExamScheduleUpdate,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    sch = await _get_own_schedule(db, user, schedule_id)
    values = data.model_dump(exclude_unset=True)
    if values.get("class_id") is not None:
        await _own_row(db, user, SchoolClass, values["class_id"], "Class")
    if values.get("subject_id") is not None:
        await _own_row(db, user, Subject, values["subject_id"], "Subject")
    _check_schedule_values(
        values.get("start_time", sch.start_time),
        values.get("end_time", sch.end_time),
        values.get("max_marks", sch.max_marks),
        values.get("passing_marks", sch.passing_marks),
    )
    for field in ("class_id", "subject_id", "exam_date", "max_marks", "passing_marks"):
        if values.get(field) is not None:
            setattr(sch, field, values[field])
    for field in ("start_time", "end_time"):
        if field in values:
            setattr(sch, field, values[field].strip())
    await db.commit()
    await db.refresh(sch)
    return _schedule_out(sch)


@router.delete("/schedules/{schedule_id}")
async def delete_exam_schedule(
    schedule_id: int,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    sch = await _get_own_schedule(db, user, schedule_id)
    count = (
        await db.execute(select(func.count(StudentGrade.id)).where(StudentGrade.exam_schedule_id == sch.id))
    ).scalar_one()
    if count:
        raise HTTPException(status_code=409, detail="Marks have been entered for this schedule.")
    await db.delete(sch)
    await db.commit()
    return {"status": "deleted"}


@router.get("/{exam_id}/grades", response_model=List[StudentGradeOut])
async def list_exam_grades(
    exam_id: int,
    class_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await _get_own_exam(db, user, exam_id)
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

    # Staff who grade or manage exams see every mark. Everyone else sees only their own.
    if is_own_records_only(user) or not has_any_permission(user, "exams.grade", "exams.manage"):
        own = await own_student_ids(db, user)
        grades = [g for g in grades if g.student_id in own]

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
    schedule = await _get_own_schedule(db, user, data.exam_schedule_id)
    max_marks = float(schedule.max_marks or 100.0) or 100.0
    student_ids = {e.student_id for e in data.grades}
    if student_ids:
        found = (
            await db.execute(
                select(func.count(StudentProfile.id)).where(
                    StudentProfile.id.in_(student_ids),
                    StudentProfile.organization_id == user.organization_id,
                )
            )
        ).scalar_one()
        if found != len(student_ids):
            raise HTTPException(status_code=404, detail="Student not found")
    for entry in data.grades:
        existing = await db.execute(
            select(StudentGrade).where(
                StudentGrade.exam_schedule_id == data.exam_schedule_id,
                StudentGrade.student_id == entry.student_id,
            )
        )
        rec = existing.scalar_one_or_none()
        letter = (entry.grade_letter or "").strip()
        if not letter:
            pct = (round(float(entry.marks_obtained), 2) / max_marks * 100) if entry.marks_obtained is not None else None
            letter = _grade_from_pct(pct) if pct is not None else ""
        # Store the rounded mark, not the float the browser sent: 586.69999999999999
        # came from storing the raw value.
        rounded = round(float(entry.marks_obtained), 2) if entry.marks_obtained is not None else None
        if rec:
            rec.marks_obtained = rounded
            rec.grade_letter = letter or None
            rec.remarks = entry.remarks
        else:
            rec = StudentGrade(
                exam_schedule_id=data.exam_schedule_id,
                student_id=entry.student_id,
                marks_obtained=rounded,
                grade_letter=letter or None,
                remarks=entry.remarks,
            )
            db.add(rec)

    await db.commit()
    return {"status": "success", "message": f"Entered grades for {len(data.grades)} students"}


def _grade_from_pct(pct: float) -> str:
    if pct >= 90:
        return "A+"
    if pct >= 80:
        return "A"
    if pct >= 70:
        return "B+"
    if pct >= 60:
        return "B"
    if pct >= 50:
        return "C"
    if pct >= 35:
        return "D"
    return "F"


@router.post("/{exam_id}/publish")
async def publish_exam_results(
    exam_id: int,
    published: bool = True,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Publish or unpublish examination results for students and parents."""
    exam = await _get_own_exam(db, user, exam_id)
    exam.is_published = published
    await db.commit()
    await db.refresh(exam)
    return {"id": exam.id, "name": exam.name, "is_published": bool(exam.is_published)}


@router.get("/{exam_id}/results")
async def get_exam_results(
    exam_id: int,
    class_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Computed exam result sheet with totals, percentages, grades, pass/fail, and rank."""
    exam = await _get_own_exam(db, user, exam_id)
    can_view_all = (not is_own_records_only(user)) and has_any_permission(user, "exams.grade", "exams.manage", "reports.view")
    if not can_view_all and not exam.is_published:
        return {"exam_id": exam.id, "exam_name": exam.name, "is_published": False, "results": []}

    q = (
        select(StudentGrade)
        .options(
            selectinload(StudentGrade.exam_schedule).selectinload(ExamSchedule.subject),
            selectinload(StudentGrade.student).selectinload(StudentProfile.user),
        )
        .join(ExamSchedule, StudentGrade.exam_schedule_id == ExamSchedule.id)
        .where(ExamSchedule.exam_id == exam.id)
    )
    if class_id is not None:
        q = q.where(ExamSchedule.class_id == class_id)

    grades = (await db.execute(q)).scalars().all()
    by_student = {}
    for g in grades:
        sch = g.exam_schedule
        st = g.student
        if not sch or not st:
            continue
        bucket = by_student.setdefault(
            st.id,
            {
                "student_id": st.id,
                "student_name": st.user.full_name if st.user else None,
                "roll_number": st.roll_number,
                "class_id": sch.class_id,
                "total_obtained": 0.0,
                "total_max": 0.0,
                "passed_all": True,
                "subjects": [],
            },
        )
        bucket["total_obtained"] += float(g.marks_obtained or 0.0)
        bucket["total_max"] += float(sch.max_marks or 0.0)
        passed_sub = float(g.marks_obtained or 0.0) >= float(sch.passing_marks or 0.0)
        if not passed_sub:
            bucket["passed_all"] = False
        bucket["subjects"].append({
            "subject_id": sch.subject_id,
            "subject_name": sch.subject.name if sch.subject else None,
            "marks_obtained": g.marks_obtained,
            "max_marks": sch.max_marks,
            "passing_marks": sch.passing_marks,
            "grade_letter": g.grade_letter,
            "passed": passed_sub,
            "remarks": g.remarks,
        })

    rows = list(by_student.values())
    for r in rows:
        r["total_obtained"] = round(r["total_obtained"], 2)
        r["total_max"] = round(r["total_max"], 2)
        pct = round((r["total_obtained"] / r["total_max"] * 100.0), 2) if r["total_max"] > 0 else 0.0
        r["percentage"] = pct
        r["overall_grade"] = _grade_from_pct(pct)
        r["result"] = "PASS" if (r["passed_all"] and r["subjects"]) else "FAIL"

    # Rank inside one scope only: the same class sitting the same paper total. Two
    # students with different totals are not comparable, so they never share a rank
    # list - that is how 784.5/800 used to sit below 588.8/600.
    scopes = {}
    for r in rows:
        scopes.setdefault((r["class_id"], r["total_max"]), []).append(r)
    for (scope_class, scope_total), group in scopes.items():
        group.sort(key=lambda x: (-x["percentage"], -x["total_obtained"]))
        for idx, r in enumerate(group, start=1):
            r["rank"] = idx
            r["rank_scope"] = {
                "class_id": scope_class,
                "total_marks": scope_total,
                "students_ranked": len(group),
            }

    rows.sort(key=lambda x: (x["class_id"] or 0, -x["percentage"], -x["total_obtained"]))

    if not can_view_all:
        own = await own_student_ids(db, user)
        rows = [r for r in rows if r["student_id"] in own]

    return {
        "exam_id": exam.id,
        "exam_name": exam.name,
        "is_published": bool(exam.is_published),
        "results": rows,
    }


@router.get("/{exam_id}/report-card/{student_id}")
async def get_student_report_card(
    exam_id: int,
    student_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Structured student report card / marksheet for an exam."""
    can_view_all = (not is_own_records_only(user)) and has_any_permission(user, "exams.grade", "exams.manage", "reports.view")
    if not can_view_all:
        own = await own_student_ids(db, user)
        if student_id not in own:
            raise HTTPException(status_code=403, detail="You may only view your own report card")

    data = await get_exam_results(exam_id=exam_id, class_id=None, user=user, db=db)
    match = next((r for r in data["results"] if r["student_id"] == student_id), None)
    if not match:
        raise HTTPException(status_code=404, detail="Report card not found or results not published yet")
    return {
        "institution": user.organization.name if user.organization else "EduFlow",
        "exam_id": data["exam_id"],
        "exam_name": data["exam_name"],
        "report_card": match,
    }
