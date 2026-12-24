"""Guardians: father, mother and guardian, each with their own phone and email.

One parent name on the student record is the most commonly wrong data in an Indian
school file: two parents, a guardian, and siblings who share the same adults. This
keeps each adult as their own record, linked to every child they are responsible
for, so changing a phone number once changes it for both children and for every
message the school sends.
"""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import (
    get_current_user,
    has_any_permission,
    own_student_ids,
    record_activity,
    require_permission,
)
from app.core.db import get_db
from app.models import Guardian, SchoolClass, StudentGuardian, StudentProfile, User

router = APIRouter(prefix="/guardians", tags=["Guardians"])

RELATIONS = ("father", "mother", "guardian", "other")


class GuardianIn(BaseModel):
    full_name: str = Field(min_length=2, max_length=120)
    relation: str = "guardian"
    phone: str = Field(min_length=6, max_length=40)
    email: Optional[EmailStr] = None
    occupation: Optional[str] = Field(default=None, max_length=120)
    address: Optional[str] = Field(default=None, max_length=400)
    is_primary: bool = False


class GuardianPatch(BaseModel):
    full_name: Optional[str] = Field(default=None, max_length=120)
    relation: Optional[str] = None
    phone: Optional[str] = Field(default=None, max_length=40)
    email: Optional[EmailStr] = None
    occupation: Optional[str] = Field(default=None, max_length=120)
    address: Optional[str] = Field(default=None, max_length=400)


def _guardian_out(row: Guardian, siblings: Optional[list] = None) -> dict:
    return {
        "id": row.id,
        "full_name": row.full_name,
        "relation": row.relation,
        "phone": row.phone,
        "email": row.email,
        "occupation": row.occupation,
        "address": row.address,
        "siblings": siblings or [],
    }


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
    if not has_any_permission(user, "students.view", "students.manage"):
        if student_id not in await own_student_ids(db, user):
            raise HTTPException(status_code=404, detail="Student not found")
    return profile


async def _children_of(db: AsyncSession, guardian_id: int) -> list:
    rows = (
        await db.execute(
            select(StudentProfile.id, User.full_name, SchoolClass.name, SchoolClass.section)
            .join(StudentGuardian, StudentGuardian.student_id == StudentProfile.id)
            .join(User, User.id == StudentProfile.user_id)
            .outerjoin(SchoolClass, SchoolClass.id == StudentProfile.class_id)
            .where(StudentGuardian.guardian_id == guardian_id)
            .order_by(User.full_name)
        )
    ).all()
    return [
        {
            "student_id": sid,
            "name": name,
            "class_name": f"{class_name} - {section}" if class_name else None,
        }
        for sid, name, class_name, section in rows
    ]


