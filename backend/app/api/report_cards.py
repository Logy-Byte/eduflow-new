"""Report cards: one PDF per student per term, ready to print or hand to a parent.

A report card here is one exam the student sat (the term exam), with every subject,
the total, the percentage, the grade on the school's own scale, the position in the
class and the attendance for the exam period. It is generated from the marks the
school already holds; nothing is typed twice and nothing is invented for a subject
the student has no mark in.
"""
import io
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import StreamingResponse
from sqlalchemy import case, func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, own_student_ids
from app.core.db import get_db
from app.models import (
    Exam,
    ExamSchedule,
    GradeScale,
    Organization,
    SchoolClass,
    StudentAttendance,
    StudentGrade,
    StudentProfile,
    Subject,
    User,
)

router = APIRouter(prefix="/report-cards", tags=["Report cards"])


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


async def _student(db: AsyncSession, user: User, student_id: int) -> StudentProfile:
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
        # A student or parent may see their own card, and nobody else's.
        raise HTTPException(status_code=404, detail="Student not found")
    return profile


async def _scale(db: AsyncSession, org_id: int) -> Optional[GradeScale]:
    return (
        await db.execute(
            select(GradeScale).where(
                GradeScale.organization_id == org_id,
                GradeScale.is_default.is_(True),
            )
        )
    ).scalar_one_or_none()


async def _exams_with_marks(db: AsyncSession, org_id: int, student_id: int):
    rows = (
        await db.execute(
            select(StudentGrade, ExamSchedule, Exam, Subject)
            .join(ExamSchedule, StudentGrade.exam_schedule_id == ExamSchedule.id)
            .join(Exam, ExamSchedule.exam_id == Exam.id)
            .outerjoin(Subject, ExamSchedule.subject_id == Subject.id)
            .where(
                StudentGrade.student_id == student_id,
                Exam.organization_id == org_id,
                Exam.is_published.is_(True),
            )
            .order_by(Exam.start_date, Subject.name)
        )
    ).all()
    return rows


def _subject_rows(rows) -> list:
    subjects = []
    total_obtained = 0.0
    total_max = 0.0
    for mark, schedule, _exam, subject in rows:
        max_marks = float(schedule.max_marks or 0)
        obtained = float(mark.marks_obtained or 0)
        subjects.append(
            {
                "subject": subject.name if subject else "Subject",
                "marks_obtained": obtained,
                "max_marks": max_marks,
                "passing_marks": float(schedule.passing_marks or 0),
                "grade_letter": mark.grade_letter,
                "passed": obtained >= float(schedule.passing_marks or 0),
                "remarks": mark.remarks,
            }
        )
        total_obtained += obtained
        total_max += max_marks
    return subjects, round(total_obtained, 2), round(total_max, 2)


async def _class_position(db: AsyncSession, exam_id: int, class_id: Optional[int],
                          student_id: int, percentage: float) -> Optional[dict]:
    """Where this student stands among the class that sat the same exam."""
    if not class_id:
        return None
    rows = (
        await db.execute(
            select(
                StudentGrade.student_id,
                func.sum(StudentGrade.marks_obtained),
                func.sum(ExamSchedule.max_marks),
            )
            .join(ExamSchedule, StudentGrade.exam_schedule_id == ExamSchedule.id)
            .join(StudentProfile, StudentProfile.id == StudentGrade.student_id)
            .where(
                ExamSchedule.exam_id == exam_id,
                StudentProfile.class_id == class_id,
            )
            .group_by(StudentGrade.student_id)
        )
    ).all()
    if not rows:
        return None
    scored = []
    for sid, obtained, max_marks in rows:
        total_max = float(max_marks or 0)
        scored.append((sid, round(float(obtained or 0) / total_max * 100, 2) if total_max else 0.0))
    scored.sort(key=lambda item: item[1], reverse=True)
    position = next((index + 1 for index, (sid, _p) in enumerate(scored) if sid == student_id), None)
    if position is None:
        return None
    return {"position": position, "of": len(scored)}


async def _attendance(db: AsyncSession, student_id: int, start: Optional[date],
                      end: Optional[date]) -> Optional[dict]:
    query = select(
        func.count(StudentAttendance.id),
        func.sum(case((StudentAttendance.status == "present", 1), else_=0)),
    ).where(StudentAttendance.student_id == student_id)
    if start:
        query = query.where(StudentAttendance.date >= start)
    if end:
        query = query.where(StudentAttendance.date <= end)
    total, present = (await db.execute(query)).one()
    if not total:
        return None
    return {
        "days": int(total),
        "present": int(present or 0),
        "percent": round((present or 0) / total * 100, 1),
    }


