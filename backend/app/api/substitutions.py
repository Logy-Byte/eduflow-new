"""Teacher substitution: cover for an absent teacher, and the class told about it.

The school marks a teacher absent for a day, sees the periods that teacher was due
to take, names who covers each one, and saves. Saving writes the substitutions and
publishes a notice to the affected classes, so the cover is not just recorded in a
register nobody reads.
"""
from datetime import date
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, record_activity, require_permission
from app.core.db import get_db
from app.models import (
    Notice,
    SchoolClass,
    Subject,
    Substitution,
    TimetableSlot,
    User,
)

router = APIRouter(prefix="/substitutions", tags=["Teacher substitution"])


class CoverIn(BaseModel):
    timetable_slot_id: int
    substitute_teacher_id: int


class SubstitutionIn(BaseModel):
    absent_teacher_id: int
    cover_date: date
    covers: List[CoverIn] = Field(default_factory=list)
    reason: Optional[str] = Field(default=None, max_length=200)
    notify: bool = True


def _out(row: Substitution, absent_name, substitute_name, class_name, subject_name) -> dict:
    return {
        "id": row.id,
        "cover_date": row.cover_date,
        "absent_teacher_id": row.absent_teacher_id,
        "absent_teacher_name": absent_name,
        "substitute_teacher_id": row.substitute_teacher_id,
        "substitute_teacher_name": substitute_name,
        "class_id": row.class_id,
        "class_name": class_name,
        "subject_name": subject_name,
        "start_time": row.start_time,
        "end_time": row.end_time,
        "period_number": row.period_number,
        "reason": row.reason,
        "status": row.status,
        "notified": bool(row.notified),
    }


async def _names(db: AsyncSession, org_id: int, ids: set) -> dict:
    if not ids:
        return {}
    rows = (
        await db.execute(
            select(User.id, User.full_name).where(
                User.organization_id == org_id, User.id.in_(ids)
            )
        )
    ).all()
    return {uid: name for uid, name in rows}


