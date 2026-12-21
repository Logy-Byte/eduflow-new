"""Holidays, sports events and cultural activities calendar.

One table holds every dated entry for an institution: school holidays, custom
holidays, sports meets, cultural activities, exams and meetings. Staff with
``events.manage`` create and edit them; everyone else reads what is published
for their audience.
"""
from datetime import date, datetime, timedelta, timezone
from typing import List, Optional
import calendar as pycalendar

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, get_user_permissions, require_permission
from app.core.db import get_db
from app.models import Campus, EventSchoolInvite, Organization, SchoolEvent, User

router = APIRouter(prefix="/events", tags=["Holidays & Events Calendar"])

EVENT_TYPES = {
    "holiday",         # school holiday declared by the institution
    "custom_holiday",  # one-off local holiday (festival, local body order)
    "sports",          # sports meet, tournaments, athletics
    "cultural",        # cultural activities, annual day, competitions
    "exam",            # examinations
    "meeting",         # parent-teacher meetings, staff meetings
    "other",
}
HOLIDAY_TYPES = {"holiday", "custom_holiday"}
AUDIENCES = {"all", "staff", "students", "parents"}

# Which audiences a signed-in person may see when they cannot manage events.
_AUDIENCE_BY_USER_TYPE = {
    "student": {"all", "students"},
    "parent": {"all", "parents"},
    "teacher": {"all", "staff"},
    "staff": {"all", "staff"},
    "owner": {"all", "staff", "students", "parents"},
    "principal": {"all", "staff", "students", "parents"},
}


def _can_manage(user: User) -> bool:
    return "events.manage" in set(get_user_permissions(user))


def _allowed_audiences(user: User) -> set:
    if _can_manage(user):
        return set(AUDIENCES)
    return _AUDIENCE_BY_USER_TYPE.get((user.user_type or "").lower(), {"all"})


def _validate_dates(start: date, end: Optional[date]) -> date:
    end = end or start
    if end < start:
        raise HTTPException(status_code=422, detail="End date cannot be before the start date")
    return end


def _validate_time(value: Optional[str], label: str) -> Optional[str]:
    if value in (None, ""):
        return None
    try:
        hours, minutes = value.split(":")[:2]
        if not (0 <= int(hours) <= 23 and 0 <= int(minutes) <= 59):
            raise ValueError
        return f"{int(hours):02d}:{int(minutes):02d}"
    except Exception:
        raise HTTPException(status_code=422, detail=f"{label} must look like 09:30")


def _event_row(event: SchoolEvent, created_by_name: Optional[str] = None) -> dict:
    return {
        "id": event.id,
        "title": event.title,
        "description": event.description,
        "event_type": event.event_type,
        "start_date": event.start_date,
        "end_date": event.end_date,
        "start_time": event.start_time,
        "end_time": event.end_time,
        "all_day": event.all_day,
        "audience": event.audience,
        "location": event.location,
        "is_published": event.is_published,
        "is_holiday": event.event_type in HOLIDAY_TYPES,
        "campus_id": event.campus_id,
        "academic_year_id": event.academic_year_id,
        "created_by": event.created_by,
        "created_by_name": created_by_name,
        "created_at": event.created_at,
        "updated_at": event.updated_at,
    }


async def _get_event(db: AsyncSession, org_id: int, event_id: int) -> SchoolEvent:
    res = await db.execute(
        select(SchoolEvent).where(
            SchoolEvent.id == event_id, SchoolEvent.organization_id == org_id
        )
    )
    event = res.scalar_one_or_none()
    if event is None:
        raise HTTPException(status_code=404, detail="Event not found")
    return event


def _month_bounds(month: str) -> tuple:
    try:
        year_str, month_str = month.split("-")
        year, mon = int(year_str), int(month_str)
        if not (1 <= mon <= 12):
            raise ValueError
    except Exception:
        raise HTTPException(status_code=422, detail="month must look like 2026-12")
    first = date(year, mon, 1)
    last_day = pycalendar.monthrange(year, mon)[1]
    return first, date(year, mon, last_day)


class EventCreate(BaseModel):
    title: str = Field(..., min_length=1, max_length=150)
    description: Optional[str] = None
    event_type: str = "other"
    start_date: date
    end_date: Optional[date] = None
    start_time: Optional[str] = None
    end_time: Optional[str] = None
    all_day: bool = True
    audience: str = "all"
    location: Optional[str] = Field(None, max_length=200)
    is_published: bool = True
    campus_id: Optional[int] = None
    academic_year_id: Optional[int] = None


class EventUpdate(BaseModel):
    title: Optional[str] = Field(None, min_length=1, max_length=150)
    description: Optional[str] = None
    event_type: Optional[str] = None
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    start_time: Optional[str] = None
    end_time: Optional[str] = None
    all_day: Optional[bool] = None
    audience: Optional[str] = None
    location: Optional[str] = Field(None, max_length=200)
    is_published: Optional[bool] = None
    campus_id: Optional[int] = None
    academic_year_id: Optional[int] = None


