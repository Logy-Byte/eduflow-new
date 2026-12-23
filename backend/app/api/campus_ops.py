"""Campus operations: discipline incidents, visitor passes, parent-teacher meetings
and feedback surveys.

These are the front-desk and pastoral records a school keeps outside the timetable:
what happened, who came to the gate, when a parent is meeting a teacher, and what
people told the school afterwards.
"""
from datetime import date, datetime, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import (
    DisciplineIncident,
    PTMSlot,
    SchoolClass,
    StudentProfile,
    Survey,
    SurveyResponse,
    User,
    VisitorPass,
)

router = APIRouter(prefix="/campus", tags=["Campus Operations"])


class IncidentCreate(BaseModel):
    student_id: int
    incident_date: Optional[date] = None
    category: Optional[str] = Field(default=None, max_length=60)
    severity: str = "minor"
    description: Optional[str] = Field(default=None, max_length=600)
    action_taken: Optional[str] = Field(default=None, max_length=300)


class IncidentUpdate(BaseModel):
    action_taken: Optional[str] = Field(default=None, max_length=300)
    status: Optional[str] = None


class VisitorCreate(BaseModel):
    visitor_name: str = Field(min_length=1, max_length=120)
    phone: Optional[str] = Field(default=None, max_length=40)
    purpose: Optional[str] = Field(default=None, max_length=200)
    host_name: Optional[str] = Field(default=None, max_length=120)
    badge_number: Optional[str] = Field(default=None, max_length=30)


class PTMCreate(BaseModel):
    teacher_user_id: int
    student_id: int
    meeting_date: date
    start_time: str = Field(min_length=4, max_length=10)
    end_time: str = Field(min_length=4, max_length=10)
    notes: Optional[str] = Field(default=None, max_length=300)


class PTMDecision(BaseModel):
    status: str


class SurveyCreate(BaseModel):
    title: str = Field(min_length=1, max_length=150)
    audience: str = "parents"
    questions: list = Field(default_factory=list)


class SurveyResponseIn(BaseModel):
    answers: dict


async def _student(db: AsyncSession, org_id: int, student_id: int) -> StudentProfile:
    row = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == student_id, StudentProfile.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Student not found")
    return row


async def _people_names(db: AsyncSession, org_id: int, student_ids: set) -> dict:
    """Student id to display name and class, in one query, so a list never shows bare ids."""
    ids = {sid for sid in student_ids if sid}
    if not ids:
        return {}
    rows = (
        await db.execute(
            select(StudentProfile.id, User.full_name, SchoolClass.name, SchoolClass.section)
            .join(User, User.id == StudentProfile.user_id)
            .outerjoin(SchoolClass, SchoolClass.id == StudentProfile.class_id)
            .where(
                StudentProfile.organization_id == org_id,
                StudentProfile.id.in_(ids),
            )
        )
    ).all()
    return {
        sid: {
            "full_name": full_name,
            "class_name": f"{class_name} - {section}" if class_name else None,
        }
        for sid, full_name, class_name, section in rows
    }


