"""Board and state result imports: bring an outside result sheet into the school.

A board or a state examination office hands back a sheet of marks, not an API.
This reads that sheet, shows exactly what it would do before it does it, and then
writes it as a published exam so transcripts, report cards and analytics see the
real board result rather than a typed-in copy.

Nothing is written on preview. The import refuses a second exam with the same
name, so a double press cannot double the results.
"""
import csv
import io
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import record_activity, require_permission
from app.core.db import get_db
from app.models import (
    Exam,
    ExamSchedule,
    SchoolClass,
    StudentGrade,
    StudentProfile,
    Subject,
    User,
)

router = APIRouter(prefix="/board-results", tags=["Board result imports"])

REQUIRED_COLUMNS = ("admission_number", "subject", "max_marks", "marks_obtained")
TEMPLATE = (
    "admission_number,student_name,class,subject,subject_code,max_marks,marks_obtained,grade,remarks\n"
    "ADM-1001,Asha Raman,Class 10 - A,Mathematics,MTH,80,72,A,Cleared\n"
    "ADM-1001,Asha Raman,Class 10 - A,Science,SCI,80,65,B,Cleared\n"
)


class BoardImportIn(BaseModel):
    csv: str = Field(min_length=1)
    exam_name: str = Field(min_length=1, max_length=120)
    board: str = Field(default="CBSE", max_length=60)
    exam_date: Optional[date] = None
    publish: bool = True


def _parse(csv_text: str) -> list:
    """Rows as dicts, with the file's own errors reported rather than raised one
    at a time, so a school sees every bad line at once."""
    text = csv_text.lstrip("\ufeff")
    reader = csv.DictReader(io.StringIO(text))
    if reader.fieldnames is None:
        raise HTTPException(status_code=422, detail="The file has no header row")
    headers = {(name or "").strip().lower() for name in reader.fieldnames}
    missing = [column for column in REQUIRED_COLUMNS if column not in headers]
    if missing:
        raise HTTPException(
            status_code=422,
            detail=(
                "The file is missing these columns: " + ", ".join(missing)
                + ". Required: " + ", ".join(REQUIRED_COLUMNS)
            ),
        )
    rows = []
    for index, raw in enumerate(reader, start=2):
        clean = {(key or "").strip().lower(): (value or "").strip()
                 for key, value in raw.items()}
        if not any(clean.values()):
            continue
        rows.append((index, clean))
    if not rows:
        raise HTTPException(status_code=422, detail="The file has no rows")
    return rows


async def _resolve(db: AsyncSession, org_id: int, rows: list) -> dict:
    """Match every row to a student and a class, and say what is wrong with the rest."""
    admissions = {row["admission_number"] for _line, row in rows if row.get("admission_number")}
    profiles = (
        await db.execute(
            select(StudentProfile, User.full_name, SchoolClass.name, SchoolClass.section)
            .join(User, User.id == StudentProfile.user_id)
            .outerjoin(SchoolClass, SchoolClass.id == StudentProfile.class_id)
            .where(
                StudentProfile.organization_id == org_id,
                StudentProfile.admission_number.in_(admissions) if admissions else False,
            )
        )
    ).all()
    by_admission = {}
    for profile, full_name, class_name, section in profiles:
        if profile.admission_number:
            by_admission[profile.admission_number] = {
                "student_id": profile.id,
                "name": full_name,
                "class_id": profile.class_id,
                "class_name": f"{class_name} - {section}" if class_name else None,
            }

    parsed = []
    problems = []
    for line, row in rows:
        admission = row.get("admission_number")
        student = by_admission.get(admission)
        if not student:
            problems.append({"line": line, "admission_number": admission,
                             "problem": "No student at this school has that admission number"})
            continue
        try:
            max_marks = float(row.get("max_marks") or "")
            obtained = float(row.get("marks_obtained") or "")
        except ValueError:
            problems.append({"line": line, "admission_number": admission,
                             "problem": "Marks must be numbers"})
            continue
        if max_marks <= 0:
            problems.append({"line": line, "admission_number": admission,
                             "problem": "max_marks must be more than zero"})
            continue
        if obtained < 0 or obtained > max_marks:
            problems.append({"line": line, "admission_number": admission,
                             "problem": f"Marks {obtained:g} do not fit in {max_marks:g}"})
            continue
        if not student["class_id"]:
            problems.append({"line": line, "admission_number": admission,
                             "problem": "That student is not in a class, so the result has nowhere to sit"})
            continue
        parsed.append({
            "line": line,
            "student_id": student["student_id"],
            "student_name": student["name"],
            "class_id": student["class_id"],
            "class_name": student["class_name"],
            "subject": row.get("subject") or "Subject",
            "subject_code": row.get("subject_code") or None,
            "max_marks": max_marks,
            "marks_obtained": obtained,
            "grade": row.get("grade") or None,
            "remarks": row.get("remarks") or None,
        })

    # The same student twice for the same subject is a mistake in the sheet.
    seen = set()
    deduped = []
    for row in parsed:
        key = (row["student_id"], row["subject"].lower())
        if key in seen:
            problems.append({"line": row["line"], "admission_number": None,
                             "problem": f"Duplicate row for {row['student_name']} in {row['subject']}"})
            continue
        seen.add(key)
        deduped.append(row)

    return {
        "rows": deduped,
        "problems": problems,
        "students": len({row["student_id"] for row in deduped}),
        "subjects": len({row["subject"].lower() for row in deduped}),
        "lines_read": len(rows),
    }


