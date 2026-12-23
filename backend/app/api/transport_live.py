"""Transport, live: where each bus was last seen, and who was on it.

Two ways in. A tracker posts fixes with its own device token, so a bus box needs no staff
login. Staff post by hand while no tracker exists, and staff mark boarding and absence
when there is no gate reader. Every write is audited and nothing here sends anything.
"""
import hashlib
import secrets
from datetime import date, datetime, timezone
from typing import List, Optional

from fastapi import APIRouter, Depends, Header, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import record_activity, require_permission
from app.core.db import get_db
from app.models import (
    StudentProfile,
    TransportAssignment,
    TransportBoarding,
    TransportDevice,
    TransportPosition,
    TransportRoute,
    TransportStop,
    TransportVehicle,
    User,
)

router = APIRouter(prefix="/transport", tags=["Transport Live"])

NO_TRACKER_MESSAGE = (
    "No tracker is registered for this bus. Add one under transport devices to post "
    "positions automatically; until then staff can post a position by hand."
)
NO_READER_MESSAGE = (
    "No gate reader is registered for this bus. Staff can mark boarding by hand until a "
    "reader is added under transport devices."
)


def _hash(raw: str) -> str:
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def _now() -> datetime:
    return datetime.now(timezone.utc)


class DeviceIn(BaseModel):
    label: str = Field(min_length=1, max_length=120)
    vehicle_id: Optional[int] = None
    kind: str = Field(default="tracker", pattern="^(tracker|gate_reader)$")


class PositionIn(BaseModel):
    vehicle_id: int
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)
    speed_kph: Optional[float] = Field(default=None, ge=0, le=200)
    heading_deg: Optional[float] = Field(default=None, ge=0, le=360)
    accuracy_m: Optional[float] = Field(default=None, ge=0)
    recorded_at: Optional[datetime] = None


class BeaconIn(BaseModel):
    student_id: Optional[int] = None
    student_code: Optional[str] = Field(default=None, max_length=40)
    vehicle_id: Optional[int] = None
    direction: str = Field(default="pickup", pattern="^(pickup|drop)$")
    trip_date: Optional[date] = None


class BoardingEntry(BaseModel):
    student_id: int
    status: str = Field(pattern="^(boarded|dropped|absent)$")


class BoardingIn(BaseModel):
    trip_date: Optional[date] = None
    direction: str = Field(default="pickup", pattern="^(pickup|drop)$")
    vehicle_id: Optional[int] = None
    entries: List[BoardingEntry] = Field(default_factory=list)


async def _vehicle(db: AsyncSession, org_id: int, vehicle_id: int) -> TransportVehicle:
    row = await db.get(TransportVehicle, vehicle_id)
    if not row or row.organization_id != org_id:
        raise HTTPException(status_code=404, detail="Vehicle not found")
    return row


async def _device_by_token(
    db: AsyncSession, token: str, kind: str
) -> TransportDevice:
    row = (
        await db.execute(
            select(TransportDevice).where(
                TransportDevice.token_hash == _hash(token.strip()),
                TransportDevice.is_active == True,
            )
        )
    ).scalar_one_or_none()
    if not row or row.kind != kind:
        raise HTTPException(status_code=401, detail="Unknown device token")
    return row


