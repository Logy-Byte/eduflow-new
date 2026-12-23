"""Transport: routes, stops, vehicles and who rides where.

A route is a bus run with its stops in order. A vehicle is the bus on that run. An
assignment places one student on a route, at a stop, in one or both directions.
"""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, record_activity, require_permission
from app.core.db import get_db
from app.models import (
    StudentProfile,
    TransportAssignment,
    TransportRoute,
    TransportStop,
    TransportVehicle,
    User,
)

router = APIRouter(prefix="/transport", tags=["Transport"])


class RouteCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    code: Optional[str] = Field(default=None, max_length=30)
    start_point: Optional[str] = Field(default=None, max_length=150)
    end_point: Optional[str] = Field(default=None, max_length=150)
    campus_id: Optional[int] = None
    monthly_fee: float = Field(default=0, ge=0)


class StopCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    sequence: int = Field(default=1, ge=1, le=200)
    pickup_time: Optional[str] = Field(default=None, max_length=10)
    drop_time: Optional[str] = Field(default=None, max_length=10)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    monthly_fee: Optional[float] = Field(default=None, ge=0)


class VehicleCreate(BaseModel):
    registration: str = Field(min_length=1, max_length=30)
    capacity: int = Field(default=40, ge=1, le=200)
    route_id: Optional[int] = None
    driver_name: Optional[str] = Field(default=None, max_length=120)
    driver_phone: Optional[str] = Field(default=None, max_length=40)
    attendant_name: Optional[str] = Field(default=None, max_length=120)


class AssignmentCreate(BaseModel):
    student_id: int
    route_id: int
    stop_id: Optional[int] = None
    vehicle_id: Optional[int] = None
    direction: str = "both"


class RouteUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=1, max_length=120)
    code: Optional[str] = Field(default=None, max_length=30)
    start_point: Optional[str] = Field(default=None, max_length=150)
    end_point: Optional[str] = Field(default=None, max_length=150)
    monthly_fee: Optional[float] = Field(default=None, ge=0)
    is_active: Optional[bool] = None


class StopUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=1, max_length=120)
    sequence: Optional[int] = Field(default=None, ge=1, le=200)
    pickup_time: Optional[str] = Field(default=None, max_length=10)
    drop_time: Optional[str] = Field(default=None, max_length=10)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    monthly_fee: Optional[float] = Field(default=None, ge=0)


class VehicleUpdate(BaseModel):
    registration: Optional[str] = Field(default=None, min_length=1, max_length=30)
    capacity: Optional[int] = Field(default=None, ge=1, le=200)
    route_id: Optional[int] = None
    driver_name: Optional[str] = Field(default=None, max_length=120)
    driver_phone: Optional[str] = Field(default=None, max_length=40)
    attendant_name: Optional[str] = Field(default=None, max_length=120)