@router.get("/template")
async def template(user: User = Depends(require_permission("exams.manage"))):
    """The columns the import expects, with two example rows."""
    from fastapi.responses import PlainTextResponse

    return PlainTextResponse(
        TEMPLATE,
        media_type="text/csv",
        headers={"Content-Disposition": 'attachment; filename="board-results-template.csv"'},
    )


def _board_exam_name(data: BoardImportIn) -> str:
    """Canonical, tenant-local exam title used by both dry run and commit."""
    return f"{data.board} results - {data.exam_name}".strip()


@router.post("/preview")
async def preview(
    data: BoardImportIn,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    """What the import would do, without doing it."""
    rows = _parse(data.csv)
    resolved = await _resolve(db, user.organization_id, rows)
    existing = (
        await db.execute(
            select(Exam.id).where(
                Exam.organization_id == user.organization_id,
                func.lower(Exam.name) == _board_exam_name(data).lower(),
            )
        )
    ).scalar_one_or_none()
    return {
        "exam_name": data.exam_name,
        "board": data.board,
        "would_import": len(resolved["rows"]),
        "students": resolved["students"],
        "subjects": resolved["subjects"],
        "lines_read": resolved["lines_read"],
        "problems": resolved["problems"],
        "existing_exam_id": existing,
        "sample": resolved["rows"][:10],
    }


@router.post("/import")
async def import_results(
    data: BoardImportIn,
    user: User = Depends(require_permission("exams.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Writes the sheet as a published exam, one schedule per class and subject."""
    rows = _parse(data.csv)
    resolved = await _resolve(db, user.organization_id, rows)
    if resolved["problems"]:
        raise HTTPException(
            status_code=422,
            detail=(
                f"{len(resolved['problems'])} row(s) cannot be imported. "
                "Fix them and preview again; nothing was written."
            ),
        )
    if not resolved["rows"]:
        raise HTTPException(status_code=422, detail="There is nothing to import")

    name = _board_exam_name(data)
    clash = (
        await db.execute(
            select(Exam.id).where(
                Exam.organization_id == user.organization_id,
                func.lower(Exam.name) == name.lower(),
            )
        )
    ).scalar_one_or_none()
    if clash:
        raise HTTPException(
            status_code=409,
            detail=f"A board import called '{name}' already exists. Give this one a different name.",
        )

    exam = Exam(
        organization_id=user.organization_id,
        name=name,
        exam_type="board",
        start_date=data.exam_date or date.today(),
        end_date=data.exam_date or date.today(),
        is_published=False,
    )
    db.add(exam)
    await db.flush()

    # One schedule per class and subject, with the board's own maximum.
    schedules: dict = {}
    for row in resolved["rows"]:
        key = (row["class_id"], row["subject"].lower())
        if key in schedules:
            continue
        subject = (
            await db.execute(
                select(Subject).where(
                    Subject.organization_id == user.organization_id,
                    func.lower(Subject.name) == row["subject"].lower(),
                )
            )
        ).scalars().first()
        if subject is None:
            subject = Subject(
                organization_id=user.organization_id,
                name=row["subject"],
                code=row["subject_code"],
                class_id=row["class_id"],
            )
            db.add(subject)
            await db.flush()
        schedule = ExamSchedule(
            exam_id=exam.id,
            class_id=row["class_id"],
            subject_id=subject.id,
            exam_date=data.exam_date or date.today(),
            start_time="09:00",
            end_time="12:00",
            max_marks=row["max_marks"],
            passing_marks=round(row["max_marks"] * 0.33, 2),
        )
        db.add(schedule)
        await db.flush()
        schedules[key] = schedule

    for row in resolved["rows"]:
        schedule = schedules[(row["class_id"], row["subject"].lower())]
        existing = (
            await db.execute(
                select(StudentGrade).where(
                    StudentGrade.exam_schedule_id == schedule.id,
                    StudentGrade.student_id == row["student_id"],
                )
            )
        ).scalar_one_or_none()
        if existing:
            existing.marks_obtained = row["marks_obtained"]
            if row["grade"]:
                existing.grade_letter = row["grade"]
            existing.remarks = row["remarks"]
        else:
            db.add(StudentGrade(
                exam_schedule_id=schedule.id,
                student_id=row["student_id"],
                marks_obtained=row["marks_obtained"],
                grade_letter=row["grade"] or "A",
                remarks=row["remarks"],
            ))

    exam.is_published = bool(data.publish)
    await db.commit()
    await record_activity(
        db, user.organization_id, user.id, "exams.board_results_imported",
        entity_type="exam", entity_id=exam.id,
        details={"board": data.board, "rows": len(resolved["rows"]),
                 "students": resolved["students"], "published": exam.is_published},
    )
    await db.commit()
    return {
        "exam_id": exam.id,
        "exam_name": exam.name,
        "published": exam.is_published,
        "rows_imported": len(resolved["rows"]),
        "students": resolved["students"],
        "subjects": resolved["subjects"],
        "schedules": len(schedules),
    }
