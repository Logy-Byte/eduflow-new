"""College wing: programmes (courses of study) and their semesters.

A school wing never touches this. A college enrols students into a programme and
a semester, which is why a class carries programme_id and semester_number.
"""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Campus, Programme, SchoolClass, User

router = APIRouter(prefix="/programmes", tags=["Programmes (College Wing)"])


class ProgrammeCreate(BaseModel):
    name: str = Field(min_length=1, max_length=150)
    code: Optional[str] = Field(default=None, max_length=30)
    degree_type: Optional[str] = Field(default=None, max_length=40)
    duration_semesters: int = Field(default=6, ge=1, le=16)
    campus_id: Optional[int] = None


class ProgrammeUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=1, max_length=150)
    code: Optional[str] = Field(default=None, max_length=30)
    degree_type: Optional[str] = Field(default=None, max_length=40)
    duration_semesters: Optional[int] = Field(default=None, ge=1, le=16)
    campus_id: Optional[int] = None
    is_active: Optional[bool] = None


def _row(p: Programme, class_count: int = 0) -> dict:
    return {
        "id": p.id,
        "name": p.name,
        "code": p.code,
        "degree_type": p.degree_type,
        "duration_semesters": p.duration_semesters,
        "campus_id": p.campus_id,
        "is_active": bool(p.is_active),
        "class_count": class_count,
    }


async def _get(db: AsyncSession, org_id: int, programme_id: int) -> Programme:
    row = (
        await db.execute(
            select(Programme).where(
                Programme.id == programme_id, Programme.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Programme not found")
    return row


@router.get("")
async def list_programmes(
    include_inactive: bool = False,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(Programme).where(Programme.organization_id == user.organization_id)
    if not include_inactive:
        query = query.where(Programme.is_active.is_(True))
    rows = (await db.execute(query.order_by(Programme.name))).scalars().all()
    counts = {}
    classes = (
        await db.execute(
            select(SchoolClass.programme_id).where(
                SchoolClass.organization_id == user.organization_id,
                SchoolClass.programme_id.isnot(None),
            )
        )
    ).scalars().all()
    for cid in classes:
        counts[cid] = counts.get(cid, 0) + 1
    return [_row(r, counts.get(r.id, 0)) for r in rows]


@router.post("")
async def create_programme(
    data: ProgrammeCreate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.campus_id is not None:
        campus = (
            await db.execute(
                select(Campus.id).where(
                    Campus.id == data.campus_id, Campus.organization_id == user.organization_id
                )
            )
        ).scalar_one_or_none()
        if campus is None:
            raise HTTPException(status_code=422, detail="campus_id does not exist in this institution")
    row = Programme(
        organization_id=user.organization_id,
        campus_id=data.campus_id,
        name=data.name.strip(),
        code=data.code,
        degree_type=data.degree_type,
        duration_semesters=data.duration_semesters,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _row(row)


@router.put("/{programme_id}")
async def update_programme(
    programme_id: int,
    data: ProgrammeUpdate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = await _get(db, user.organization_id, programme_id)
    for field, value in data.model_dump(exclude_unset=True).items():
        if value is not None:
            setattr(row, field, value)
    await db.commit()
    await db.refresh(row)
    return _row(row)


@router.get("/{programme_id}/semesters")
async def programme_semesters(
    programme_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The semesters a programme runs, with the class (cohort) attached to each, so a
    college can see which semesters are set up and which are missing."""
    row = await _get(db, user.organization_id, programme_id)
    classes = (
        await db.execute(
            select(SchoolClass).where(
                SchoolClass.organization_id == user.organization_id,
                SchoolClass.programme_id == row.id,
            )
        )
    ).scalars().all()
    by_sem = {}
    for c in classes:
        by_sem.setdefault(c.semester_number, []).append(
            {"class_id": c.id, "name": c.name, "section": c.section}
        )
    return [
        {
            "semester_number": n,
            "classes": by_sem.get(n, []),
            "is_set_up": bool(by_sem.get(n)),
        }
        for n in range(1, (row.duration_semesters or 0) + 1)
    ]
