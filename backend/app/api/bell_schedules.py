"""Bell schedules and week rotation: when each period rings, and which week a date is in."""
from datetime import date, datetime, timedelta
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import BellSchedule, RotationCycle, User

router = APIRouter(prefix="/bells", tags=["Bell schedules and rotation"])


class Period(BaseModel):
    seq: int = Field(ge=1, le=30)
    label: str = Field(default="Period", max_length=40)
    start: str = Field(pattern=r"^\d{2}:\d{2}$")
    end: str = Field(pattern=r"^\d{2}:\d{2}$")


class ScheduleIn(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    shift_id: Optional[int] = None
    periods: List[Period] = Field(min_length=1)
    is_default: bool = False


class RotationIn(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    weeks: List[str] = Field(min_length=1)     # ["A", "B"] or ["Week 1", "Week 2"]
    starts_on: date
    is_default: bool = False


def _minutes(hhmm: str) -> int:
    hours, minutes = hhmm.split(":")
    return int(hours) * 60 + int(minutes)


def _clean_periods(periods: List[Period]) -> List[dict]:
    ordered = sorted(periods, key=lambda p: _minutes(p.start))
    seen = set()
    for period in ordered:
        if _minutes(period.end) <= _minutes(period.start):
            raise HTTPException(
                status_code=422, detail=f"Period {period.seq} ends before it starts"
            )
        if period.seq in seen:
            raise HTTPException(status_code=422, detail=f"Period {period.seq} is used twice")
        seen.add(period.seq)
    for lower, upper in zip(ordered, ordered[1:]):
        if _minutes(upper.start) < _minutes(lower.end):
            raise HTTPException(
                status_code=422,
                detail=f"Period {upper.seq} starts before period {lower.seq} ends",
            )
    return [
        {"seq": p.seq, "label": p.label, "start": p.start, "end": p.end} for p in ordered
    ]


def _schedule_out(row: BellSchedule) -> dict:
    return {
        "id": row.id,
        "name": row.name,
        "shift_id": row.shift_id,
        "periods": row.periods or [],
        "is_default": bool(row.is_default),
    }


def _rotation_out(row: RotationCycle) -> dict:
    return {
        "id": row.id,
        "name": row.name,
        "weeks": row.weeks or [],
        "starts_on": row.starts_on,
        "is_default": bool(row.is_default),
    }


def week_for(day: date, rotation: RotationCycle) -> dict:
    """Which week of the cycle a date falls in. A date before the cycle starts has no week."""
    weeks = rotation.weeks or []
    if not weeks or not rotation.starts_on:
        return {"date": day, "week": None, "week_index": None, "cycle": rotation.name}
    delta = (day - rotation.starts_on).days
    if delta < 0:
        return {"date": day, "week": None, "week_index": None, "cycle": rotation.name}
    index = (delta // 7) % len(weeks)
    return {
        "date": day,
        "week": weeks[index],
        "week_index": index,
        "cycle": rotation.name,
        "week_of_cycle": index + 1,
        "cycle_length": len(weeks),
    }


@router.get("/schedules")
async def list_schedules(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rows = (
        await db.execute(
            select(BellSchedule)
            .where(BellSchedule.organization_id == user.organization_id)
            .order_by(BellSchedule.name)
        )
    ).scalars().all()
    return [_schedule_out(r) for r in rows]


@router.post("/schedules")
async def create_schedule(
    data: ScheduleIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot set bell schedules")
    periods = _clean_periods(data.periods)
    if data.is_default:
        for other in (
            await db.execute(
                select(BellSchedule).where(BellSchedule.organization_id == user.organization_id)
            )
        ).scalars().all():
            other.is_default = False
    row = BellSchedule(
        organization_id=user.organization_id,
        name=data.name.strip(),
        shift_id=data.shift_id,
        periods=periods,
        is_default=data.is_default,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "settings.bell_schedule_created",
        entity_type="bell_schedule", entity_id=row.id,
        details={"name": row.name, "periods": len(periods)},
    )
    await db.commit()
    return _schedule_out(row)


@router.delete("/schedules/{schedule_id}")
async def delete_schedule(
    schedule_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot set bell schedules")
    row = (
        await db.execute(
            select(BellSchedule).where(
                BellSchedule.id == schedule_id,
                BellSchedule.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Bell schedule not found")
    await db.delete(row)
    await db.commit()
    return {"id": schedule_id, "deleted": True}


@router.get("/for-date")
async def schedule_for_date(
    day: Optional[date] = None,
    shift_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The periods for a date: the shift's schedule if it has one, else the school default,
    with the rotation week the date falls in."""
    query = select(BellSchedule).where(BellSchedule.organization_id == user.organization_id)
    rows = (await db.execute(query)).scalars().all()
    chosen = None
    if shift_id:
        chosen = next((r for r in rows if r.shift_id == shift_id), None)
    if chosen is None:
        chosen = next((r for r in rows if r.is_default), None)
    if chosen is None:
        chosen = rows[0] if rows else None
    if chosen is None:
        raise HTTPException(status_code=404, detail="This school has no bell schedule yet")

    rotation = (
        await db.execute(
            select(RotationCycle).where(
                RotationCycle.organization_id == user.organization_id,
                RotationCycle.is_default.is_(True),
            )
        )
    ).scalar_one_or_none()

    day = day or date.today()
    return {
        "date": day,
        "schedule": _schedule_out(chosen),
        "rotation": week_for(day, rotation) if rotation else None,
    }


@router.delete("/rotations/{rotation_id}")
async def delete_rotation(
    rotation_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot set a rotation")
    row = (
        await db.execute(
            select(RotationCycle).where(
                RotationCycle.id == rotation_id,
                RotationCycle.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Rotation not found")
    await db.delete(row)
    await db.commit()
    return {"id": rotation_id, "deleted": True}


@router.get("/rotations")
async def list_rotations(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rows = (
        await db.execute(
            select(RotationCycle)
            .where(RotationCycle.organization_id == user.organization_id)
            .order_by(RotationCycle.name)
        )
    ).scalars().all()
    return [_rotation_out(r) for r in rows]


@router.post("/rotations")
async def create_rotation(
    data: RotationIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot set a rotation")
    weeks = [w.strip() for w in data.weeks if w and w.strip()]
    if not weeks:
        raise HTTPException(status_code=422, detail="Give at least one week label")
    if len(set(weeks)) != len(weeks):
        raise HTTPException(status_code=422, detail="Week labels must be different from each other")
    if data.is_default:
        for other in (
            await db.execute(
                select(RotationCycle).where(RotationCycle.organization_id == user.organization_id)
            )
        ).scalars().all():
            other.is_default = False
    row = RotationCycle(
        organization_id=user.organization_id,
        name=data.name.strip(),
        weeks=weeks,
        starts_on=data.starts_on,
        is_default=data.is_default,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "settings.rotation_created",
        entity_type="rotation_cycle", entity_id=row.id,
        details={"name": row.name, "weeks": weeks},
    )
    await db.commit()
    return _rotation_out(row)


@router.get("/rotations/week")
async def rotation_week(
    day: Optional[date] = None,
    rotation_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Which week of the cycle a date is in, so a timetable can show the right day."""
    query = select(RotationCycle).where(RotationCycle.organization_id == user.organization_id)
    if rotation_id:
        query = query.where(RotationCycle.id == rotation_id)
    else:
        query = query.where(RotationCycle.is_default.is_(True))
    row = (await db.execute(query)).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="No rotation set for this school")
    return week_for(day or date.today(), row)


@router.put("/schedules/{schedule_id}")
async def update_schedule(
    schedule_id: int,
    data: ScheduleIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot set bell schedules")
    name = data.name.strip()
    if not name:
        raise HTTPException(status_code=422, detail="Give the schedule a name")
    for period in data.periods:
        if not period.label.strip() or any(
            not (0 <= int(value[:2]) <= 23 and 0 <= int(value[3:]) <= 59)
            for value in (period.start, period.end)
        ):
            raise HTTPException(status_code=422, detail=f"Invalid label or time in period {period.seq}")
    periods = _clean_periods(data.periods)
    rows = (await db.execute(select(BellSchedule).where(
        BellSchedule.organization_id == user.organization_id
    ).order_by(BellSchedule.id).with_for_update())).scalars().all()
    row = next((r for r in rows if r.id == schedule_id), None)
    if row is None:
        raise HTTPException(status_code=404, detail="Bell schedule not found")
    # Existing shift assignment is not editable in this form.
    if data.shift_id is not None and data.shift_id != row.shift_id:
        raise HTTPException(status_code=422, detail="Changing the linked shift is not supported")
    if data.is_default:
        for other in rows:
            other.is_default = False
    row.name = name
    row.periods = periods
    row.is_default = data.is_default
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "settings.bell_schedule_updated",
        entity_type="bell_schedule", entity_id=row.id,
        details={"name": row.name, "periods": len(periods)},
    )
    await db.commit()
    await db.refresh(row)
    return _schedule_out(row)


@router.put("/rotations/{rotation_id}")
async def update_rotation(
    rotation_id: int,
    data: RotationIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot set a rotation")
    name = data.name.strip()
    weeks = [w.strip() for w in data.weeks if w and w.strip()]
    if not name or not weeks or len(set(weeks)) != len(weeks):
        raise HTTPException(status_code=422, detail="Give a name and distinct week labels")
    rows = (await db.execute(select(RotationCycle).where(
        RotationCycle.organization_id == user.organization_id
    ).order_by(RotationCycle.id).with_for_update())).scalars().all()
    row = next((r for r in rows if r.id == rotation_id), None)
    if row is None:
        raise HTTPException(status_code=404, detail="Rotation not found")
    if data.is_default:
        for other in rows:
            other.is_default = False
    row.name = name
    row.weeks = weeks
    row.starts_on = data.starts_on
    row.is_default = data.is_default
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "settings.rotation_updated",
        entity_type="rotation_cycle", entity_id=row.id,
        details={"name": row.name, "weeks": weeks},
    )
    await db.commit()
    await db.refresh(row)
    return _rotation_out(row)
