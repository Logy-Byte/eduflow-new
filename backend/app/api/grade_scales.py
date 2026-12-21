"""Grade scales a school sets itself: bands, grade points and the pass mark, per board."""
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import GradeScale, User

router = APIRouter(prefix="/grade-scales", tags=["Grade scales"])


class Band(BaseModel):
    min_percent: float = Field(ge=0, le=100)
    max_percent: float = Field(ge=0, le=100)
    grade: str = Field(min_length=1, max_length=10)
    points: Optional[float] = None


class ScaleIn(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    board: Optional[str] = Field(default=None, max_length=60)
    pass_percent: float = Field(default=35, ge=0, le=100)
    bands: List[Band] = Field(min_length=1)
    is_default: bool = False


def _validate(bands: List[Band]) -> List[dict]:
    ordered = sorted(bands, key=lambda b: b.min_percent)
    for band in ordered:
        if band.max_percent < band.min_percent:
            raise HTTPException(
                status_code=422,
                detail=f"Band {band.grade} ends before it starts ({band.min_percent} to {band.max_percent})",
            )
    for lower, upper in zip(ordered, ordered[1:]):
        if upper.min_percent <= lower.max_percent:
            raise HTTPException(
                status_code=422,
                detail=f"Bands {lower.grade} and {upper.grade} overlap at {upper.min_percent}%",
            )
    return [
        {"min_percent": b.min_percent, "max_percent": b.max_percent,
         "grade": b.grade, "points": b.points}
        for b in ordered
    ]


def _out(row: GradeScale) -> dict:
    return {
        "id": row.id,
        "name": row.name,
        "board": row.board,
        "pass_percent": row.pass_percent,
        "bands": row.bands or [],
        "is_default": bool(row.is_default),
    }


def grade_for(percentage: float, scale: GradeScale) -> dict:
    """The band a percentage falls in, and whether it passes on this scale."""
    percentage = round(float(percentage or 0), 2)
    for band in scale.bands or []:
        if band["min_percent"] <= percentage <= band["max_percent"]:
            return {
                "percentage": percentage,
                "grade": band["grade"],
                "points": band.get("points"),
                "passed": percentage >= float(scale.pass_percent or 0),
                "scale": scale.name,
            }
    return {
        "percentage": percentage,
        "grade": None,
        "points": None,
        "passed": percentage >= float(scale.pass_percent or 0),
        "scale": scale.name,
        "note": "No band on this scale covers that percentage",
    }


@router.get("")
async def list_scales(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rows = (
        await db.execute(
            select(GradeScale)
            .where(GradeScale.organization_id == user.organization_id)
            .order_by(GradeScale.name)
        )
    ).scalars().all()
    return [_out(r) for r in rows]


@router.post("")
async def create_scale(
    data: ScaleIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "exams.manage", "settings.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot set grade scales")
    bands = _validate(data.bands)
    row = GradeScale(
        organization_id=user.organization_id,
        name=data.name.strip(),
        board=data.board,
        pass_percent=data.pass_percent,
        bands=bands,
        is_default=data.is_default,
    )
    if data.is_default:
        for other in (
            await db.execute(
                select(GradeScale).where(GradeScale.organization_id == user.organization_id)
            )
        ).scalars().all():
            other.is_default = False
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "exams.grade_scale_created",
        entity_type="grade_scale", entity_id=row.id,
        details={"name": row.name, "bands": len(bands)},
    )
    await db.commit()
    return _out(row)


@router.put("/{scale_id}")
async def update_scale(
    scale_id: int,
    data: ScaleIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "exams.manage", "settings.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot set grade scales")
    row = await _load(db, scale_id, user)
    bands = _validate(data.bands)
    row.name = data.name.strip()
    row.board = data.board
    row.pass_percent = data.pass_percent
    row.bands = bands
    if data.is_default:
        for other in (
            await db.execute(
                select(GradeScale).where(GradeScale.organization_id == user.organization_id)
            )
        ).scalars().all():
            other.is_default = other.id == row.id
        row.is_default = True
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.delete("/{scale_id}")
async def delete_scale(
    scale_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "exams.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot set grade scales")
    row = await _load(db, scale_id, user)
    name = row.name
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id, "exams.grade_scale_deleted",
        entity_type="grade_scale", entity_id=scale_id, details={"name": name},
    )
    await db.commit()
    return {"id": scale_id, "deleted": True}


@router.get("/default/grade")
async def grade_on_default(
    percentage: float,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The same lookup on the school's default scale, which is what a result screen shows
    when nobody picked one."""
    row = (
        await db.execute(
            select(GradeScale).where(
                GradeScale.organization_id == user.organization_id,
                GradeScale.is_default.is_(True),
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="This school has no default grade scale")
    return grade_for(percentage, row)


@router.get("/{scale_id}/grade")
async def grade_lookup(
    scale_id: int,
    percentage: float,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """What this scale makes of a percentage: the grade, the points and whether it passes."""
    row = await _load(db, scale_id, user)
    return grade_for(percentage, row)


async def _load(db: AsyncSession, scale_id: int, user: User) -> GradeScale:
    row = (
        await db.execute(
            select(GradeScale).where(
                GradeScale.id == scale_id,
                GradeScale.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Grade scale not found")
    return row