async def _card(db: AsyncSession, user: User, profile: StudentProfile, exam_id: int) -> dict:
    rows = await _exams_with_marks(db, user.organization_id, profile.id)
    rows = [row for row in rows if row[2].id == exam_id]
    if not rows:
        raise HTTPException(status_code=404, detail="No published marks for that exam")
    exam = rows[0][2]
    subjects, total_obtained, total_max = _subject_rows(rows)
    percentage = round(total_obtained / total_max * 100, 2) if total_max else 0.0
    scale = await _scale(db, user.organization_id)
    grade = _grade_for(percentage, scale)
    student_user = (
        await db.execute(select(User).where(User.id == profile.user_id))
    ).scalar_one_or_none()
    school_class = (
        await db.execute(select(SchoolClass).where(SchoolClass.id == profile.class_id))
    ).scalar_one_or_none() if profile.class_id else None
    org = (
        await db.execute(select(Organization).where(Organization.id == user.organization_id))
    ).scalar_one()
    return {
        "student": {
            "id": profile.id,
            "name": student_user.full_name if student_user else None,
            "roll_number": profile.roll_number,
            "admission_number": profile.admission_number,
            "date_of_birth": profile.dob,
            "class_name": f"{school_class.name} - {school_class.section}" if school_class else None,
        },
        "school": {"name": org.name, "address": org.address, "board": org.board_affiliation},
        "exam": {
            "id": exam.id,
            "name": exam.name,
            "type": exam.exam_type,
            "start_date": exam.start_date,
            "end_date": exam.end_date,
        },
        "subjects": subjects,
        "total_obtained": total_obtained,
        "total_max": total_max,
        "percentage": percentage,
        "grade": grade,
        "grade_scale": scale.name if scale else None,
        "result": "pass" if subjects and all(s["passed"] for s in subjects) else "fail",
        "position": await _class_position(db, exam.id, profile.class_id, profile.id, percentage),
        "attendance": await _attendance(db, profile.id, exam.start_date, exam.end_date),
    }


