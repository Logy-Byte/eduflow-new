"""Hostel: blocks, rooms, beds, out-passes and mess plans.

A block holds rooms, a room holds beds, a bed holds a student. An out-pass is the
leave record; a mess plan is what a boarder eats and what it costs.
"""
import hashlib
import secrets
from datetime import date, datetime, timezone
from typing import List, Optional

from fastapi import APIRouter, Depends, Header, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, record_activity, require_permission
from app.core.db import get_db
from app.models import (
    HostelBed,
    HostelBlock,
    HostelOutPass,
    HostelRoom,
    MessMealAttendance,
    MessPlan,
    MessReader,
    MessSubscription,
    StudentProfile,
    User,
)

router = APIRouter(prefix="/hostel", tags=["Hostel"])


class BlockCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    warden_user_id: Optional[int] = None
    gender: Optional[str] = None
    campus_id: Optional[int] = None


class RoomCreate(BaseModel):
    room_number: str = Field(min_length=1, max_length=20)
    floor: Optional[str] = Field(default=None, max_length=20)
    capacity: int = Field(default=2, ge=1, le=20)


class BlockUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=1, max_length=120)
    gender: Optional[str] = Field(default=None, max_length=20)
    warden_user_id: Optional[int] = None
    is_active: Optional[bool] = None


class RoomUpdate(BaseModel):
    room_number: Optional[str] = Field(default=None, min_length=1, max_length=20)
    floor: Optional[str] = Field(default=None, max_length=20)


class OutPassCreate(BaseModel):
    student_id: int
    from_date: date
    to_date: date
    reason: Optional[str] = Field(default=None, max_length=300)


class OutPassDecision(BaseModel):
    status: str


class MessPlanCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    monthly_amount: float = Field(default=0.0, ge=0)
    meals: Optional[str] = Field(default=None, max_length=200)


class MessAssign(BaseModel):
    student_id: int
    plan_id: int