@router.get("")
async def search_guardians(
    search: Optional[str] = None,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Adults already on file, so a sibling is linked rather than typed again."""
    query = select(Guardian).where(Guardian.organization_id == user.organization_id)
    if search:
        term = f"%{search.strip().lower()}%"
        query = query.where(
            func.lower(Guardian.full_name).like(term)
            | func.lower(Guardian.phone).like(term)
        )
    rows = (await db.execute(query.order_by(Guardian.full_name).limit(50))).scalars().all()
    out = []
    for row in rows:
        entry = _guardian_out(row, await _children_of(db, row.id))
        out.append(entry)
    return out


@router.get("/students/{student_id}")
async def guardians_for_student(
    student_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Every adult responsible for this student, with the other children they cover."""
    profile = await _student(db, user, student_id)
    rows = (
        await db.execute(
            select(Guardian, StudentGuardian.is_primary)
            .join(StudentGuardian, StudentGuardian.guardian_id == Guardian.id)
            .where(
                StudentGuardian.student_id == profile.id,
                Guardian.organization_id == user.organization_id,
            )
            .order_by(StudentGuardian.is_primary.desc(), Guardian.relation)
        )
    ).all()
    out = []
    for guardian, is_primary in rows:
        siblings = [
            child for child in await _children_of(db, guardian.id)
            if child["student_id"] != profile.id
        ]
        entry = _guardian_out(guardian, siblings)
        entry["is_primary"] = bool(is_primary)
        out.append(entry)
    return {"student_id": profile.id, "guardians": out}


@router.post("/students/{student_id}")
async def add_guardian(
    student_id: int,
    data: GuardianIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Adds an adult and links them to this student."""
    profile = await _student(db, user, student_id)
    if data.relation not in RELATIONS:
        raise HTTPException(status_code=422, detail="relation must be one of " + ", ".join(RELATIONS))
    row = Guardian(
        organization_id=user.organization_id,
        full_name=data.full_name.strip(),
        relation=data.relation,
        phone=data.phone.strip(),
        email=str(data.email) if data.email else None,
        occupation=data.occupation,
        address=data.address,
    )
    db.add(row)
    await db.flush()
    if data.is_primary:
        # Only one primary contact per student.
        for link in (
            await db.execute(
                select(StudentGuardian).where(StudentGuardian.student_id == profile.id)
            )
        ).scalars().all():
            link.is_primary = False
    db.add(StudentGuardian(
        organization_id=user.organization_id,
        student_id=profile.id,
        guardian_id=row.id,
        is_primary=data.is_primary,
    ))
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "students.guardian_added",
        entity_type="student", entity_id=profile.id,
        details={"relation": row.relation},
    )
    await db.commit()
    return _guardian_out(row)


@router.post("/{guardian_id}/students/{student_id}")
async def link_guardian(
    guardian_id: int,
    student_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Links an existing adult to another child, which is what makes siblings work."""
    profile = await _student(db, user, student_id)
    guardian = (
        await db.execute(
            select(Guardian).where(
                Guardian.id == guardian_id, Guardian.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not guardian:
        raise HTTPException(status_code=404, detail="Guardian not found")
    existing = (
        await db.execute(
            select(StudentGuardian).where(
                StudentGuardian.guardian_id == guardian_id,
                StudentGuardian.student_id == profile.id,
            )
        )
    ).scalar_one_or_none()
    if existing:
        raise HTTPException(status_code=409, detail="That guardian is already linked to this student")
    db.add(StudentGuardian(
        organization_id=user.organization_id,
        student_id=profile.id,
        guardian_id=guardian_id,
        is_primary=False,
    ))
    await db.commit()
    return _guardian_out(guardian, await _children_of(db, guardian_id))


@router.patch("/{guardian_id}")
async def edit_guardian(
    guardian_id: int,
    data: GuardianPatch,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(Guardian).where(
                Guardian.id == guardian_id, Guardian.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Guardian not found")
    if data.relation is not None and data.relation not in RELATIONS:
        raise HTTPException(status_code=422, detail="relation must be one of " + ", ".join(RELATIONS))
    for field, value in data.model_dump(exclude_unset=True).items():
        if field == "email" and value is not None:
            value = str(value)
        setattr(row, field, value)
    await db.commit()
    await db.refresh(row)
    return _guardian_out(row, await _children_of(db, row.id))


@router.get("/{guardian_id}/students")
async def children_of_guardian(
    guardian_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Every child this adult is responsible for, which is how siblings are found."""
    if not has_any_permission(user, "students.view", "students.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot read guardians")
    row = (
        await db.execute(
            select(Guardian).where(
                Guardian.id == guardian_id, Guardian.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Guardian not found")
    return {"guardian": _guardian_out(row), "students": await _children_of(db, guardian_id)}


@router.delete("/students/{student_id}/{guardian_id}")
async def unlink_guardian(
    student_id: int,
    guardian_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    profile = await _student(db, user, student_id)
    link = (
        await db.execute(
            select(StudentGuardian).where(
                StudentGuardian.student_id == profile.id,
                StudentGuardian.guardian_id == guardian_id,
                StudentGuardian.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not link:
        raise HTTPException(status_code=404, detail="That guardian is not linked to this student")
    await db.delete(link)
    await db.commit()
    remaining = (
        await db.execute(
            select(func.count(StudentGuardian.id)).where(
                StudentGuardian.guardian_id == guardian_id
            )
        )
    ).scalar() or 0
    return {"unlinked": True, "guardian_still_has_students": remaining > 0}