@router.get("")
async def list_events(
    month: Optional[str] = None,
    from_date: Optional[date] = None,
    to_date: Optional[date] = None,
    event_type: Optional[str] = None,
    audience: Optional[str] = None,
    holidays_only: bool = False,
    upcoming: bool = False,
    q: Optional[str] = None,
    limit: int = 300,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(SchoolEvent).where(SchoolEvent.organization_id == user.organization_id)

    if month:
        first, last = _month_bounds(month)
        # An event that spans into the month is included.
        query = query.where(
            SchoolEvent.start_date <= last,
            or_(SchoolEvent.end_date.is_(None), SchoolEvent.end_date >= first),
        )
    if from_date:
        query = query.where(
            or_(SchoolEvent.end_date.is_(None), SchoolEvent.end_date >= from_date)
        )
    if to_date:
        query = query.where(SchoolEvent.start_date <= to_date)
    if event_type:
        if event_type not in EVENT_TYPES:
            raise HTTPException(status_code=422, detail="Unknown event_type")
        query = query.where(SchoolEvent.event_type == event_type)
    if holidays_only:
        query = query.where(SchoolEvent.event_type.in_(list(HOLIDAY_TYPES)))
    if upcoming:
        query = query.where(
            or_(SchoolEvent.end_date.is_(None), SchoolEvent.end_date >= date.today())
        )
    if q:
        pattern = f"%{q.strip()}%"
        query = query.where(
            or_(SchoolEvent.title.ilike(pattern), SchoolEvent.description.ilike(pattern))
        )

    allowed = _allowed_audiences(user)
    if not _can_manage(user):
        query = query.where(SchoolEvent.is_published.is_(True))
        query = query.where(SchoolEvent.audience.in_(list(allowed)))
    elif audience:
        if audience not in AUDIENCES:
            raise HTTPException(status_code=422, detail="Unknown audience")
        query = query.where(SchoolEvent.audience == audience)

    query = query.order_by(SchoolEvent.start_date.asc(), SchoolEvent.start_time.asc().nullsfirst(), SchoolEvent.id.asc())
    query = query.limit(max(1, min(limit, 500)))
    events = list((await db.execute(query)).scalars().all())

    creator_ids = {e.created_by for e in events if e.created_by}
    creators = {}
    if creator_ids:
        res = await db.execute(
            select(User).where(User.organization_id == user.organization_id, User.id.in_(creator_ids))
        )
        creators = {u.id: u.full_name for u in res.scalars().all()}
    return [_event_row(e, creators.get(e.created_by)) for e in events]


@router.get("/summary")
async def events_summary(
    month: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Counts for the calendar header: holidays, sports, cultural and total."""
    today = date.today()
    if month:
        first, last = _month_bounds(month)
    else:
        first = today.replace(day=1)
        last = date(first.year, first.month, pycalendar.monthrange(first.year, first.month)[1])

    query = select(SchoolEvent.event_type, func.count(SchoolEvent.id)).where(
        SchoolEvent.organization_id == user.organization_id,
        SchoolEvent.start_date <= last,
        or_(SchoolEvent.end_date.is_(None), SchoolEvent.end_date >= first),
    )
    if not _can_manage(user):
        query = query.where(SchoolEvent.is_published.is_(True))
        query = query.where(SchoolEvent.audience.in_(list(_allowed_audiences(user))))
    rows = (await db.execute(query.group_by(SchoolEvent.event_type))).all()
    by_type = {row[0]: int(row[1]) for row in rows}

    upcoming = (
        await db.execute(
            select(SchoolEvent)
            .where(
                SchoolEvent.organization_id == user.organization_id,
                SchoolEvent.start_date >= today,
            )
            .order_by(SchoolEvent.start_date.asc(), SchoolEvent.id.asc())
            .limit(3)
        )
    ).scalars().all()

    return {
        "month": f"{first.year:04d}-{first.month:02d}",
        "by_type": by_type,
        "holidays": sum(v for k, v in by_type.items() if k in HOLIDAY_TYPES),
        "sports": by_type.get("sports", 0),
        "cultural": by_type.get("cultural", 0),
        "total": sum(by_type.values()),
        "upcoming": [_event_row(e) for e in upcoming],
    }


@router.get("/calendar")
async def events_calendar(
    month: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Month grid: every day of the month with the events that fall on it."""
    first, last = _month_bounds(month) if month else _month_bounds(date.today().strftime("%Y-%m"))
    events = await list_events(
        month=f"{first.year:04d}-{first.month:02d}",
        user=user,
        db=db,
    )

    days = []
    cursor = first
    while cursor <= last:
        day_events = [
            e for e in events
            if e["start_date"] <= cursor and (e["end_date"] or e["start_date"]) >= cursor
        ]
        days.append({
            "date": cursor,
            "is_weekend": cursor.weekday() >= 5,
            "is_holiday": any(e["is_holiday"] for e in day_events),
            "events": day_events,
        })
        cursor += timedelta(days=1)

    return {
        "month": f"{first.year:04d}-{first.month:02d}",
        "first_weekday": first.weekday(),  # 0 = Monday
        "days": days,
    }


@router.get("/upcoming")
async def upcoming_events(
    limit: int = 5,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    events = await list_events(upcoming=True, limit=limit, user=user, db=db)
    return events[: max(1, min(limit, 50))]


@router.get("/holidays")
async def list_holidays(
    year: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    target = year or date.today().year
    return await list_events(
        from_date=date(target, 1, 1),
        to_date=date(target, 12, 31),
        holidays_only=True,
        user=user,
        db=db,
    )


@router.post("")
async def create_event(
    data: EventCreate,
    user: User = Depends(require_permission("events.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.event_type not in EVENT_TYPES:
        raise HTTPException(status_code=422, detail="event_type is not recognised")
    if data.audience not in AUDIENCES:
        raise HTTPException(status_code=422, detail="audience must be all, staff, students or parents")
    end = _validate_dates(data.start_date, data.end_date)
    start_time = _validate_time(data.start_time, "Start time")
    end_time = _validate_time(data.end_time, "End time")
    if data.campus_id is not None:
        campus = (
            await db.execute(
                select(Campus.id).where(
                    Campus.id == data.campus_id,
                    Campus.organization_id == user.organization_id,
                )
            )
        ).scalar_one_or_none()
        if campus is None:
            raise HTTPException(status_code=404, detail="Campus not found")

    event = SchoolEvent(
        organization_id=user.organization_id,
        campus_id=data.campus_id if data.campus_id is not None else user.campus_id,
        academic_year_id=data.academic_year_id,
        title=data.title.strip(),
        description=data.description,
        event_type=data.event_type,
        start_date=data.start_date,
        end_date=end,
        start_time=start_time,
        end_time=end_time,
        all_day=data.all_day and start_time is None,
        audience=data.audience,
        location=data.location,
        is_published=data.is_published,
        created_by=user.id,
    )
    db.add(event)
    await db.commit()
    await db.refresh(event)
    return _event_row(event, user.full_name)


@router.put("/{event_id}")
async def update_event(
    event_id: int,
    data: EventUpdate,
    user: User = Depends(require_permission("events.manage")),
    db: AsyncSession = Depends(get_db),
):
    event = await _get_event(db, user.organization_id, event_id)
    changes = data.model_dump(exclude_unset=True)

    if "event_type" in changes:
        if changes["event_type"] not in EVENT_TYPES:
            raise HTTPException(status_code=422, detail="event_type is not recognised")
    if "audience" in changes:
        if changes["audience"] not in AUDIENCES:
            raise HTTPException(status_code=422, detail="audience must be all, staff, students or parents")
    if "title" in changes and not (changes["title"] or "").strip():
        raise HTTPException(status_code=422, detail="Title cannot be empty")

    for key in ("start_time", "end_time"):
        if key in changes:
            changes[key] = _validate_time(changes[key], key.replace("_", " ").capitalize())

    start = changes.get("start_date", event.start_date)
    end = changes.get("end_date", event.end_date)
    if start is not None:
        changes["end_date"] = _validate_dates(start, end)

    for key, value in changes.items():
        setattr(event, key, value)
    event.updated_at = datetime.now(timezone.utc)

    await db.commit()
    await db.refresh(event)
    creator = None
    if event.created_by:
        creator = (
            await db.execute(select(User.full_name).where(User.id == event.created_by))
        ).scalar_one_or_none()
    return _event_row(event, creator)


@router.delete("/{event_id}")
async def delete_event(
    event_id: int,
    user: User = Depends(require_permission("events.manage")),
    db: AsyncSession = Depends(get_db),
):
    event = await _get_event(db, user.organization_id, event_id)
    await db.delete(event)
    await db.commit()
    return {"deleted": True, "id": event_id}


# ---------------------------------------------------------------------------
# Inter-school events: invite another EduFlow school, or record an outside one.
# Isolation is per invite. A partner school only ever sees its own invite row and
# the host event's details, never the host school's other events.
# ---------------------------------------------------------------------------


class SchoolInviteCreate(BaseModel):
    partner_slug: Optional[str] = None
    partner_name: Optional[str] = None
    notes: Optional[str] = None


class SchoolInviteResponse(BaseModel):
    accept: bool
    participants_count: Optional[int] = None
    notes: Optional[str] = None


async def _own_event(db: AsyncSession, event_id: int, org_id: int) -> SchoolEvent:
    event = (
        await db.execute(
            select(SchoolEvent).where(
                SchoolEvent.id == event_id, SchoolEvent.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    if event is None:
        raise HTTPException(status_code=404, detail="Event not found")
    return event


@router.post("/{event_id}/invite")
async def invite_school(
    event_id: int,
    data: SchoolInviteCreate,
    user: User = Depends(require_permission("events.manage")),
    db: AsyncSession = Depends(get_db),
):
    event = await _own_event(db, event_id, user.organization_id)
    partner_org_id = None
    partner_name = (data.partner_name or "").strip() or None
    status = "accepted"
    if data.partner_slug:
        partner = (
            await db.execute(
                select(Organization).where(
                    Organization.slug == data.partner_slug.strip().lower()
                )
            )
        ).scalar_one_or_none()
        if partner is None:
            raise HTTPException(status_code=404, detail="No school uses that subdomain")
        if partner.id == user.organization_id:
            raise HTTPException(status_code=422, detail="That is this school")
        partner_org_id = partner.id
        partner_name = partner.name
        status = "invited"
    if partner_name is None:
        raise HTTPException(
            status_code=422,
            detail="Give the school's subdomain, or the name of a school outside EduFlow",
        )
    duplicate = (
        await db.execute(
            select(EventSchoolInvite.id).where(
                EventSchoolInvite.event_id == event.id,
                EventSchoolInvite.organization_id == user.organization_id,
                (
                    EventSchoolInvite.partner_organization_id == partner_org_id
                    if partner_org_id is not None
                    else EventSchoolInvite.partner_name == partner_name
                ),
            )
        )
    ).scalar_one_or_none()
    if duplicate:
        raise HTTPException(status_code=409, detail="That school is already on this event")
    invite = EventSchoolInvite(
        organization_id=user.organization_id,
        event_id=event.id,
        partner_organization_id=partner_org_id,
        partner_name=partner_name,
        status=status,
        notes=data.notes,
        invited_by=user.id,
        responded_at=None if status == "invited" else datetime.now(timezone.utc),
    )
    db.add(invite)
    await db.commit()
    await db.refresh(invite)
    return {
        "id": invite.id,
        "event_id": event.id,
        "partner_name": partner_name,
        "partner_is_edufolw_school": partner_org_id is not None,
        "status": invite.status,
    }


@router.get("/{event_id}/invites")
async def list_event_invites(
    event_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    event = await _own_event(db, event_id, user.organization_id)
    rows = (
        await db.execute(
            select(EventSchoolInvite).where(
                EventSchoolInvite.event_id == event.id,
                EventSchoolInvite.organization_id == user.organization_id,
            )
        )
    ).scalars().all()
    return [
        {
            "id": r.id,
            "partner_name": r.partner_name,
            "partner_is_edufolw_school": r.partner_organization_id is not None,
            "status": r.status,
            "participants_count": r.participants_count,
            "notes": r.notes,
            "invited_at": r.invited_at,
            "responded_at": r.responded_at,
        }
        for r in rows
    ]


@router.get("/invitations")
async def my_school_invitations(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.execute(
            select(EventSchoolInvite, SchoolEvent, Organization)
            .join(SchoolEvent, SchoolEvent.id == EventSchoolInvite.event_id)
            .join(Organization, Organization.id == EventSchoolInvite.organization_id)
            .where(EventSchoolInvite.partner_organization_id == user.organization_id)
            .order_by(EventSchoolInvite.invited_at.desc())
        )
    ).all()
    return [
        {
            "id": inv.id,
            "status": inv.status,
            "host_school": host.name,
            "event": {
                "id": event.id,
                "title": event.title,
                "event_type": event.event_type,
                "start_date": event.start_date,
                "end_date": event.end_date,
                "start_time": event.start_time,
                "end_time": event.end_time,
                "location": event.location,
                "description": event.description,
            },
            "participants_count": inv.participants_count,
            "invited_at": inv.invited_at,
        }
        for inv, event, host in rows
    ]


@router.post("/invitations/{invite_id}/respond")
async def respond_to_invitation(
    invite_id: int,
    data: SchoolInviteResponse,
    user: User = Depends(require_permission("events.manage")),
    db: AsyncSession = Depends(get_db),
):
    invite = (
        await db.execute(
            select(EventSchoolInvite).where(
                EventSchoolInvite.id == invite_id,
                EventSchoolInvite.partner_organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if invite is None:
        raise HTTPException(status_code=404, detail="Invitation not found")
    invite.status = "accepted" if data.accept else "declined"
    invite.participants_count = data.participants_count
    if data.notes:
        invite.notes = data.notes
    invite.responded_at = datetime.now(timezone.utc)
    await db.commit()
    return {"id": invite.id, "status": invite.status}