@router.get("/absent/{teacher_id}")
async def periods_to_cover(
    teacher_id: int,
    cover_date: date,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    """The periods that teacher was due to take on that date, and who is free.

    A teacher is offered as a substitute only if they are not already covering that
    period and do not have their own class then, so the screen cannot quietly
    double-book somebody.
    """
    teacher = (
        await db.execute(
            select(User.id, User.full_name).where(
                User.id == teacher_id, User.organization_id == user.organization_id
            )
        )
    ).first()
    if not teacher:
        raise HTTPException(status_code=404, detail="Teacher not found")

    slots = (
        await db.execute(
            select(TimetableSlot, SchoolClass, Subject)
            .outerjoin(SchoolClass, SchoolClass.id == TimetableSlot.class_id)
            .outerjoin(Subject, Subject.id == TimetableSlot.subject_id)
            .where(
                TimetableSlot.organization_id == user.organization_id,
                TimetableSlot.teacher_id == teacher_id,
                TimetableSlot.day_of_week == cover_date.weekday(),
            )
            .order_by(TimetableSlot.period_number)
        )
    ).all()

    already = (
        await db.execute(
            select(Substitution).where(
                Substitution.organization_id == user.organization_id,
                Substitution.cover_date == cover_date,
            )
        )
    ).scalars().all()
    covered = {(row.timetable_slot_id) for row in already}

    staff = (
        await db.execute(
            select(User.id, User.full_name)
            .where(
                User.organization_id == user.organization_id,
                User.is_active == True,
                User.id != teacher_id,
            )
            .order_by(User.full_name)
        )
    ).all()

    busy_by_slot = {}
    for row in already:
        busy_by_slot.setdefault(row.period_number, set()).add(row.substitute_teacher_id)
    own_classes = {}
    others = (
        await db.execute(
            select(TimetableSlot.teacher_id, TimetableSlot.period_number).where(
                TimetableSlot.organization_id == user.organization_id,
                TimetableSlot.day_of_week == cover_date.weekday(),
            )
        )
    ).all()
    for other_teacher, period in others:
        own_classes.setdefault(period, set()).add(other_teacher)

    periods = []
    for slot, school_class, subject in slots:
        busy = set(busy_by_slot.get(slot.period_number, set())) | set(
            own_classes.get(slot.period_number, set())
        )
        periods.append({
            "timetable_slot_id": slot.id,
            "class_id": slot.class_id,
            "class_name": f"{school_class.name} - {school_class.section}" if school_class else None,
            "subject_name": subject.name if subject else None,
            "period_number": slot.period_number,
            "start_time": slot.start_time,
            "end_time": slot.end_time,
            "already_covered": slot.id in covered,
            "free_teachers": [
                {"id": uid, "full_name": name} for uid, name in staff if uid not in busy
            ],
        })
    return {
        "teacher": {"id": teacher.id, "full_name": teacher.full_name},
        "cover_date": cover_date,
        "periods": periods,
    }


@router.get("")
async def list_substitutions(
    cover_date: Optional[date] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(Substitution).where(
        Substitution.organization_id == user.organization_id
    )
    if cover_date:
        query = query.where(Substitution.cover_date == cover_date)
    rows = (
        await db.execute(
            query.order_by(Substitution.cover_date.desc(), Substitution.period_number)
        )
    ).scalars().all()
    teacher_ids = set()
    class_ids = set()
    for row in rows:
        teacher_ids.add(row.absent_teacher_id)
        teacher_ids.add(row.substitute_teacher_id)
        class_ids.add(row.class_id)
    names = await _names(db, user.organization_id, teacher_ids)
    classes = {}
    if class_ids:
        class_rows = (
            await db.execute(
                select(SchoolClass.id, SchoolClass.name, SchoolClass.section).where(
                    SchoolClass.id.in_(class_ids)
                )
            )
        ).all()
        classes = {
            cid: (f"{name} - {section}" if name else None)
            for cid, name, section in class_rows
        }
    subject_ids = {row.subject_id for row in rows if row.subject_id}
    subjects = {}
    if subject_ids:
        subject_rows = (
            await db.execute(
                select(Subject.id, Subject.name).where(Subject.id.in_(subject_ids))
            )
        ).all()
        subjects = {sid: name for sid, name in subject_rows}
    return [
        _out(
            row,
            names.get(row.absent_teacher_id),
            names.get(row.substitute_teacher_id),
            classes.get(row.class_id),
            subjects.get(row.subject_id),
        )
        for row in rows
    ]


@router.post("")
async def arrange_cover(
    data: SubstitutionIn,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Saves the cover for one absent teacher's day and tells the classes."""
    if not data.covers:
        raise HTTPException(status_code=422, detail="Name who covers at least one period")
    absent = (
        await db.execute(
            select(User.id).where(
                User.id == data.absent_teacher_id,
                User.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if absent is None:
        raise HTTPException(status_code=404, detail="Teacher not found")

    slot_ids = [cover.timetable_slot_id for cover in data.covers]
    slots = {
        slot.id: slot
        for slot in (
            await db.execute(
                select(TimetableSlot).where(
                    TimetableSlot.organization_id == user.organization_id,
                    TimetableSlot.id.in_(slot_ids),
                )
            )
        ).scalars().all()
    }
    missing = [sid for sid in slot_ids if sid not in slots]
    if missing:
        raise HTTPException(status_code=422, detail=f"Unknown timetable slot(s): {missing}")

    for cover in data.covers:
        if cover.substitute_teacher_id == data.absent_teacher_id:
            raise HTTPException(
                status_code=422, detail="The absent teacher cannot cover their own period")
        slot = slots[cover.timetable_slot_id]
        if slot.teacher_id != data.absent_teacher_id:
            raise HTTPException(
                status_code=422,
                detail="That period is not this teacher's, so there is nothing to cover",
            )
        clash = (
            await db.execute(
                select(Substitution.id).where(
                    Substitution.organization_id == user.organization_id,
                    Substitution.cover_date == data.cover_date,
                    Substitution.period_number == slot.period_number,
                    Substitution.substitute_teacher_id == cover.substitute_teacher_id,
                )
            )
        ).scalar_one_or_none()
        if clash:
            raise HTTPException(
                status_code=409,
                detail=(
                    "That teacher is already covering period "
                    f"{slot.period_number} on {data.cover_date}"
                ),
            )
        existing = (
            await db.execute(
                select(Substitution).where(
                    Substitution.organization_id == user.organization_id,
                    Substitution.cover_date == data.cover_date,
                    Substitution.timetable_slot_id == slot.id,
                )
            )
        ).scalar_one_or_none()
        if existing:
            existing.substitute_teacher_id = cover.substitute_teacher_id
            existing.reason = data.reason
            continue
        db.add(Substitution(
            organization_id=user.organization_id,
            cover_date=data.cover_date,
            timetable_slot_id=slot.id,
            absent_teacher_id=data.absent_teacher_id,
            substitute_teacher_id=cover.substitute_teacher_id,
            class_id=slot.class_id,
            subject_id=slot.subject_id,
            period_number=slot.period_number,
            start_time=slot.start_time,
            end_time=slot.end_time,
            reason=data.reason,
            status="arranged",
            notified=False,
        ))
    await db.flush()

    if data.notify:
        class_names = []
        for cover in data.covers:
            slot = slots[cover.timetable_slot_id]
            row = (
                await db.execute(
                    select(SchoolClass.name, SchoolClass.section).where(
                        SchoolClass.id == slot.class_id
                    )
                )
            ).first()
            if row:
                class_names.append(f"{row.name} - {row.section}" if row.name else "")
        db.add(Notice(
            organization_id=user.organization_id,
            title=f"Class cover on {data.cover_date}",
            content=(
                f"Your teacher is away on {data.cover_date}. Cover has been arranged for "
                f"{len(data.covers)} period(s): "
                + ", ".join(sorted({name for name in class_names if name}))
                + "."
            ),
            target_audience="students",
            priority="normal",
            published_by=user.id,
        ))
        for row in (
            await db.execute(
                select(Substitution).where(
                    Substitution.organization_id == user.organization_id,
                    Substitution.cover_date == data.cover_date,
                    Substitution.absent_teacher_id == data.absent_teacher_id,
                )
            )
        ).scalars().all():
            row.notified = True

    await db.commit()
    await record_activity(
        db, user.organization_id, user.id, "timetable.cover_arranged",
        entity_type="substitution", entity_id=data.absent_teacher_id,
        details={"date": str(data.cover_date), "periods": len(data.covers),
                 "notified": data.notify},
    )
    await db.commit()
    return {
        "cover_date": data.cover_date,
        "periods_covered": len(data.covers),
        "notified": data.notify,
    }


@router.delete("/{substitution_id}")
async def cancel_cover(
    substitution_id: int,
    user: User = Depends(require_permission("timetable.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(Substitution).where(
                Substitution.id == substitution_id,
                Substitution.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Cover not found")
    await db.delete(row)
    await db.commit()
    return {"id": substitution_id, "deleted": True}