@router.get("/students/{student_id}")
async def report_card_terms(
    student_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The terms this student has a report card for, newest first."""
    profile = await _student(db, user, student_id)
    rows = await _exams_with_marks(db, user.organization_id, profile.id)
    seen = {}
    for _mark, _schedule, exam, _subject in rows:
        seen[exam.id] = {
            "exam_id": exam.id,
            "name": exam.name,
            "type": exam.exam_type,
            "start_date": exam.start_date,
            "end_date": exam.end_date,
        }
    terms = sorted(seen.values(), key=lambda e: (str(e["start_date"] or ""), e["exam_id"]), reverse=True)
    return {"student_id": profile.id, "terms": terms}


@router.get("/students/{student_id}/data")
async def report_card_data(
    student_id: int,
    exam_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Exactly what the PDF will say, so a screen can show it before printing."""
    profile = await _student(db, user, student_id)
    return await _card(db, user, profile, exam_id)


@router.get("/students/{student_id}/pdf")
async def report_card_pdf(
    student_id: int,
    exam_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The report card as a printable PDF."""
    profile = await _student(db, user, student_id)
    card = await _card(db, user, profile, exam_id)
    pdf = _render(card)
    name = (card["student"]["name"] or "student").replace(" ", "-").lower()
    filename = f"report-card-{name}-{card['exam']['id']}.pdf"
    return StreamingResponse(
        iter([pdf]),
        media_type="application/pdf",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


def _render(card: dict) -> bytes:
    """A one-page report card. Kept plain: what a school actually hands a parent."""
    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4
    from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
    from reportlab.lib.units import mm
    from reportlab.platypus import (
        Paragraph,
        SimpleDocTemplate,
        Spacer,
        Table,
        TableStyle,
    )

    buffer = io.BytesIO()
    document = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        leftMargin=18 * mm,
        rightMargin=18 * mm,
        topMargin=16 * mm,
        bottomMargin=16 * mm,
        title=f"Report card - {card['student']['name'] or ''}",
    )
    styles = getSampleStyleSheet()
    school_style = ParagraphStyle(
        "school", parent=styles["Title"], fontSize=15, spaceAfter=2
    )
    sub_style = ParagraphStyle(
        "sub", parent=styles["Normal"], fontSize=9, textColor=colors.grey, alignment=1
    )
    head_style = ParagraphStyle("head", parent=styles["Heading2"], fontSize=11, spaceBefore=8)

    story = [
        Paragraph(card["school"]["name"] or "School", school_style),
        Paragraph(card["school"]["address"] or "", sub_style),
        Spacer(1, 4),
        Paragraph("REPORT CARD", ParagraphStyle("rc", parent=styles["Heading2"], alignment=1)),
        Spacer(1, 6),
    ]

    student = card["student"]
    details = [
        ["Name", student["name"] or "", "Class", student["class_name"] or ""],
        ["Roll number", student["roll_number"] or "", "Admission number", student["admission_number"] or ""],
        ["Examination", card["exam"]["name"] or "",
         "Term", f"{card['exam']['start_date'] or ''} to {card['exam']['end_date'] or ''}"],
    ]
    table = Table(details, colWidths=[28 * mm, 62 * mm, 32 * mm, 48 * mm])
    table.setStyle(TableStyle([
        ("FONTSIZE", (0, 0), (-1, -1), 9),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
        ("TEXTCOLOR", (0, 0), (0, -1), colors.grey),
        ("TEXTCOLOR", (2, 0), (2, -1), colors.grey),
    ]))
    story.append(table)

    story.append(Paragraph("Subjects", head_style))
    subject_rows = [["Subject", "Marks", "Out of", "Pass mark", "Grade", "Result"]]
    for subject in card["subjects"]:
        subject_rows.append([
            subject["subject"],
            f"{subject['marks_obtained']:.0f}",
            f"{subject['max_marks']:.0f}",
            f"{subject['passing_marks']:.0f}",
            subject["grade_letter"] or "",
            "Pass" if subject["passed"] else "Fail",
        ])
    subject_rows.append([
        "Total", f"{card['total_obtained']:.0f}", f"{card['total_max']:.0f}", "", "", card["result"].title()
    ])
    marks_table = Table(subject_rows, colWidths=[62 * mm, 22 * mm, 22 * mm, 24 * mm, 20 * mm, 22 * mm])
    marks_table.setStyle(TableStyle([
        ("FONTSIZE", (0, 0), (-1, -1), 9),
        ("BACKGROUND", (0, 0), (-1, 0), colors.whitesmoke),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
        ("FONTNAME", (0, -1), (-1, -1), "Helvetica-Bold"),
        ("LINEBELOW", (0, 0), (-1, 0), 0.5, colors.grey),
        ("LINEABOVE", (0, -1), (-1, -1), 0.5, colors.grey),
        ("ALIGN", (1, 1), (-1, -1), "CENTER"),
        ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]))
    story.append(marks_table)

    story.append(Paragraph("Result", head_style))
    grade = card["grade"] or {}
    position = card["position"]
    attendance = card["attendance"]
    summary = [
        ["Percentage", f"{card['percentage']:.2f}%", "Grade", grade.get("grade") or "-"],
        ["Result", card["result"].title(), "Scale", card["grade_scale"] or "not set"],
        ["Position", f"{position['position']} of {position['of']}" if position else "-",
         "Attendance",
         f"{attendance['present']}/{attendance['days']} days ({attendance['percent']}%)" if attendance else "-"],
    ]
    summary_table = Table(summary, colWidths=[28 * mm, 62 * mm, 32 * mm, 48 * mm])
    summary_table.setStyle(TableStyle([
        ("FONTSIZE", (0, 0), (-1, -1), 9),
        ("TEXTCOLOR", (0, 0), (0, -1), colors.grey),
        ("TEXTCOLOR", (2, 0), (2, -1), colors.grey),
        ("TOPPADDING", (0, 0), (-1, -1), 3),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 3),
    ]))
    story.append(summary_table)

    if attendance is None:
        story.append(Spacer(1, 4))
        story.append(Paragraph(
            "No attendance was marked for the examination period.", sub_style))

    story.append(Spacer(1, 18))
    signatures = Table(
        [["____________________", "____________________", "____________________"],
         ["Class teacher", "Principal", "Parent"]],
        colWidths=[56 * mm, 56 * mm, 56 * mm],
    )
    signatures.setStyle(TableStyle([
        ("FONTSIZE", (0, 0), (-1, -1), 8),
        ("TEXTCOLOR", (0, 1), (-1, 1), colors.grey),
        ("ALIGN", (0, 0), (-1, -1), "CENTER"),
    ]))
    story.append(signatures)

    document.build(story)
    return buffer.getvalue()
