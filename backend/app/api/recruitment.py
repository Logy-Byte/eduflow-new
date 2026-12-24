"""Recruitment and onboarding: a vacancy, the people who apply, and the hire.

A school advertises a post, collects applicants, moves them along a short list, and
hires one. Hiring is deliberately conservative: it creates a staff account that is
**inactive** with a random password nobody knows, so a hire cannot sign in until the
office activates them and sets their own password. Joining paperwork then lives in
staff documents, which already exists.
"""
import secrets
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import record_activity, require_permission
from app.core.db import get_db
from app.models import Applicant, Department, Role, TeacherProfile, User, Vacancy

router = APIRouter(prefix="/recruitment", tags=["Recruitment and onboarding"])

STATUSES = ("applied", "shortlisted", "interviewed", "offered", "hired", "rejected")
VACANCY_STATES = ("open", "closed", "on_hold")


class VacancyIn(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    department_id: Optional[int] = None
    subjects: Optional[str] = Field(default=None, max_length=200)
    qualification: Optional[str] = Field(default=None, max_length=150)
    positions: int = Field(default=1, ge=1, le=100)
    description: Optional[str] = Field(default=None, max_length=1000)
    opens_on: Optional[date] = None
    closes_on: Optional[date] = None


class VacancyPatch(BaseModel):
    title: Optional[str] = Field(default=None, max_length=120)
    status: Optional[str] = None
    positions: Optional[int] = Field(default=None, ge=1, le=100)
    closes_on: Optional[date] = None


class ApplicantIn(BaseModel):
    vacancy_id: int
    full_name: str = Field(min_length=2, max_length=120)
    phone: str = Field(min_length=6, max_length=40)
    email: Optional[EmailStr] = None
    qualification: Optional[str] = Field(default=None, max_length=150)
    experience_years: Optional[float] = Field(default=None, ge=0, le=60)
    notes: Optional[str] = Field(default=None, max_length=600)


class ApplicantPatch(BaseModel):
    status: Optional[str] = None
    notes: Optional[str] = Field(default=None, max_length=600)


class HireIn(BaseModel):
    designation: Optional[str] = Field(default=None, max_length=80)
    employee_code: Optional[str] = Field(default=None, max_length=40)
    joining_date: Optional[date] = None


def _vacancy_out(row: Vacancy, applicants: int = 0) -> dict:
    return {
        "id": row.id,
        "title": row.title,
        "department_id": row.department_id,
        "subjects": row.subjects,
        "qualification": row.qualification,
        "positions": row.positions,
        "description": row.description,
        "opens_on": row.opens_on,
        "closes_on": row.closes_on,
        "status": row.status,
        "applicants": applicants,
        "created_at": row.created_at,
    }


def _applicant_out(row: Applicant, vacancy_title: Optional[str] = None) -> dict:
    return {
        "id": row.id,
        "vacancy_id": row.vacancy_id,
        "vacancy_title": vacancy_title,
        "full_name": row.full_name,
        "phone": row.phone,
        "email": row.email,
        "qualification": row.qualification,
        "experience_years": row.experience_years,
        "status": row.status,
        "notes": row.notes,
        "hired_user_id": row.hired_user_id,
        "created_at": row.created_at,
    }


@router.get("/vacancies")
async def list_vacancies(
    status: Optional[str] = None,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    query = select(Vacancy).where(Vacancy.organization_id == user.organization_id)
    if status:
        if status not in VACANCY_STATES:
            raise HTTPException(status_code=422, detail="status must be one of " + ", ".join(VACANCY_STATES))
        query = query.where(Vacancy.status == status)
    rows = (await db.execute(query.order_by(Vacancy.created_at.desc()))).scalars().all()
    counts = dict(
        (
            await db.execute(
                select(Applicant.vacancy_id, func.count(Applicant.id))
                .where(Applicant.organization_id == user.organization_id)
                .group_by(Applicant.vacancy_id)
            )
        ).all()
    )
    return [_vacancy_out(row, counts.get(row.id, 0)) for row in rows]


@router.post("/vacancies")
async def create_vacancy(
    data: VacancyIn,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.opens_on and data.closes_on and data.closes_on < data.opens_on:
        raise HTTPException(status_code=422, detail="The closing date is before the opening date")
    if data.department_id is not None:
        known = (
            await db.execute(
                select(Department.id).where(
                    Department.id == data.department_id,
                    Department.organization_id == user.organization_id,
                )
            )
        ).scalar_one_or_none()
        if known is None:
            raise HTTPException(status_code=404, detail="Department not found")
    row = Vacancy(
        organization_id=user.organization_id,
        title=data.title.strip(),
        department_id=data.department_id,
        subjects=data.subjects,
        qualification=data.qualification,
        positions=data.positions,
        description=data.description,
        opens_on=data.opens_on or date.today(),
        closes_on=data.closes_on,
        status="open",
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "staff.vacancy_opened",
        entity_type="vacancy", entity_id=row.id, details={"title": row.title},
    )
    await db.commit()
    return _vacancy_out(row)


@router.patch("/vacancies/{vacancy_id}")
async def update_vacancy(
    vacancy_id: int,
    data: VacancyPatch,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(Vacancy).where(
                Vacancy.id == vacancy_id, Vacancy.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Vacancy not found")
    if data.status is not None:
        if data.status not in VACANCY_STATES:
            raise HTTPException(
                status_code=422, detail="status must be one of " + ", ".join(VACANCY_STATES))
        row.status = data.status
    for field in ("title", "positions", "closes_on"):
        value = getattr(data, field)
        if value is not None:
            setattr(row, field, value)
    await db.commit()
    await db.refresh(row)
    return _vacancy_out(row)


@router.get("/applicants")
async def list_applicants(
    vacancy_id: Optional[int] = None,
    status: Optional[str] = None,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    query = select(Applicant).where(Applicant.organization_id == user.organization_id)
    if vacancy_id:
        query = query.where(Applicant.vacancy_id == vacancy_id)
    if status:
        if status not in STATUSES:
            raise HTTPException(status_code=422, detail="status must be one of " + ", ".join(STATUSES))
        query = query.where(Applicant.status == status)
    rows = (await db.execute(query.order_by(Applicant.created_at.desc()))).scalars().all()
    titles = {}
    if rows:
        vacancies = (
            await db.execute(
                select(Vacancy.id, Vacancy.title).where(
                    Vacancy.organization_id == user.organization_id,
                    Vacancy.id.in_({row.vacancy_id for row in rows}),
                )
            )
        ).all()
        titles = {vid: title for vid, title in vacancies}
    return [_applicant_out(row, titles.get(row.vacancy_id)) for row in rows]


@router.post("/applicants")
async def add_applicant(
    data: ApplicantIn,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    vacancy = (
        await db.execute(
            select(Vacancy).where(
                Vacancy.id == data.vacancy_id,
                Vacancy.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not vacancy:
        raise HTTPException(status_code=404, detail="Vacancy not found")
    if vacancy.status != "open":
        raise HTTPException(
            status_code=409, detail=f"That vacancy is {vacancy.status}, so it takes no new applicants")
    row = Applicant(
        organization_id=user.organization_id,
        vacancy_id=data.vacancy_id,
        full_name=data.full_name.strip(),
        phone=data.phone.strip(),
        email=str(data.email) if data.email else None,
        qualification=data.qualification,
        experience_years=data.experience_years,
        status="applied",
        notes=data.notes,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _applicant_out(row, vacancy.title)


@router.patch("/applicants/{applicant_id}")
async def update_applicant(
    applicant_id: int,
    data: ApplicantPatch,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(Applicant).where(
                Applicant.id == applicant_id,
                Applicant.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Applicant not found")
    if data.status is not None:
        if data.status not in STATUSES:
            raise HTTPException(status_code=422, detail="status must be one of " + ", ".join(STATUSES))
        if data.status == "hired" and row.hired_user_id is None:
            raise HTTPException(
                status_code=422,
                detail="Use the hire action to hire someone: it creates their staff account",
            )
        row.status = data.status
    if data.notes is not None:
        row.notes = data.notes
    await db.commit()
    await db.refresh(row)
    return _applicant_out(row)


@router.post("/applicants/{applicant_id}/hire")
async def hire_applicant(
    applicant_id: int,
    data: HireIn,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Creates the staff account for a hired applicant.

    The account is created **inactive** with a random password nobody is told, so
    hiring someone never gives them a way to sign in. The office activates the
    account and sets the password when the person actually joins.
    """
    row = (
        await db.execute(
            select(Applicant).where(
                Applicant.id == applicant_id,
                Applicant.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Applicant not found")
    if row.hired_user_id:
        raise HTTPException(status_code=409, detail="That applicant has already been hired")
    email = (row.email or "").strip().lower()
    if not email:
        raise HTTPException(
            status_code=422, detail="An applicant needs an email address before they can be hired")
    taken = (
        await db.execute(
            select(User.id).where(
                User.organization_id == user.organization_id, func.lower(User.email) == email
            )
        )
    ).scalar_one_or_none()
    if taken:
        raise HTTPException(
            status_code=409, detail="Someone at this school already uses that email address")

    role = (
        await db.execute(
            select(Role).where(
                Role.organization_id == user.organization_id, Role.key == "teacher"
            )
        )
    ).scalars().first()
    from app.core.security import get_password_hash

    vacancy = (
        await db.execute(select(Vacancy).where(Vacancy.id == row.vacancy_id))
    ).scalar_one_or_none()
    person = User(
        organization_id=user.organization_id,
        role_id=role.id if role else None,
        email=email,
        hashed_password=get_password_hash(secrets.token_urlsafe(32)),
        full_name=row.full_name,
        phone=row.phone,
        user_type="teacher",
        is_active=False,
    )
    db.add(person)
    await db.flush()
    db.add(TeacherProfile(
        user_id=person.id,
        organization_id=user.organization_id,
        employee_code=data.employee_code,
        qualification=row.qualification,
        designation=data.designation or (vacancy.title if vacancy else "Teacher"),
        employment_type="permanent",
        joining_date=data.joining_date or date.today(),
    ))
    row.status = "hired"
    row.hired_user_id = person.id
    await db.commit()
    await record_activity(
        db, user.organization_id, user.id, "staff.applicant_hired",
        entity_type="applicant", entity_id=row.id,
        details={"user_id": person.id, "name": row.full_name},
    )
    await db.commit()
    return {
        "applicant_id": row.id,
        "user_id": person.id,
        "status": row.status,
        "account_active": False,
        "next_step": (
            "The staff account exists but cannot sign in yet. Activate it and set a "
            "password when the person joins, then record their documents under Staff documents."
        ),
    }