async def _block(db: AsyncSession, org_id: int, block_id: int) -> HostelBlock:
    row = (
        await db.execute(
            select(HostelBlock).where(
                HostelBlock.id == block_id, HostelBlock.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Hostel block not found")
    return row


@router.get("/blocks")
async def list_blocks(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    rows = (
        await db.execute(
            select(HostelBlock)
            .where(
                HostelBlock.organization_id == user.organization_id,
                HostelBlock.is_active.is_(True),
            )
            .order_by(HostelBlock.name)
        )
    ).scalars().all()
    rooms = dict(
        (
            await db.execute(
                select(HostelRoom.block_id, func.count(HostelRoom.id))
                .where(HostelRoom.organization_id == user.organization_id)
                .group_by(HostelRoom.block_id)
            )
        ).all()
    )
    occupied = dict(
        (
            await db.execute(
                select(HostelRoom.block_id, func.count(HostelBed.id))
                .join(HostelBed, HostelBed.room_id == HostelRoom.id)
                .where(
                    HostelBed.organization_id == user.organization_id,
                    HostelBed.status == "occupied",
                )
                .group_by(HostelRoom.block_id)
            )
        ).all()
    )
    beds_total = dict(
        (
            await db.execute(
                select(HostelRoom.block_id, func.count(HostelBed.id))
                .join(HostelBed, HostelBed.room_id == HostelRoom.id)
                .where(HostelBed.organization_id == user.organization_id)
                .group_by(HostelRoom.block_id)
            )
        ).all()
    )
    names = {
        uid: name
        for uid, name in (
            await db.execute(
                select(User.id, User.full_name).where(User.organization_id == user.organization_id)
            )
        ).all()
    }
    return [
        {
            "id": b.id,
            "name": b.name,
            "gender": b.gender,
            "warden_user_id": b.warden_user_id,
            "warden_name": names.get(b.warden_user_id),
            "room_count": rooms.get(b.id, 0),
            "beds_total": beds_total.get(b.id, 0),
            "beds_occupied": occupied.get(b.id, 0),
        }
        for b in rows
    ]


@router.post("/blocks")
async def create_block(
    data: BlockCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = HostelBlock(
        organization_id=user.organization_id,
        campus_id=data.campus_id,
        name=data.name.strip(),
        warden_user_id=data.warden_user_id,
        gender=data.gender,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "name": row.name, "gender": row.gender,
            "warden_user_id": row.warden_user_id}


@router.get("/blocks/{block_id}")
async def block_detail(
    block_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    block = await _block(db, user.organization_id, block_id)
    rooms = (
        await db.execute(
            select(HostelRoom)
            .where(HostelRoom.block_id == block.id)
            .order_by(HostelRoom.room_number)
        )
    ).scalars().all()
    beds = (
        await db.execute(
            select(HostelBed, StudentProfile, User)
            .join(HostelRoom, HostelBed.room_id == HostelRoom.id)
            .outerjoin(StudentProfile, HostelBed.student_id == StudentProfile.id)
            .outerjoin(User, StudentProfile.user_id == User.id)
            .where(HostelRoom.block_id == block.id)
        )
    ).all()
    by_room = {}
    for bed, profile, u in beds:
        by_room.setdefault(bed.room_id, []).append(
            {
                "id": bed.id,
                "bed_number": bed.bed_number,
                "status": bed.status,
                "student_id": bed.student_id,
                "student_name": u.full_name if u else None,
            }
        )
    return {
        "id": block.id,
        "name": block.name,
        "gender": block.gender,
        "warden_user_id": block.warden_user_id,
        "rooms": [
            {
                "id": r.id,
                "room_number": r.room_number,
                "floor": r.floor,
                "capacity": r.capacity,
                "beds": by_room.get(r.id, []),
            }
            for r in rooms
        ],
    }


@router.post("/blocks/{block_id}/rooms")
async def add_room(
    block_id: int,
    data: RoomCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Add a room and its beds in one step: a room is only useful with beds in it."""
    block = await _block(db, user.organization_id, block_id)
    room = HostelRoom(
        organization_id=user.organization_id,
        block_id=block.id,
        room_number=data.room_number.strip(),
        floor=data.floor,
        capacity=data.capacity,
    )
    db.add(room)
    await db.flush()
    for i in range(1, data.capacity + 1):
        db.add(
            HostelBed(
                organization_id=user.organization_id,
                room_id=room.id,
                bed_number=f"{data.room_number.strip()}-{i}",
                status="free",
            )
        )
    await db.commit()
    await db.refresh(room)
    return {"id": room.id, "room_number": room.room_number, "capacity": room.capacity,
            "beds_created": data.capacity}


@router.post("/beds/{bed_id}/allocate")
async def allocate_bed(
    bed_id: int,
    student_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Put a student in a bed. A student already in another bed is moved, and a taken
    bed is refused rather than quietly overwritten."""
    bed = (
        await db.execute(
            select(HostelBed).where(
                HostelBed.id == bed_id, HostelBed.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not bed:
        raise HTTPException(status_code=404, detail="Bed not found")
    if bed.status == "occupied" and bed.student_id not in (None, student_id):
        raise HTTPException(status_code=409, detail="That bed is already taken")
    student = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not student:
        raise HTTPException(status_code=404, detail="Student not found")

    previous = (
        await db.execute(
            select(HostelBed).where(
                HostelBed.student_id == student_id,
                HostelBed.organization_id == user.organization_id,
                HostelBed.id != bed.id,
            )
        )
    ).scalars().all()
    for old in previous:
        old.student_id = None
        old.status = "free"
    bed.student_id = student_id
    bed.status = "occupied"
    await db.commit()
    return {"bed_id": bed.id, "student_id": student_id, "moved_from": [b.id for b in previous]}


@router.post("/beds/{bed_id}/vacate")
async def vacate_bed(
    bed_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    bed = (
        await db.execute(
            select(HostelBed).where(
                HostelBed.id == bed_id, HostelBed.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not bed:
        raise HTTPException(status_code=404, detail="Bed not found")
    bed.student_id = None
    bed.status = "free"
    await db.commit()
    return {"bed_id": bed.id, "status": bed.status}


@router.post("/out-passes")
async def request_out_pass(
    data: OutPassCreate,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if data.to_date < data.from_date:
        raise HTTPException(status_code=422, detail="The return date cannot be before the leave date")
    student = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == data.student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not student:
        raise HTTPException(status_code=404, detail="Student not found")
    row = HostelOutPass(
        organization_id=user.organization_id,
        student_id=data.student_id,
        from_date=data.from_date,
        to_date=data.to_date,
        reason=data.reason,
        status="requested",
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "student_id": row.student_id, "status": row.status,
            "from_date": row.from_date, "to_date": row.to_date}


@router.put("/out-passes/{pass_id}")
async def decide_out_pass(
    pass_id: int,
    data: OutPassDecision,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.status not in ("approved", "rejected", "returned"):
        raise HTTPException(status_code=422, detail="status must be approved, rejected or returned")
    row = (
        await db.execute(
            select(HostelOutPass).where(
                HostelOutPass.id == pass_id,
                HostelOutPass.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Out-pass not found")
    row.status = data.status
    row.approved_by = user.id
    await db.commit()
    return {"id": row.id, "status": row.status, "approved_by": row.approved_by}


@router.get("/out-passes")
async def list_out_passes(
    student_id: Optional[int] = None,
    status: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    from app.api.deps import has_any_permission, own_student_ids

    query = select(HostelOutPass).where(HostelOutPass.organization_id == user.organization_id)
    if student_id:
        query = query.where(HostelOutPass.student_id == student_id)
    if status:
        query = query.where(HostelOutPass.status == status)
    if not has_any_permission(user, "students.manage", "students.view"):
        own = await own_student_ids(db, user)
        query = query.where(HostelOutPass.student_id.in_(own or {-1}))
    rows = (
        await db.execute(query.order_by(HostelOutPass.created_at.desc()))
    ).scalars().all()
    return [
        {
            "id": r.id,
            "student_id": r.student_id,
            "from_date": r.from_date,
            "to_date": r.to_date,
            "reason": r.reason,
            "status": r.status,
            "approved_by": r.approved_by,
        }
        for r in rows
    ]


@router.get("/mess-plans")
async def list_mess_plans(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rows = (
        await db.execute(
            select(MessPlan).where(
                MessPlan.organization_id == user.organization_id, MessPlan.is_active.is_(True)
            )
        )
    ).scalars().all()
    counts = dict(
        (
            await db.execute(
                select(MessSubscription.plan_id, func.count(MessSubscription.id))
                .where(MessSubscription.organization_id == user.organization_id)
                .group_by(MessSubscription.plan_id)
            )
        ).all()
    )
    return [
        {
            "id": p.id,
            "name": p.name,
            "monthly_amount": p.monthly_amount,
            "meals": p.meals,
            "subscriber_count": counts.get(p.id, 0),
        }
        for p in rows
    ]


@router.post("/mess-plans")
async def create_mess_plan(
    data: MessPlanCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = MessPlan(
        organization_id=user.organization_id,
        name=data.name.strip(),
        monthly_amount=data.monthly_amount,
        meals=data.meals,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "name": row.name, "monthly_amount": row.monthly_amount,
            "meals": row.meals}


@router.post("/mess-plans/subscribe")
async def subscribe_mess(
    data: MessAssign,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    plan = (
        await db.execute(
            select(MessPlan).where(
                MessPlan.id == data.plan_id, MessPlan.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not plan:
        raise HTTPException(status_code=404, detail="Mess plan not found")
    existing = (
        await db.execute(
            select(MessSubscription).where(
                MessSubscription.student_id == data.student_id,
                MessSubscription.organization_id == user.organization_id,
            )
        )
    ).scalars().all()
    for old in existing:
        await db.delete(old)
    row = MessSubscription(
        organization_id=user.organization_id, student_id=data.student_id, plan_id=plan.id
    )
    db.add(row)
    await db.commit()
    return {"student_id": data.student_id, "plan_id": plan.id, "replaced": len(existing)}


# ---------------------------------------------------------------------------
# Mess meal attendance
#
# Who ate which meal, on which plan, on which day. Staff mark it by hand; a counter
# reader can post the same rows later with its token, so the shape does not change when
# the hardware arrives.
# ---------------------------------------------------------------------------

NO_READER_MESSAGE = (
    "No mess reader is registered for this plan. Staff can mark meals by hand until a "
    "reader is added."
)


def _hash_token(raw: str) -> str:
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def _now() -> datetime:
    return datetime.now(timezone.utc)


class MealEntry(BaseModel):
    student_id: int
    status: str = Field(pattern="^(served|absent)$")


class MealMarkIn(BaseModel):
    plan_id: int
    meal: str = Field(min_length=1, max_length=30)
    meal_date: Optional[date] = None
    entries: List[MealEntry] = Field(default_factory=list)


class MealScanIn(BaseModel):
    admission_number: Optional[str] = Field(default=None, max_length=40)
    student_id: Optional[int] = None
    meal: str = Field(min_length=1, max_length=30)
    meal_date: Optional[date] = None
    status: str = Field(default="served", pattern="^(served|absent)$")


class ReaderIn(BaseModel):
    label: str = Field(min_length=1, max_length=120)


async def _plan(db: AsyncSession, org_id: int, plan_id: int) -> MessPlan:
    row = await db.get(MessPlan, plan_id)
    if not row or row.organization_id != org_id:
        raise HTTPException(status_code=404, detail="Mess plan not found")
    return row


@router.get("/mess-attendance")
async def mess_attendance_sheet(
    plan_id: int,
    meal: str,
    meal_date: Optional[date] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The meal sheet: every subscriber on the plan and whether they were served."""
    await _plan(db, user.organization_id, plan_id)
    day = meal_date or date.today()
    subscribers = (
        await db.execute(
            select(MessSubscription).where(
                MessSubscription.organization_id == user.organization_id,
                MessSubscription.plan_id == plan_id,
            )
        )
    ).scalars().all()
    marks = {
        row.student_id: row
        for row in (
            await db.execute(
                select(MessMealAttendance).where(
                    MessMealAttendance.organization_id == user.organization_id,
                    MessMealAttendance.plan_id == plan_id,
                    MessMealAttendance.meal_date == day,
                    MessMealAttendance.meal == meal,
                )
            )
        ).scalars().all()
    }
    rows = []
    counts = {"served": 0, "absent": 0, "unmarked": 0}
    for sub in subscribers:
        student = await db.get(StudentProfile, sub.student_id)
        learner = await db.get(User, student.user_id) if student else None
        mark = marks.get(sub.student_id)
        status = mark.status if mark else "unmarked"
        counts[status] = counts.get(status, 0) + 1
        rows.append({
            "student_id": sub.student_id,
            "student_name": learner.full_name if learner else None,
            "admission_number": student.admission_number if student else None,
            "status": status,
            "source": mark.source if mark else None,
            "marked_at": mark.marked_at if mark else None,
        })
    return {
        "plan_id": plan_id,
        "meal": meal,
        "date": str(day),
        "students": rows,
        "counts": counts,
    }


@router.post("/mess-attendance")
async def mark_mess_attendance(
    data: MealMarkIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Staff mark a meal for a list of students. A repeat mark replaces the earlier status."""
    if not data.entries:
        raise HTTPException(status_code=422, detail="Send at least one student")
    await _plan(db, user.organization_id, data.plan_id)
    day = data.meal_date or date.today()
    written = []
    for entry in data.entries:
        student = await db.get(StudentProfile, entry.student_id)
        if not student or student.organization_id != user.organization_id:
            raise HTTPException(status_code=404, detail=f"Student {entry.student_id} not found")
        row = (
            await db.execute(
                select(MessMealAttendance).where(
                    MessMealAttendance.organization_id == user.organization_id,
                    MessMealAttendance.student_id == entry.student_id,
                    MessMealAttendance.meal_date == day,
                    MessMealAttendance.meal == data.meal,
                )
            )
        ).scalar_one_or_none()
        if row is None:
            row = MessMealAttendance(
                organization_id=user.organization_id,
                plan_id=data.plan_id,
                student_id=entry.student_id,
                meal_date=day,
                meal=data.meal,
                source="staff",
            )
            db.add(row)
        row.status = entry.status
        row.marked_by = user.id
        row.marked_at = _now()
        written.append(entry.student_id)
    await record_activity(
        db, user.organization_id, user.id, "hostel.mess_meal_marked",
        entity_type="mess_plan", entity_id=data.plan_id,
        details={"date": str(day), "meal": data.meal, "students": written},
    )
    await db.commit()
    return {"date": str(day), "meal": data.meal, "marked": written}


@router.post("/mess-plans/{plan_id}/readers", status_code=201)
async def add_mess_reader(
    plan_id: int,
    data: ReaderIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Registers a counter reader and returns its token once. Only the hash is kept."""
    await _plan(db, user.organization_id, plan_id)
    raw = "efm_" + secrets.token_urlsafe(24)
    reader = MessReader(
        organization_id=user.organization_id,
        plan_id=plan_id,
        label=data.label.strip(),
        token_hash=_hash_token(raw),
        token_hint=raw[-4:],
    )
    db.add(reader)
    await db.flush()
    await record_activity(
        db, user.organization_id, user.id, "hostel.mess_reader_created",
        entity_type="mess_plan", entity_id=plan_id,
        details={"label": reader.label},
    )
    await db.commit()
    return {
        "id": reader.id,
        "plan_id": plan_id,
        "label": reader.label,
        "token": raw,
        "note": "Copy this token now. It is not shown again; only its hash is stored.",
    }


@router.get("/mess-plans/{plan_id}/readers")
async def list_mess_readers(
    plan_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    await _plan(db, user.organization_id, plan_id)
    rows = (
        await db.execute(
            select(MessReader)
            .where(
                MessReader.organization_id == user.organization_id,
                MessReader.plan_id == plan_id,
            )
            .order_by(MessReader.id)
        )
    ).scalars().all()
    return [
        {
            "id": r.id,
            "label": r.label,
            "token_hint": r.token_hint,
            "last_seen_at": r.last_seen_at,
            "is_active": bool(r.is_active),
        }
        for r in rows
    ]


@router.post("/mess-attendance/reader")
async def mess_attendance_reader(
    data: MealScanIn,
    x_mess_token: Optional[str] = Header(default=None),
    db: AsyncSession = Depends(get_db),
):
    """One scan from a counter reader. Unused until a reader is registered for the plan."""
    if not x_mess_token:
        raise HTTPException(status_code=401, detail=NO_READER_MESSAGE)
    reader = (
        await db.execute(
            select(MessReader).where(
                MessReader.token_hash == _hash_token(x_mess_token.strip()),
                MessReader.is_active == True,
            )
        )
    ).scalar_one_or_none()
    if not reader:
        raise HTTPException(status_code=401, detail="Unknown mess reader token")
    student = None
    if data.student_id is not None:
        student = await db.get(StudentProfile, data.student_id)
    elif data.admission_number:
        student = (
            await db.execute(
                select(StudentProfile).where(
                    StudentProfile.organization_id == reader.organization_id,
                    StudentProfile.admission_number == data.admission_number,
                )
            )
        ).scalar_one_or_none()
    if not student or student.organization_id != reader.organization_id:
        raise HTTPException(status_code=404, detail="Student not found for that scan")
    day = data.meal_date or date.today()
    row = (
        await db.execute(
            select(MessMealAttendance).where(
                MessMealAttendance.organization_id == reader.organization_id,
                MessMealAttendance.student_id == student.id,
                MessMealAttendance.meal_date == day,
                MessMealAttendance.meal == data.meal,
            )
        )
    ).scalar_one_or_none()
    if row is None:
        row = MessMealAttendance(
            organization_id=reader.organization_id,
            plan_id=reader.plan_id,
            student_id=student.id,
            meal_date=day,
            meal=data.meal,
            source="reader",
        )
        db.add(row)
    row.status = data.status
    row.source = "reader"
    row.reader_id = reader.id
    row.marked_at = _now()
    reader.last_seen_at = _now()
    await db.commit()
    return {"student_id": student.id, "meal": data.meal, "date": str(day),
            "status": data.status}


@router.delete("/mess-plans/{plan_id}")
async def delete_mess_plan(
    plan_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Removes a mess plan and its readers. Refused once a boarder is on it or a meal is
    recorded against it, because that record is the kitchen's account of who was fed."""
    plan = await _plan(db, user.organization_id, plan_id)
    subscribers = (
        await db.execute(
            select(func.count(MessSubscription.id)).where(
                MessSubscription.plan_id == plan_id,
                MessSubscription.organization_id == user.organization_id,
            )
        )
    ).scalar_one()
    if subscribers:
        raise HTTPException(
            status_code=409,
            detail=f"{subscribers} boarder(s) are on this plan. Move them first.",
        )
    meals = (
        await db.execute(
            select(func.count(MessMealAttendance.id)).where(
                MessMealAttendance.plan_id == plan_id,
                MessMealAttendance.organization_id == user.organization_id,
            )
        )
    ).scalar_one()
    if meals:
        raise HTTPException(
            status_code=409,
            detail=f"{meals} meal record(s) exist for this plan. Keep the plan, or archive it.",
        )
    readers = (
        await db.execute(select(MessReader).where(MessReader.plan_id == plan_id))
    ).scalars().all()
    for reader in readers:
        await db.delete(reader)
    await record_activity(
        db, user.organization_id, user.id, "hostel.mess_plan_deleted",
        entity_type="mess_plan", entity_id=plan.id,
        details={"name": plan.name, "readers_removed": len(readers)},
    )
    await db.delete(plan)
    await db.commit()
    return {"id": plan_id, "deleted": True, "readers_removed": len(readers)}


@router.delete("/mess-plans/{plan_id}/readers/{reader_id}")
async def delete_mess_reader(
    plan_id: int,
    reader_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Removes a counter reader. Its token stops working at once."""
    row = (
        await db.execute(
            select(MessReader).where(
                MessReader.id == reader_id,
                MessReader.plan_id == plan_id,
                MessReader.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Reader not found on this plan")
    await record_activity(
        db, user.organization_id, user.id, "hostel.mess_reader_deleted",
        entity_type="mess_plan", entity_id=plan_id,
        details={"reader_id": reader_id, "label": row.label},
    )
    await db.delete(row)
    await db.commit()
    return {"id": reader_id, "deleted": True}


@router.patch("/blocks/{block_id}")
async def update_block(
    block_id: int,
    data: BlockUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Rename a block, set its warden or gender, or retire it. Nothing is deleted."""
    block = await _block(db, user.organization_id, block_id)
    if data.name is not None:
        block.name = data.name.strip()
    if data.gender is not None:
        block.gender = data.gender.strip() or None
    if data.warden_user_id is not None:
        warden = await db.get(User, data.warden_user_id)
        if not warden or warden.organization_id != user.organization_id:
            raise HTTPException(status_code=404, detail="Warden not found in this institution")
        block.warden_user_id = data.warden_user_id
    if data.is_active is not None:
        block.is_active = data.is_active
    await db.commit()
    await db.refresh(block)
    return {"id": block.id, "name": block.name, "gender": block.gender,
            "warden_user_id": block.warden_user_id, "is_active": bool(block.is_active)}


@router.patch("/rooms/{room_id}")
async def update_room(
    room_id: int,
    data: RoomUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Correct a room's number or floor. Its beds stay as they are."""
    room = (
        await db.execute(
            select(HostelRoom).where(
                HostelRoom.id == room_id,
                HostelRoom.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not room:
        raise HTTPException(status_code=404, detail="Room not found")
    if data.room_number is not None:
        room.room_number = data.room_number.strip()
    if data.floor is not None:
        room.floor = data.floor.strip() or None
    await db.commit()
    await db.refresh(room)
    return {"id": room.id, "room_number": room.room_number, "floor": room.floor,
            "capacity": room.capacity}