@router.post("/incidents")
async def create_incident(
    data: IncidentCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.severity not in ("minor", "moderate", "serious"):
        raise HTTPException(status_code=422, detail="severity must be minor, moderate or serious")
    await _student(db, user.organization_id, data.student_id)
    row = DisciplineIncident(
        organization_id=user.organization_id,
        student_id=data.student_id,
        incident_date=data.incident_date or date.today(),
        category=data.category,
        severity=data.severity,
        description=data.description,
        action_taken=data.action_taken,
        reported_by=user.id,
        status="open",
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "student_id": row.student_id,
        "incident_date": row.incident_date,
        "severity": row.severity,
        "category": row.category,
        "status": row.status,
    }


@router.get("/incidents")
async def list_incidents(
    student_id: Optional[int] = None,
    status: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    from app.api.deps import has_any_permission, own_student_ids

    query = select(DisciplineIncident).where(
        DisciplineIncident.organization_id == user.organization_id
    )
    if student_id:
        query = query.where(DisciplineIncident.student_id == student_id)
    if status:
        query = query.where(DisciplineIncident.status == status)
    if not has_any_permission(user, "students.manage", "students.view"):
        own = await own_student_ids(db, user)
        query = query.where(DisciplineIncident.student_id.in_(own or {-1}))
    rows = (
        await db.execute(query.order_by(DisciplineIncident.incident_date.desc()))
    ).scalars().all()
    names = await _people_names(db, user.organization_id, {r.student_id for r in rows})
    return [
        {
            "id": r.id,
            "student_id": r.student_id,
            "student_name": names.get(r.student_id, {}).get("full_name"),
            "class_name": names.get(r.student_id, {}).get("class_name"),
            "incident_date": r.incident_date,
            "category": r.category,
            "severity": r.severity,
            "description": r.description,
            "action_taken": r.action_taken,
            "status": r.status,
        }
        for r in rows
    ]


@router.put("/incidents/{incident_id}")
async def close_incident(
    incident_id: int,
    data: IncidentUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(DisciplineIncident).where(
                DisciplineIncident.id == incident_id,
                DisciplineIncident.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Incident not found")
    if data.status is not None:
        if data.status not in ("open", "closed"):
            raise HTTPException(status_code=422, detail="status must be open or closed")
        row.status = data.status
    if data.action_taken is not None:
        row.action_taken = data.action_taken
    await db.commit()
    return {"id": row.id, "status": row.status, "action_taken": row.action_taken}


@router.post("/visitors")
async def check_in_visitor(
    data: VisitorCreate,
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    """Log a visitor at the gate. Open visits are the ones still inside the campus."""
    row = VisitorPass(
        organization_id=user.organization_id,
        visitor_name=data.visitor_name.strip(),
        phone=data.phone,
        purpose=data.purpose,
        host_name=data.host_name,
        badge_number=data.badge_number,
        check_in=datetime.now(timezone.utc),
        status="in",
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "visitor_name": row.visitor_name, "status": row.status,
            "check_in": row.check_in}


@router.post("/visitors/{pass_id}/check-out")
async def check_out_visitor(
    pass_id: int,
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(VisitorPass).where(
                VisitorPass.id == pass_id, VisitorPass.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Visitor pass not found")
    if row.status == "out":
        return {"id": row.id, "status": row.status, "already_out": True}
    row.check_out = datetime.now(timezone.utc)
    row.status = "out"
    await db.commit()
    return {"id": row.id, "status": row.status, "check_out": row.check_out}


@router.get("/visitors")
async def list_visitors(
    status: Optional[str] = None,
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    query = select(VisitorPass).where(VisitorPass.organization_id == user.organization_id)
    if status:
        query = query.where(VisitorPass.status == status)
    rows = (
        await db.execute(query.order_by(VisitorPass.check_in.desc()).limit(200))
    ).scalars().all()
    return [
        {
            "id": r.id,
            "visitor_name": r.visitor_name,
            "phone": r.phone,
            "purpose": r.purpose,
            "host_name": r.host_name,
            "badge_number": r.badge_number,
            "check_in": r.check_in,
            "check_out": r.check_out,
            "status": r.status,
        }
        for r in rows
    ]


@router.post("/ptm/slots")
async def create_ptm_slot(
    data: PTMCreate,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Ask for a parent-teacher slot. Two live slots cannot sit on the same teacher at
    the same time, so the calendar does not double-book a teacher."""
    if data.end_time <= data.start_time:
        raise HTTPException(status_code=422, detail="The end time must be after the start time")
    await _student(db, user.organization_id, data.student_id)
    teacher = (
        await db.execute(
            select(User.id).where(
                User.id == data.teacher_user_id, User.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if teacher is None:
        raise HTTPException(status_code=404, detail="Teacher not found")
    clash = (
        await db.execute(
            select(PTMSlot).where(
                PTMSlot.organization_id == user.organization_id,
                PTMSlot.teacher_user_id == data.teacher_user_id,
                PTMSlot.meeting_date == data.meeting_date,
                PTMSlot.status.in_(("requested", "confirmed")),
                PTMSlot.start_time < data.end_time,
                PTMSlot.end_time > data.start_time,
            )
        )
    ).scalar_one_or_none()
    if clash:
        raise HTTPException(
            status_code=409,
            detail=f"That teacher already has a meeting from {clash.start_time} to {clash.end_time}",
        )
    row = PTMSlot(
        organization_id=user.organization_id,
        teacher_user_id=data.teacher_user_id,
        student_id=data.student_id,
        meeting_date=data.meeting_date,
        start_time=data.start_time,
        end_time=data.end_time,
        status="requested",
        notes=data.notes,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "teacher_user_id": row.teacher_user_id, "student_id": row.student_id,
            "meeting_date": row.meeting_date, "start_time": row.start_time,
            "end_time": row.end_time, "status": row.status}


@router.put("/ptm/slots/{slot_id}")
async def decide_ptm_slot(
    slot_id: int,
    data: PTMDecision,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if data.status not in ("confirmed", "completed", "cancelled"):
        raise HTTPException(status_code=422, detail="status must be confirmed, completed or cancelled")
    row = (
        await db.execute(
            select(PTMSlot).where(
                PTMSlot.id == slot_id, PTMSlot.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Slot not found")
    if row.teacher_user_id != user.id and not has_manage(user):
        raise HTTPException(status_code=403, detail="Only the teacher or the office can change this slot")
    row.status = data.status
    await db.commit()
    return {"id": row.id, "status": row.status}


def has_manage(user: User) -> bool:
    from app.api.deps import has_any_permission

    return has_any_permission(user, "students.manage")


@router.get("/ptm/slots")
async def list_ptm_slots(
    teacher_user_id: Optional[int] = None,
    student_id: Optional[int] = None,
    meeting_date: Optional[date] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(PTMSlot).where(PTMSlot.organization_id == user.organization_id)
    if teacher_user_id:
        query = query.where(PTMSlot.teacher_user_id == teacher_user_id)
    if student_id:
        query = query.where(PTMSlot.student_id == student_id)
    if meeting_date:
        query = query.where(PTMSlot.meeting_date == meeting_date)
    rows = (
        await db.execute(query.order_by(PTMSlot.meeting_date, PTMSlot.start_time))
    ).scalars().all()
    names = await _people_names(db, user.organization_id, {r.student_id for r in rows})
    teachers = {
        uid: name
        for uid, name in (
            await db.execute(
                select(User.id, User.full_name).where(
                    User.organization_id == user.organization_id,
                    User.id.in_({r.teacher_user_id for r in rows} or {-1}),
                )
            )
        ).all()
    } if rows else {}
    return [
        {
            "id": r.id,
            "teacher_user_id": r.teacher_user_id,
            "teacher_name": teachers.get(r.teacher_user_id),
            "student_id": r.student_id,
            "student_name": names.get(r.student_id, {}).get("full_name"),
            "class_name": names.get(r.student_id, {}).get("class_name"),
            "meeting_date": r.meeting_date,
            "start_time": r.start_time,
            "end_time": r.end_time,
            "status": r.status,
            "notes": r.notes,
        }
        for r in rows
    ]


@router.post("/surveys")
async def create_survey(
    data: SurveyCreate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.audience not in ("parents", "students", "staff"):
        raise HTTPException(status_code=422, detail="audience must be parents, students or staff")
    if not data.questions:
        raise HTTPException(status_code=422, detail="Add at least one question")
    row = Survey(
        organization_id=user.organization_id,
        title=data.title.strip(),
        audience=data.audience,
        questions=data.questions,
        is_open=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "title": row.title, "audience": row.audience,
            "question_count": len(row.questions or [])}


@router.get("/surveys")
async def list_surveys(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rows = (
        await db.execute(
            select(Survey).where(Survey.organization_id == user.organization_id)
        )
    ).scalars().all()
    counts = dict(
        (
            await db.execute(
                select(SurveyResponse.survey_id, func.count(SurveyResponse.id))
                .where(SurveyResponse.organization_id == user.organization_id)
                .group_by(SurveyResponse.survey_id)
            )
        ).all()
    )
    return [
        {
            "id": s.id,
            "title": s.title,
            "audience": s.audience,
            "is_open": bool(s.is_open),
            "question_count": len(s.questions or []),
            "response_count": counts.get(s.id, 0),
        }
        for s in rows
    ]


@router.post("/surveys/{survey_id}/responses")
async def answer_survey(
    survey_id: int,
    data: SurveyResponseIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    survey = (
        await db.execute(
            select(Survey).where(
                Survey.id == survey_id, Survey.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not survey:
        raise HTTPException(status_code=404, detail="Survey not found")
    if not survey.is_open:
        raise HTTPException(status_code=409, detail="This survey is closed")
    existing = (
        await db.execute(
            select(SurveyResponse).where(
                SurveyResponse.survey_id == survey.id,
                SurveyResponse.respondent_user_id == user.id,
            )
        )
    ).scalar_one_or_none()
    if existing:
        existing.answers = data.answers
        await db.commit()
        return {"survey_id": survey.id, "updated": True}
    db.add(
        SurveyResponse(
            organization_id=user.organization_id,
            survey_id=survey.id,
            respondent_user_id=user.id,
            answers=data.answers,
        )
    )
    await db.commit()
    return {"survey_id": survey.id, "updated": False}


@router.get("/surveys/{survey_id}/summary")
async def survey_summary(
    survey_id: int,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    survey = (
        await db.execute(
            select(Survey).where(
                Survey.id == survey_id, Survey.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not survey:
        raise HTTPException(status_code=404, detail="Survey not found")
    rows = (
        await db.execute(
            select(SurveyResponse).where(SurveyResponse.survey_id == survey.id)
        )
    ).scalars().all()
    tally = {}
    for r in rows:
        for key, value in (r.answers or {}).items():
            tally.setdefault(str(key), {})
            tally[str(key)][str(value)] = tally[str(key)].get(str(value), 0) + 1
    return {
        "survey_id": survey.id,
        "title": survey.title,
        "questions": survey.questions or [],
        "response_count": len(rows),
        "tally": tally,
    }