@router.post("/devices", status_code=201)
async def add_device(
    data: DeviceIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Makes a device and returns its token once. Only the hash is kept."""
    if data.vehicle_id is not None:
        await _vehicle(db, user.organization_id, data.vehicle_id)
    raw = "eft_" + secrets.token_urlsafe(24)
    device = TransportDevice(
        organization_id=user.organization_id,
        vehicle_id=data.vehicle_id,
        label=data.label.strip(),
        kind=data.kind,
        token_hash=_hash(raw),
        token_hint=raw[-4:],
    )
    db.add(device)
    await db.flush()
    await record_activity(
        db, user.organization_id, user.id, "transport.device_created",
        entity_type="transport_device", entity_id=device.id,
        details={"label": device.label, "kind": device.kind, "vehicle_id": device.vehicle_id},
    )
    await db.commit()
    return {
        "id": device.id,
        "label": device.label,
        "kind": device.kind,
        "token": raw,
        "note": "Copy this token now. It is not shown again; only its hash is stored.",
    }


@router.get("/devices")
async def list_devices(
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.execute(
            select(TransportDevice)
            .where(TransportDevice.organization_id == user.organization_id)
            .order_by(TransportDevice.id)
        )
    ).scalars().all()
    return [
        {
            "id": d.id,
            "label": d.label,
            "kind": d.kind,
            "vehicle_id": d.vehicle_id,
            "token_hint": d.token_hint,
            "last_seen_at": d.last_seen_at,
            "is_active": bool(d.is_active),
        }
        for d in rows
    ]


@router.post("/positions")
async def post_position(
    data: PositionIn,
    x_transport_token: Optional[str] = Header(default=None),
    db: AsyncSession = Depends(get_db),
):
    """A tracker posts its fix here with its token. No staff login is needed."""
    if not x_transport_token:
        raise HTTPException(status_code=401, detail="Send the device token in X-Transport-Token")
    device = await _device_by_token(db, x_transport_token, "tracker")
    vehicle = await _vehicle(db, device.organization_id, data.vehicle_id)
    if device.vehicle_id and device.vehicle_id != vehicle.id:
        raise HTTPException(status_code=403, detail="That token belongs to another bus")
    position = TransportPosition(
        organization_id=device.organization_id,
        vehicle_id=vehicle.id,
        device_id=device.id,
        latitude=data.latitude,
        longitude=data.longitude,
        speed_kph=data.speed_kph,
        heading_deg=data.heading_deg,
        accuracy_m=data.accuracy_m,
        recorded_at=data.recorded_at or _now(),
        source="tracker",
    )
    db.add(position)
    device.last_seen_at = _now()
    await db.commit()
    return {"recorded": True, "vehicle_id": vehicle.id, "recorded_at": position.recorded_at}


@router.post("/positions/manual")
async def post_position_by_hand(
    data: PositionIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Staff post a fix by hand, so the map works before any tracker exists."""
    vehicle = await _vehicle(db, user.organization_id, data.vehicle_id)
    position = TransportPosition(
        organization_id=user.organization_id,
        vehicle_id=vehicle.id,
        latitude=data.latitude,
        longitude=data.longitude,
        speed_kph=data.speed_kph,
        heading_deg=data.heading_deg,
        accuracy_m=data.accuracy_m,
        recorded_at=data.recorded_at or _now(),
        source="staff",
        marked_by=user.id,
    )
    db.add(position)
    await record_activity(
        db, user.organization_id, user.id, "transport.position_manual",
        entity_type="transport_vehicle", entity_id=vehicle.id,
        details={"latitude": data.latitude, "longitude": data.longitude},
    )
    await db.commit()
    return {"recorded": True, "vehicle_id": vehicle.id, "recorded_at": position.recorded_at}


def _position_out(row: TransportPosition) -> dict:
    age = None
    if row.recorded_at is not None:
        recorded = row.recorded_at
        if recorded.tzinfo is None:
            recorded = recorded.replace(tzinfo=timezone.utc)
        age = int((_now() - recorded).total_seconds())
    return {
        "vehicle_id": row.vehicle_id,
        "latitude": row.latitude,
        "longitude": row.longitude,
        "speed_kph": row.speed_kph,
        "heading_deg": row.heading_deg,
        "recorded_at": row.recorded_at,
        "source": row.source,
        "age_seconds": age,
        "stale": bool(age is not None and age > 300),
    }


@router.get("/live")
async def live_positions(
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    """The last known fix for every bus, newest first, with how old each one is."""
    vehicles = (
        await db.execute(
            select(TransportVehicle).where(
                TransportVehicle.organization_id == user.organization_id,
                TransportVehicle.is_active == True,
            )
        )
    ).scalars().all()
    routes = dict(
        (
            await db.execute(
                select(TransportRoute.id, TransportRoute.name).where(
                    TransportRoute.organization_id == user.organization_id
                )
            )
        ).all()
    )
    out = []
    for vehicle in vehicles:
        last = (
            await db.execute(
                select(TransportPosition)
                .where(
                    TransportPosition.organization_id == user.organization_id,
                    TransportPosition.vehicle_id == vehicle.id,
                )
                .order_by(TransportPosition.recorded_at.desc())
                .limit(1)
            )
        ).scalar_one_or_none()
        out.append({
            "vehicle_id": vehicle.id,
            "registration": vehicle.registration,
            "route_id": vehicle.route_id,
            "route_name": routes.get(vehicle.route_id),
            "position": _position_out(last) if last else None,
        })
    return {"vehicles": out, "message": None if any(v["position"] for v in out) else (
        "No bus has reported a position yet. Add a tracker device or post a position by hand."
    )}


@router.get("/vehicles/{vehicle_id}/position")
async def last_position(
    vehicle_id: int,
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    await _vehicle(db, user.organization_id, vehicle_id)
    last = (
        await db.execute(
            select(TransportPosition)
            .where(
                TransportPosition.organization_id == user.organization_id,
                TransportPosition.vehicle_id == vehicle_id,
            )
            .order_by(TransportPosition.recorded_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()
    if not last:
        raise HTTPException(status_code=404, detail=NO_TRACKER_MESSAGE)
    return _position_out(last)


@router.post("/boarding")
async def mark_boarding(
    data: BoardingIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Staff mark who boarded, who was dropped and who did not turn up."""
    if not data.entries:
        raise HTTPException(status_code=422, detail="Send at least one student")
    trip_date = data.trip_date or date.today()
    written = []
    for entry in data.entries:
        student = await db.get(StudentProfile, entry.student_id)
        if not student or student.organization_id != user.organization_id:
            raise HTTPException(status_code=404, detail=f"Student {entry.student_id} not found")
        assignment = (
            await db.execute(
                select(TransportAssignment).where(
                    TransportAssignment.organization_id == user.organization_id,
                    TransportAssignment.student_id == entry.student_id,
                )
            )
        ).scalars().first()
        if not assignment:
            raise HTTPException(
                status_code=422,
                detail=f"Student {entry.student_id} is not on a route",
            )
        row = (
            await db.execute(
                select(TransportBoarding).where(
                    TransportBoarding.organization_id == user.organization_id,
                    TransportBoarding.student_id == entry.student_id,
                    TransportBoarding.trip_date == trip_date,
                    TransportBoarding.direction == data.direction,
                )
            )
        ).scalar_one_or_none()
        if row is None:
            row = TransportBoarding(
                organization_id=user.organization_id,
                student_id=entry.student_id,
                route_id=assignment.route_id,
                vehicle_id=data.vehicle_id or assignment.vehicle_id,
                stop_id=assignment.stop_id,
                trip_date=trip_date,
                direction=data.direction,
                source="staff",
            )
            db.add(row)
        row.status = entry.status
        row.marked_by = user.id
        row.marked_at = _now()
        written.append(entry.student_id)
    await record_activity(
        db, user.organization_id, user.id, "transport.boarding_marked",
        entity_type="transport_route", entity_id=None,
        details={"date": str(trip_date), "direction": data.direction,
                 "students": written},
    )
    await db.commit()
    return {"date": str(trip_date), "direction": data.direction, "marked": written}


@router.post("/boarding/beacon")
async def boarding_beacon(
    data: BeaconIn,
    x_transport_token: Optional[str] = Header(default=None),
    db: AsyncSession = Depends(get_db),
):
    """A gate reader posts one scan with its token. Off until a reader is registered."""
    if not x_transport_token:
        raise HTTPException(status_code=401, detail=NO_READER_MESSAGE)
    device = await _device_by_token(db, x_transport_token, "gate_reader")
    student = None
    if data.student_id is not None:
        student = await db.get(StudentProfile, data.student_id)
    elif data.student_code:
        student = (
            await db.execute(
                select(StudentProfile).where(
                    StudentProfile.organization_id == device.organization_id,
                    StudentProfile.admission_number == data.student_code,
                )
            )
        ).scalar_one_or_none()
    if not student or student.organization_id != device.organization_id:
        raise HTTPException(status_code=404, detail="Student not found for that scan")
    assignment = (
        await db.execute(
            select(TransportAssignment).where(
                TransportAssignment.organization_id == device.organization_id,
                TransportAssignment.student_id == student.id,
            )
        )
    ).scalars().first()
    if not assignment:
        raise HTTPException(status_code=422, detail="That student is not on a route")
    trip_date = data.trip_date or date.today()
    row = (
        await db.execute(
            select(TransportBoarding).where(
                TransportBoarding.organization_id == device.organization_id,
                TransportBoarding.student_id == student.id,
                TransportBoarding.trip_date == trip_date,
                TransportBoarding.direction == data.direction,
            )
        )
    ).scalar_one_or_none()
    status = "boarded" if data.direction == "pickup" else "dropped"
    if row is None:
        row = TransportBoarding(
            organization_id=device.organization_id,
            student_id=student.id,
            route_id=assignment.route_id,
            vehicle_id=data.vehicle_id or assignment.vehicle_id,
            stop_id=assignment.stop_id,
            trip_date=trip_date,
            direction=data.direction,
            source="reader",
            device_id=device.id,
        )
        db.add(row)
    row.status = status
    row.source = "reader"
    row.device_id = device.id
    row.marked_at = _now()
    device.last_seen_at = _now()
    await db.commit()
    return {"student_id": student.id, "status": status, "date": str(trip_date),
            "direction": data.direction}


@router.get("/routes/{route_id}/trip")
async def trip_sheet(
    route_id: int,
    trip_date: Optional[date] = None,
    direction: str = "pickup",
    user: User = Depends(require_permission("students.view")),
    db: AsyncSession = Depends(get_db),
):
    """The trip sheet: every rider on the route, and whether they are accounted for."""
    route = await db.get(TransportRoute, route_id)
    if not route or route.organization_id != user.organization_id:
        raise HTTPException(status_code=404, detail="Route not found")
    if direction not in ("pickup", "drop"):
        raise HTTPException(status_code=422, detail="direction must be pickup or drop")
    day = trip_date or date.today()
    assignments = (
        await db.execute(
            select(TransportAssignment).where(
                TransportAssignment.organization_id == user.organization_id,
                TransportAssignment.route_id == route_id,
            )
        )
    ).scalars().all()
    rows = []
    counts = {"boarded": 0, "dropped": 0, "absent": 0, "unmarked": 0}
    for assignment in assignments:
        student = await db.get(StudentProfile, assignment.student_id)
        learner = await db.get(User, student.user_id) if student else None
        stop = await db.get(TransportStop, assignment.stop_id) if assignment.stop_id else None
        marked = (
            await db.execute(
                select(TransportBoarding).where(
                    TransportBoarding.organization_id == user.organization_id,
                    TransportBoarding.student_id == assignment.student_id,
                    TransportBoarding.trip_date == day,
                    TransportBoarding.direction == direction,
                )
            )
        ).scalar_one_or_none()
        status = marked.status if marked else "unmarked"
        counts[status] = counts.get(status, 0) + 1
        rows.append({
            "student_id": assignment.student_id,
            "student_name": learner.full_name if learner else None,
            "admission_number": student.admission_number if student else None,
            "stop": stop.name if stop else None,
            "vehicle_id": assignment.vehicle_id,
            "status": status,
            "source": marked.source if marked else None,
            "marked_at": marked.marked_at if marked else None,
        })
    return {
        "route_id": route.id,
        "route_name": route.name,
        "date": str(day),
        "direction": direction,
        "riders": rows,
        "counts": counts,
    }
