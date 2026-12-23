"""Awards and matches: what students won, and how the school's teams did."""
from datetime import date
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, own_student_ids, record_activity
from app.core.db import get_db
from app.models import SchoolClass, SportsMatch, StudentAward, StudentProfile, User

router = APIRouter(prefix="/achievements", tags=["Awards and matches"])

CATEGORIES = ("academic", "sports", "cultural", "service", "other")
LEVELS = ("school", "inter_school", "district", "state", "national", "international")
RESULTS = ("won", "lost", "drawn", "cancelled")


class AwardIn(BaseModel):
    student_id: int
    title: str = Field(min_length=1, max_length=150)
    category: str = "other"
    level: str = "school"
    awarded_on: Optional[date] = None
    description: Optional[str] = Field(default=None, max_length=500)


class MatchIn(BaseModel):
    sport: str = Field(min_length=1, max_length=60)
    team: Optional[str] = Field(default=None, max_length=80)
    opponent: str = Field(min_length=1, max_length=120)
    played_on: Optional[date] = None
    venue: Optional[str] = Field(default=None, max_length=120)
    result: str = "won"
    score_for: Optional[int] = Field(default=None, ge=0)
    score_against: Optional[int] = Field(default=None, ge=0)
    notes: Optional[str] = Field(default=None, max_length=500)


class SquadIn(BaseModel):
    student_ids: List[int] = Field(default_factory=list)


def _award_out(row: StudentAward) -> dict:
    return {
        "id": row.id,
        "student_id": row.student_id,
        "title": row.title,
        "category": row.category,
        "level": row.level,
        "awarded_on": row.awarded_on,
        "description": row.description,
    }


def _match_out(row: SportsMatch, squad_names: Optional[dict] = None) -> dict:
    """A match as the app shows it. `squad_names` maps student id to a display
    name, so a screen can list who played instead of showing numbers."""
    squad = row.squad or []
    names = squad_names or {}
    return {
        "id": row.id,
        "sport": row.sport,
        "team": row.team,
        "opponent": row.opponent,
        "played_on": row.played_on,
        "venue": row.venue,
        "result": row.result,
        "score_for": row.score_for,
        "score_against": row.score_against,
        "squad": squad,
        "squad_students": [
            {
                "id": sid,
                "full_name": names.get(sid, {}).get("full_name") if isinstance(names.get(sid), dict) else None,
                "class_name": names.get(sid, {}).get("class_name") if isinstance(names.get(sid), dict) else None,
            }
            for sid in squad
        ],
        "notes": row.notes,
    }


async def _squad_names(db: AsyncSession, org_id: int, matches) -> dict:
    """One query for every student named in any of these squads."""
    ids = {sid for row in matches for sid in (row.squad or [])}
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
    out = {}
    for sid, full_name, class_name, section in rows:
        out[sid] = {
            "full_name": full_name,
            "class_name": f"{class_name} - {section}" if class_name else None,
        }
    return out


def _staff(user: User) -> bool:
    return has_any_permission(user, "students.manage", "reports.view", "settings.manage")