async def _vehicle(db: AsyncSession, org_id: int, vehicle_id: int) -> TransportVehicle:
    row = (
        await db.execute(
            select(TransportVehicle).where(
                TransportVehicle.id == vehicle_id,
                TransportVehicle.organization_id == org_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Vehicle not found")
    return row


async def _route(db: AsyncSession, org_id: int, route_id: int) -> TransportRoute:
    row = (
        await db.execute(
            select(TransportRoute).where(
                TransportRoute.id == route_id, TransportRoute.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Route not found")
    return row


def _route_row(r: TransportRoute, stop_count: int = 0, rider_count: int = 0) -> dict:
    return {
        "id": r.id,
        "name": r.name,
        "code": r.code,
        "start_point": r.start_point,
        "end_point": r.end_point,
        "is_active": bool(r.is_active),
        "monthly_fee": getattr(r, "monthly_fee", 0) or 0,
        "stop_count": stop_count,
        "rider_count": rider_count,
    }


@router.get("/routes")
async def list_routes(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rows = (
        await db.execute(
            select(TransportRoute)
            .where(
                TransportRoute.organization_id == user.organization_id,
                TransportRoute.is_active.is_(True),
            )
            .order_by(TransportRoute.name)
        )
    ).scalars().all()
    stops = dict(
        (
            await db.execute(
                select(TransportStop.route_id, func.count(TransportStop.id))
                .where(TransportStop.organization_id == user.organization_id)
                .group_by(TransportStop.route_id)
            )
        ).all()
    )
    riders = dict(
        (
            await db.execute(
                select(TransportAssignment.route_id, func.count(TransportAssignment.id))
                .where(TransportAssignment.organization_id == user.organization_id)
                .group_by(TransportAssignment.route_id)
            )
        ).all()
    )
    return [_route_row(r, stops.get(r.id, 0), riders.get(r.id, 0)) for r in rows]


@router.post("/routes")
async def create_route(
    data: RouteCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = TransportRoute(
        organization_id=user.organization_id,
        campus_id=data.campus_id,
        name=data.name.strip(),
        code=data.code,
        start_point=data.start_point,
        end_point=data.end_point,
        monthly_fee=data.monthly_fee,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _route_row(row)


@router.get("/routes/{route_id}")
async def route_detail(
    route_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = await _route(db, user.organization_id, route_id)
    stops = (
        await db.execute(
            select(TransportStop)
            .where(TransportStop.route_id == row.id)
            .order_by(TransportStop.sequence)
        )
    ).scalars().all()
    vehicles = (
        await db.execute(
            select(TransportVehicle).where(
                TransportVehicle.route_id == row.id,
                TransportVehicle.organization_id == user.organization_id,
            )
        )
    ).scalars().all()
    riders = (
        await db.execute(
            select(TransportAssignment, StudentProfile, User)
            .join(StudentProfile, TransportAssignment.student_id == StudentProfile.id)
            .join(User, StudentProfile.user_id == User.id)
            .where(TransportAssignment.route_id == row.id)
        )
    ).all()
    return {
        **_route_row(row, len(stops), len(riders)),
        "stops": [
            {
                "id": s.id,
                "name": s.name,
                "sequence": s.sequence,
                "pickup_time": s.pickup_time,
                "drop_time": s.drop_time,
                "latitude": s.latitude,
                "longitude": s.longitude,
            }
            for s in stops
        ],
        "vehicles": [
            {
                "id": v.id,
                "registration": v.registration,
                "capacity": v.capacity,
                "driver_name": v.driver_name,
                "driver_phone": v.driver_phone,
                "attendant_name": v.attendant_name,
            }
            for v in vehicles
        ],
        "riders": [
            {
                "student_id": sp.id,
                "full_name": u.full_name,
                "stop_id": a.stop_id,
                "direction": a.direction,
            }
            for a, sp, u in riders
        ],
    }


@router.post("/routes/{route_id}/stops")
async def add_stop(
    route_id: int,
    data: StopCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    route = await _route(db, user.organization_id, route_id)
    row = TransportStop(
        organization_id=user.organization_id,
        route_id=route.id,
        name=data.name.strip(),
        sequence=data.sequence,
        pickup_time=data.pickup_time,
        drop_time=data.drop_time,
        latitude=data.latitude,
        longitude=data.longitude,
        monthly_fee=data.monthly_fee,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "route_id": row.route_id, "name": row.name, "sequence": row.sequence,
            "monthly_fee": row.monthly_fee}


@router.delete("/routes/{route_id}/stops/{stop_id}")
async def remove_stop(
    route_id: int,
    stop_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(TransportStop).where(
                TransportStop.id == stop_id,
                TransportStop.route_id == route_id,
                TransportStop.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Stop not found on this route")
    riding = (
        await db.execute(
            select(func.count(TransportAssignment.id)).where(TransportAssignment.stop_id == stop_id)
        )
    ).scalar_one()
    if riding:
        raise HTTPException(
            status_code=409,
            detail=f"{riding} student(s) use this stop. Move them to another stop first.",
        )
    await db.delete(row)
    await db.commit()
    return {"id": stop_id, "deleted": True}


@router.get("/vehicles")
async def list_vehicles(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rows = (
        await db.execute(
            select(TransportVehicle)
            .where(
                TransportVehicle.organization_id == user.organization_id,
                TransportVehicle.is_active.is_(True),
            )
            .order_by(TransportVehicle.registration)
        )
    ).scalars().all()
    return [
        {
            "id": v.id,
            "registration": v.registration,
            "capacity": v.capacity,
            "route_id": v.route_id,
            "driver_name": v.driver_name,
            "driver_phone": v.driver_phone,
            "attendant_name": v.attendant_name,
        }
        for v in rows
    ]


@router.post("/vehicles")
async def create_vehicle(
    data: VehicleCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.route_id is not None:
        await _route(db, user.organization_id, data.route_id)
    row = TransportVehicle(
        organization_id=user.organization_id,
        route_id=data.route_id,
        registration=data.registration.strip().upper(),
        capacity=data.capacity,
        driver_name=data.driver_name,
        driver_phone=data.driver_phone,
        attendant_name=data.attendant_name,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "registration": row.registration, "capacity": row.capacity,
            "route_id": row.route_id}


@router.post("/assignments")
async def assign_student(
    data: AssignmentCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Put a student on a route. One live assignment per student per direction: a new
    one replaces the old, so a child is never booked on two buses."""
    if data.direction not in ("pickup", "drop", "both"):
        raise HTTPException(status_code=422, detail="direction must be pickup, drop or both")
    route = await _route(db, user.organization_id, data.route_id)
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
    if data.stop_id is not None:
        stop = (
            await db.execute(
                select(TransportStop).where(
                    TransportStop.id == data.stop_id, TransportStop.route_id == route.id
                )
            )
        ).scalar_one_or_none()
        if not stop:
            raise HTTPException(status_code=422, detail="That stop is not on this route")
    if data.vehicle_id is not None:
        vehicle = (
            await db.execute(
                select(TransportVehicle).where(
                    TransportVehicle.id == data.vehicle_id,
                    TransportVehicle.organization_id == user.organization_id,
                )
            )
        ).scalar_one_or_none()
        if not vehicle:
            raise HTTPException(status_code=422, detail="vehicle_id does not exist in this institution")
        onboard = (
            await db.execute(
                select(func.count(TransportAssignment.id)).where(
                    TransportAssignment.vehicle_id == data.vehicle_id,
                    TransportAssignment.student_id != data.student_id,
                )
            )
        ).scalar_one()
        if onboard >= (vehicle.capacity or 0):
            raise HTTPException(
                status_code=409,
                detail=f"{vehicle.registration} is full ({vehicle.capacity} seats)",
            )

    existing = (
        await db.execute(
            select(TransportAssignment).where(
                TransportAssignment.student_id == data.student_id,
                TransportAssignment.organization_id == user.organization_id,
            )
        )
    ).scalars().all()
    for old in existing:
        await db.delete(old)
    row = TransportAssignment(
        organization_id=user.organization_id,
        student_id=data.student_id,
        route_id=route.id,
        stop_id=data.stop_id,
        vehicle_id=data.vehicle_id,
        direction=data.direction,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "student_id": row.student_id,
        "route_id": row.route_id,
        "stop_id": row.stop_id,
        "vehicle_id": row.vehicle_id,
        "direction": row.direction,
        "replaced": len(existing),
    }


@router.get("/assignments")
async def list_assignments(
    route_id: Optional[int] = None,
    student_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    from app.api.deps import has_any_permission, own_student_ids

    query = select(TransportAssignment).where(
        TransportAssignment.organization_id == user.organization_id
    )
    if route_id:
        query = query.where(TransportAssignment.route_id == route_id)
    if student_id:
        query = query.where(TransportAssignment.student_id == student_id)
    if not has_any_permission(user, "students.manage", "students.view"):
        own = await own_student_ids(db, user)
        query = query.where(TransportAssignment.student_id.in_(own or {-1}))
    rows = (
        await db.execute(
            query.join(StudentProfile, TransportAssignment.student_id == StudentProfile.id)
            .join(User, StudentProfile.user_id == User.id)
            .add_columns(User.full_name)
            .order_by(User.full_name)
        )
    ).all()
    routes = dict(
        (
            await db.execute(
                select(TransportRoute.id, TransportRoute.name).where(
                    TransportRoute.organization_id == user.organization_id
                )
            )
        ).all()
    )
    stops = dict(
        (
            await db.execute(
                select(TransportStop.id, TransportStop.name).where(
                    TransportStop.organization_id == user.organization_id
                )
            )
        ).all()
    )
    return [
        {
            "id": r.id,
            "student_id": r.student_id,
            "student_name": full_name,
            "route_id": r.route_id,
            "route_name": routes.get(r.route_id),
            "stop_id": r.stop_id,
            "stop_name": stops.get(r.stop_id),
            "vehicle_id": r.vehicle_id,
            "direction": r.direction,
        }
        for r, full_name in rows
    ]


@router.delete("/assignments/{assignment_id}")
async def remove_assignment(
    assignment_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(TransportAssignment).where(
                TransportAssignment.id == assignment_id,
                TransportAssignment.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Assignment not found")
    await db.delete(row)
    await db.commit()
    return {"id": assignment_id, "removed": True}


@router.delete("/routes/{route_id}")
async def delete_route(
    route_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Removes a route and its stops. Refused while a bus or a rider still uses it."""
    route = await _route(db, user.organization_id, route_id)
    buses = (
        await db.execute(
            select(func.count(TransportVehicle.id)).where(
                TransportVehicle.route_id == route_id,
                TransportVehicle.organization_id == user.organization_id,
            )
        )
    ).scalar_one()
    if buses:
        raise HTTPException(
            status_code=409,
            detail=f"{buses} bus(es) are on this route. Move or delete them first.",
        )
    riders = (
        await db.execute(
            select(func.count(TransportAssignment.id)).where(
                TransportAssignment.route_id == route_id,
                TransportAssignment.organization_id == user.organization_id,
            )
        )
    ).scalar_one()
    if riders:
        raise HTTPException(
            status_code=409,
            detail=f"{riders} student(s) ride this route. Move them first.",
        )
    stops = (
        await db.execute(
            select(TransportStop).where(TransportStop.route_id == route_id)
        )
    ).scalars().all()
    for stop in stops:
        await db.delete(stop)
    from app.api.deps import record_activity

    await record_activity(
        db, user.organization_id, user.id, "transport.route_deleted",
        entity_type="transport_route", entity_id=route.id,
        details={"name": route.name, "stops": len(stops)},
    )
    await db.delete(route)
    await db.commit()
    return {"id": route_id, "deleted": True, "stops_removed": len(stops)}


@router.delete("/vehicles/{vehicle_id}")
async def delete_vehicle(
    vehicle_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Removes a bus, its trackers and their fixes. Refused while a rider is on it."""
    vehicle = await _vehicle(db, user.organization_id, vehicle_id)
    riders = (
        await db.execute(
            select(func.count(TransportAssignment.id)).where(
                TransportAssignment.vehicle_id == vehicle_id,
                TransportAssignment.organization_id == user.organization_id,
            )
        )
    ).scalar_one()
    if riders:
        raise HTTPException(
            status_code=409,
            detail=f"{riders} student(s) are on this bus. Move them first.",
        )
    from app.api.deps import record_activity
    from app.models import TransportBoarding, TransportDevice, TransportPosition

    # Boarding records are attendance: they stay, and stop naming a bus that is gone.
    for boarding in (
        await db.execute(
            select(TransportBoarding).where(TransportBoarding.vehicle_id == vehicle_id)
        )
    ).scalars().all():
        boarding.vehicle_id = None
    devices = (
        await db.execute(
            select(TransportDevice).where(TransportDevice.vehicle_id == vehicle_id)
        )
    ).scalars().all()
    for device in devices:
        await db.delete(device)
    positions = (
        await db.execute(
            select(TransportPosition).where(TransportPosition.vehicle_id == vehicle_id)
        )
    ).scalars().all()
    for position in positions:
        await db.delete(position)
    await db.flush()
    await record_activity(
        db, user.organization_id, user.id, "transport.vehicle_deleted",
        entity_type="transport_vehicle", entity_id=vehicle.id,
        details={"registration": vehicle.registration, "devices": len(devices),
                 "positions": len(positions)},
    )
    await db.delete(vehicle)
    await db.commit()
    return {"id": vehicle_id, "deleted": True, "devices_removed": len(devices),
            "positions_removed": len(positions)}


@router.delete("/devices/{device_id}")
async def delete_device(
    device_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Removes a tracker or gate reader. Its token stops working at once."""
    from app.models import TransportDevice

    row = (
        await db.execute(
            select(TransportDevice).where(
                TransportDevice.id == device_id,
                TransportDevice.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Device not found")
    from app.api.deps import record_activity
    from app.models import TransportBoarding, TransportPosition

    # Fixes and scans keep their place in the record; they just stop naming a device that
    # is gone. Without this the foreign key holds the device in place and the delete fails.
    for position in (
        await db.execute(
            select(TransportPosition).where(TransportPosition.device_id == row.id)
        )
    ).scalars().all():
        position.device_id = None
    for boarding in (
        await db.execute(
            select(TransportBoarding).where(TransportBoarding.device_id == row.id)
        )
    ).scalars().all():
        boarding.device_id = None
    await record_activity(
        db, user.organization_id, user.id, "transport.device_deleted",
        entity_type="transport_device", entity_id=row.id,
        details={"label": row.label, "kind": row.kind},
    )
    await db.delete(row)
    await db.commit()
    return {"id": device_id, "deleted": True}


@router.patch("/routes/{route_id}")
async def update_route(
    route_id: int,
    data: RouteUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Rename a route, change its fee, or retire it. Nothing is deleted here."""
    row = await _route(db, user.organization_id, route_id)
    changed = {}
    if data.name is not None:
        row.name = data.name.strip()
        changed["name"] = row.name
    if data.code is not None:
        row.code = data.code.strip() or None
        changed["code"] = row.code
    if data.start_point is not None:
        row.start_point = data.start_point.strip() or None
        changed["start_point"] = row.start_point
    if data.end_point is not None:
        row.end_point = data.end_point.strip() or None
        changed["end_point"] = row.end_point
    if data.monthly_fee is not None:
        row.monthly_fee = data.monthly_fee
        changed["monthly_fee"] = row.monthly_fee
    if data.is_active is not None:
        row.is_active = data.is_active
        changed["is_active"] = row.is_active
    if changed:
        await record_activity(
            db, user.organization_id, user.id, "transport.route_updated",
            entity_type="transport_route", entity_id=row.id, details=changed,
        )
    await db.commit()
    await db.refresh(row)
    stops = (
        await db.execute(
            select(func.count(TransportStop.id)).where(TransportStop.route_id == row.id)
        )
    ).scalar_one()
    riders = (
        await db.execute(
            select(func.count(TransportAssignment.id)).where(
                TransportAssignment.route_id == row.id
            )
        )
    ).scalar_one()
    return _route_row(row, stops, riders)


@router.patch("/routes/{route_id}/stops/{stop_id}")
async def update_stop(
    route_id: int,
    stop_id: int,
    data: StopUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Rename a stop, move it in the order, or change its pickup and drop times."""
    await _route(db, user.organization_id, route_id)
    row = (
        await db.execute(
            select(TransportStop).where(
                TransportStop.id == stop_id,
                TransportStop.route_id == route_id,
                TransportStop.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Stop not found on this route")
    changed = {}
    if data.name is not None:
        row.name = data.name.strip()
        changed["name"] = row.name
    if data.sequence is not None:
        row.sequence = data.sequence
        changed["sequence"] = row.sequence
    if data.pickup_time is not None:
        row.pickup_time = data.pickup_time.strip() or None
        changed["pickup_time"] = row.pickup_time
    if data.drop_time is not None:
        row.drop_time = data.drop_time.strip() or None
        changed["drop_time"] = row.drop_time
    if data.latitude is not None:
        row.latitude = data.latitude
        changed["latitude"] = data.latitude
    if data.longitude is not None:
        row.longitude = data.longitude
        changed["longitude"] = data.longitude
    if data.monthly_fee is not None:
        row.monthly_fee = data.monthly_fee
        changed["monthly_fee"] = row.monthly_fee
    if changed:
        await record_activity(
            db, user.organization_id, user.id, "transport.stop_updated",
            entity_type="transport_stop", entity_id=row.id, details=changed,
        )
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "route_id": row.route_id,
        "name": row.name,
        "sequence": row.sequence,
        "pickup_time": row.pickup_time,
        "drop_time": row.drop_time,
        "latitude": row.latitude,
        "longitude": row.longitude,
        "monthly_fee": row.monthly_fee,
    }


@router.patch("/vehicles/{vehicle_id}")
async def update_vehicle(
    vehicle_id: int,
    data: VehicleUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Change a bus: its plate, seats, driver, or the route it runs."""
    row = await _vehicle(db, user.organization_id, vehicle_id)
    if data.route_id is not None:
        await _route(db, user.organization_id, data.route_id)
    changed = {}
    if data.registration is not None:
        row.registration = data.registration.strip().upper()
        changed["registration"] = row.registration
    if data.capacity is not None:
        row.capacity = data.capacity
        changed["capacity"] = row.capacity
    if data.route_id is not None:
        row.route_id = data.route_id
        changed["route_id"] = row.route_id
    if data.driver_name is not None:
        row.driver_name = data.driver_name.strip() or None
        changed["driver_name"] = row.driver_name
    if data.driver_phone is not None:
        row.driver_phone = data.driver_phone.strip() or None
        changed["driver_phone"] = row.driver_phone
    if data.attendant_name is not None:
        row.attendant_name = data.attendant_name.strip() or None
        changed["attendant_name"] = row.attendant_name
    if changed:
        await record_activity(
            db, user.organization_id, user.id, "transport.vehicle_updated",
            entity_type="transport_vehicle", entity_id=row.id, details=changed,
        )
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "registration": row.registration,
        "capacity": row.capacity,
        "route_id": row.route_id,
        "driver_name": row.driver_name,
        "driver_phone": row.driver_phone,
        "attendant_name": row.attendant_name,
    }