@router.post("/awards")
async def add_award(
    data: AwardIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "students.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot record an award")
    if data.category not in CATEGORIES:
        raise HTTPException(status_code=422, detail=f"category must be one of {', '.join(CATEGORIES)}")
    if data.level not in LEVELS:
        raise HTTPException(status_code=422, detail=f"level must be one of {', '.join(LEVELS)}")
    student = (
        await db.execute(
            select(StudentProfile.id).where(
                StudentProfile.id == data.student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if student is None:
        raise HTTPException(status_code=404, detail="Student not found")
    row = StudentAward(
        organization_id=user.organization_id,
        student_id=data.student_id,
        title=data.title.strip(),
        category=data.category,
        level=data.level,
        awarded_on=data.awarded_on or date.today(),
        description=data.description,
        awarded_by=user.id,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "students.award_recorded",
        entity_type="student_award", entity_id=row.id,
        details={"student_id": row.student_id, "title": row.title, "level": row.level},
    )
    await db.commit()
    return _award_out(row)


@router.get("/awards")
async def list_awards(
    student_id: Optional[int] = None,
    category: Optional[str] = None,
    level: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(StudentAward).where(StudentAward.organization_id == user.organization_id)
    if student_id:
        query = query.where(StudentAward.student_id == student_id)
    if category:
        query = query.where(StudentAward.category == category)
    if level:
        query = query.where(StudentAward.level == level)
    rows = (
        await db.execute(query.order_by(StudentAward.awarded_on.desc()).limit(500))
    ).scalars().all()
    if not _staff(user):
        own = await own_student_ids(db, user)
        rows = [r for r in rows if r.student_id in own]
    if not rows:
        return []
    # An award board names the child, not their id.
    names = {
        sid: (full_name, klass)
        for sid, full_name, klass in (
            await db.execute(
                select(StudentProfile.id, User.full_name, SchoolClass.name)
                .join(User, StudentProfile.user_id == User.id)
                .outerjoin(SchoolClass, StudentProfile.class_id == SchoolClass.id)
                .where(StudentProfile.organization_id == user.organization_id)
            )
        ).all()
    }
    return [
        {**_award_out(r), "student_name": (names.get(r.student_id) or (None, None))[0],
         "class_name": (names.get(r.student_id) or (None, None))[1]}
        for r in rows
    ]


@router.delete("/awards/{award_id}")
async def delete_award(
    award_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "students.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot remove an award")
    row = (
        await db.execute(
            select(StudentAward).where(
                StudentAward.id == award_id,
                StudentAward.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Award not found")
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id, "students.award_deleted",
        entity_type="student_award", entity_id=award_id,
        details={"student_id": row.student_id, "title": row.title},
    )
    await db.commit()
    return {"id": award_id, "deleted": True}


@router.post("/matches")
async def add_match(
    data: MatchIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "students.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot record a match")
    if data.result not in RESULTS:
        raise HTTPException(status_code=422, detail=f"result must be one of {', '.join(RESULTS)}")
    row = SportsMatch(
        organization_id=user.organization_id,
        sport=data.sport.strip(),
        team=data.team,
        opponent=data.opponent.strip(),
        played_on=data.played_on or date.today(),
        venue=data.venue,
        result=data.result,
        score_for=data.score_for,
        score_against=data.score_against,
        notes=data.notes,
        squad=[],
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "students.match_recorded",
        entity_type="sports_match", entity_id=row.id,
        details={"sport": row.sport, "opponent": row.opponent, "result": row.result},
    )
    await db.commit()
    return _match_out(row)


@router.get("/matches")
async def list_matches(
    sport: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(SportsMatch).where(SportsMatch.organization_id == user.organization_id)
    if sport:
        query = query.where(func.lower(SportsMatch.sport) == sport.strip().lower())
    rows = (
        await db.execute(query.order_by(SportsMatch.played_on.desc()).limit(300))
    ).scalars().all()
    names = await _squad_names(db, user.organization_id, rows)
    return [_match_out(r, names) for r in rows]


@router.delete("/matches/{match_id}")
async def delete_match(
    match_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "students.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot remove a match")
    row = (
        await db.execute(
            select(SportsMatch).where(
                SportsMatch.id == match_id,
                SportsMatch.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Match not found")
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id, "students.match_deleted",
        entity_type="sports_match", entity_id=match_id,
        details={"sport": row.sport, "opponent": row.opponent},
    )
    await db.commit()
    return {"id": match_id, "deleted": True}


@router.put("/matches/{match_id}/squad")
async def set_squad(
    match_id: int,
    data: SquadIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The students who played. Each id is checked against this school's students."""
    if not has_any_permission(user, "students.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot set a squad")
    row = (
        await db.execute(
            select(SportsMatch).where(
                SportsMatch.id == match_id,
                SportsMatch.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Match not found")
    if data.student_ids:
        known = set(
            (
                await db.execute(
                    select(StudentProfile.id).where(
                        StudentProfile.organization_id == user.organization_id,
                        StudentProfile.id.in_(data.student_ids),
                    )
                )
            ).scalars().all()
        )
        unknown = [sid for sid in data.student_ids if sid not in known]
        if unknown:
            raise HTTPException(status_code=422, detail=f"Not students at this school: {unknown}")
    row.squad = list(dict.fromkeys(data.student_ids))
    await db.commit()
    await db.refresh(row)
    names = await _squad_names(db, user.organization_id, [row])
    return _match_out(row, names)


@router.get("/summary")
async def summary(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """What the school is proud of: awards by level, and the team record."""
    awards = (
        await db.execute(
            select(StudentAward).where(StudentAward.organization_id == user.organization_id)
        )
    ).scalars().all()
    matches = (
        await db.execute(
            select(SportsMatch).where(SportsMatch.organization_id == user.organization_id)
        )
    ).scalars().all()
    by_level: dict = {}
    by_category: dict = {}
    for award in awards:
        by_level[award.level] = by_level.get(award.level, 0) + 1
        by_category[award.category] = by_category.get(award.category, 0) + 1
    record = {"won": 0, "lost": 0, "drawn": 0, "cancelled": 0}
    for match in matches:
        record[match.result] = record.get(match.result, 0) + 1
    return {
        "awards": len(awards),
        "awards_by_level": by_level,
        "awards_by_category": by_category,
        "matches": len(matches),
        "record": record,
    }
