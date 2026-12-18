"""Staff & Support Staff Attendance + Non-Teaching Support Staff Onboarding API."""
from datetime import date, datetime, timezone
from typing import List, Literal, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from pydantic import BaseModel, EmailStr, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, require_any_permission, require_permission
from app.core.db import get_db
from app.core.notifications.comms_service import comms_service
from app.core.security import get_password_hash
from app.models import Role, StaffAttendance, User

router = APIRouter(prefix="/staff-attendance", tags=["Staff & Support Staff Attendance"])

SUPPORT_USER_TYPES = {"support_staff", "staff", "accountant", "librarian", "driver", "security", "clerk", "lab_assistant"}
TEACHING_USER_TYPES = {"teacher", "principal"}


def _staff_category_for(user_obj: User) -> str:
    if (user_obj.user_type or "").lower() in SUPPORT_USER_TYPES:
        return "support"
    return "teaching"


class SupportStaffCreate(BaseModel):
    full_name: str = Field(..., min_length=2, max_length=120)
    email: EmailStr
    password: str = Field(..., min_length=6, max_length=128)
    phone: Optional[str] = Field(default=None, max_length=40)
    role_key: str = Field(default="support_staff")  # support_staff, accountant, librarian
    designation: Optional[str] = Field(default="Support Staff", max_length=100)
    campus_id: Optional[int] = None


class StaffPunchRequest(BaseModel):
    user_id: Optional[int] = None  # admins can punch for a staff member; omit for self check-in/out
    att_date: Optional[date] = None
    shift_name: Optional[str] = None
    remarks: Optional[str] = Field(default=None, max_length=255)


class StaffAttendanceBatchItem(BaseModel):
    user_id: int
    status: Literal["present", "absent", "half_day", "late", "leave", "on_duty"] = "present"
    staff_category: Optional[Literal["teaching", "support"]] = None
    shift_name: Optional[str] = None
    remarks: Optional[str] = Field(default=None, max_length=255)


class StaffAttendanceBatchRequest(BaseModel):
    att_date: Optional[date] = None
    items: List[StaffAttendanceBatchItem]


@router.get("/directory")
async def list_all_staff_directory(
    staff_type: Literal["all", "teaching", "support"] = Query(default="all"),
    user: User = Depends(require_any_permission("attendance.view", "attendance.manage", "payroll.view", "payroll.manage")),
    db: AsyncSession = Depends(get_db),
):
    """List teaching faculty and non-teaching support staff for attendance and salary maintenance."""
    res = await db.execute(
        select(User)
        .options(selectinload(User.role), selectinload(User.campus))
        .where(
            User.organization_id == user.organization_id,
            User.is_active == True,
            User.user_type.notin_(["student", "parent"]),
        )
        .order_by(User.full_name)
    )
    out = []
    for u in res.scalars().all():
        cat = _staff_category_for(u)
        if staff_type != "all" and cat != staff_type:
            continue
        out.append({
            "id": u.id,
            "full_name": u.full_name,
            "email": u.email,
            "phone": u.phone,
            "user_type": u.user_type,
            "staff_category": cat,
            "role_key": u.role.key if u.role else "staff",
            "role_name": u.role.name if u.role else "Staff",
            "campus_id": u.campus_id,
            "campus_name": u.campus.name if u.campus else None,
        })
    return out


@router.post("/support-staff", status_code=201)
async def create_support_staff(
    body: SupportStaffCreate,
    user: User = Depends(require_permission("teachers.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Onboard non-teaching support staff (clerk, driver, security, accountant, lab assistant)."""
    email = body.email.lower().strip()
    dup = (
        await db.execute(
            select(User.id).where(User.organization_id == user.organization_id, User.email == email)
        )
    ).first()
    if dup:
        raise HTTPException(status_code=409, detail="Email already exists in this institution")

    role = (
        await db.execute(
            select(Role).where(Role.organization_id == user.organization_id, Role.key == body.role_key)
        )
    ).scalar_one_or_none()
    if not role:
        role = (
            await db.execute(
                select(Role).where(Role.organization_id == user.organization_id, Role.key == "support_staff")
            )
        ).scalar_one_or_none()
    if not role:
        # Backfill support_staff role for older tenants created before role existed
        from app.core.permissions import DEFAULT_ROLES
        cfg = DEFAULT_ROLES["support_staff"]
        role = Role(
            organization_id=user.organization_id,
            key="support_staff",
            name=cfg["name"],
            description=cfg["description"],
            permissions=cfg["permissions"],
            is_system=True,
        )
        db.add(role)
        await db.flush()

    staff_user = User(
        organization_id=user.organization_id,
        campus_id=body.campus_id or user.campus_id,
        role_id=role.id,
        email=email,
        hashed_password=get_password_hash(body.password),
        full_name=body.full_name.strip(),
        phone=body.phone,
        user_type="support_staff",
        is_active=True,
    )
    db.add(staff_user)
    await db.commit()
    await db.refresh(staff_user)
    return {
        "id": staff_user.id,
        "full_name": staff_user.full_name,
        "email": staff_user.email,
        "phone": staff_user.phone,
        "user_type": staff_user.user_type,
        "staff_category": "support",
        "role_key": role.key,
    }


def _att_out(r: StaffAttendance) -> dict:
    return {
        "id": r.id,
        "user_id": r.user_id,
        "staff_name": r.user.full_name if r.user else None,
        "user_type": r.user.user_type if r.user else None,
        "staff_category": r.staff_category or "teaching",
        "date": str(r.date),
        "shift_name": r.shift_name,
        "check_in": r.check_in.isoformat() if r.check_in else None,
        "check_out": r.check_out.isoformat() if r.check_out else None,
        "status": r.status,
        "total_hours": round(float(r.total_hours or 0.0), 2),
        "remarks": r.remarks,
    }


@router.get("")
async def list_staff_attendance(
    att_date: Optional[date] = None,
    start_date: Optional[date] = None,
    end_date: Optional[date] = None,
    staff_category: Optional[Literal["teaching", "support"]] = None,
    user_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    q = (
        select(StaffAttendance)
        .options(selectinload(StaffAttendance.user))
        .where(StaffAttendance.organization_id == user.organization_id)
    )
    if not has_any_permission(user, "attendance.manage"):
        q = q.where(StaffAttendance.user_id == user.id)
    elif user_id is not None:
        q = q.where(StaffAttendance.user_id == user_id)

    if att_date:
        q = q.where(StaffAttendance.date == att_date)
    else:
        if start_date:
            q = q.where(StaffAttendance.date >= start_date)
        if end_date:
            q = q.where(StaffAttendance.date <= end_date)
    if staff_category:
        q = q.where(StaffAttendance.staff_category == staff_category)

    rows = (await db.execute(q.order_by(StaffAttendance.date.desc(), StaffAttendance.id.desc()))).scalars().all()
    return [_att_out(r) for r in rows]


@router.post("/check-in")
async def staff_check_in(
    body: StaffPunchRequest,
    user: User = Depends(require_permission("attendance.mark")),
    db: AsyncSession = Depends(get_db),
):
    target_user_id = body.user_id or user.id
    if target_user_id != user.id and not has_any_permission(user, "attendance.manage"):
        raise HTTPException(status_code=403, detail="Only attendance managers can punch for another staff member")

    target_user = (
        await db.execute(
            select(User).where(User.id == target_user_id, User.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not target_user or target_user.user_type in ("student", "parent"):
        raise HTTPException(status_code=404, detail="Staff member not found")

    target_date = body.att_date or date.today()
    now = datetime.now(timezone.utc)
    rec = (
        await db.execute(
            select(StaffAttendance).where(
                StaffAttendance.organization_id == user.organization_id,
                StaffAttendance.user_id == target_user.id,
                StaffAttendance.date == target_date,
            )
        )
    ).scalar_one_or_none()

    if rec:
        if not rec.check_in:
            rec.check_in = now
        rec.status = "present"
        rec.shift_name = body.shift_name or rec.shift_name
        rec.remarks = body.remarks or rec.remarks
        rec.marked_by = user.id
    else:
        rec = StaffAttendance(
            organization_id=user.organization_id,
            user_id=target_user.id,
            date=target_date,
            staff_category=_staff_category_for(target_user),
            shift_name=body.shift_name,
            check_in=now,
            status="present",
            remarks=body.remarks,
            marked_by=user.id,
        )
        db.add(rec)
    await db.commit()
    rec = (
        await db.execute(
            select(StaffAttendance).options(selectinload(StaffAttendance.user)).where(StaffAttendance.id == rec.id)
        )
    ).scalar_one()
    return _att_out(rec)


@router.post("/check-out")
async def staff_check_out(
    body: StaffPunchRequest,
    user: User = Depends(require_permission("attendance.mark")),
    db: AsyncSession = Depends(get_db),
):
    target_user_id = body.user_id or user.id
    if target_user_id != user.id and not has_any_permission(user, "attendance.manage"):
        raise HTTPException(status_code=403, detail="Only attendance managers can punch for another staff member")

    target_date = body.att_date or date.today()
    rec = (
        await db.execute(
            select(StaffAttendance)
            .options(selectinload(StaffAttendance.user))
            .where(
                StaffAttendance.organization_id == user.organization_id,
                StaffAttendance.user_id == target_user_id,
                StaffAttendance.date == target_date,
            )
        )
    ).scalar_one_or_none()
    if not rec:
        raise HTTPException(status_code=404, detail="Check-in record not found for today")

    now = datetime.now(timezone.utc)
    rec.check_out = now
    if rec.check_in:
        cin = rec.check_in if rec.check_in.tzinfo else rec.check_in.replace(tzinfo=timezone.utc)
        rec.total_hours = round(max(0.0, (now - cin).total_seconds() / 3600.0), 2)
    if body.remarks:
        rec.remarks = body.remarks
    await db.commit()
    await db.refresh(rec)
    return _att_out(rec)


@router.post("/batch")
async def batch_mark_staff_attendance(
    body: StaffAttendanceBatchRequest,
    background_tasks: BackgroundTasks,
    notify_absent: bool = True,
    notify_channels: str = "email,sms,whatsapp,call",
    user: User = Depends(require_permission("attendance.manage")),
    db: AsyncSession = Depends(get_db),
):
    target_date = body.att_date or date.today()
    user_ids = {item.user_id for item in body.items}
    users_by_id = {}
    if user_ids:
        rows = (
            await db.execute(
                select(User).where(
                    User.id.in_(user_ids),
                    User.organization_id == user.organization_id,
                    User.user_type.notin_(["student", "parent"]),
                )
            )
        ).scalars().all()
        users_by_id = {u.id: u for u in rows}
        if set(users_by_id.keys()) != user_ids:
            raise HTTPException(status_code=404, detail="One or more staff members not found")

    for item in body.items:
        target_u = users_by_id[item.user_id]
        cat = item.staff_category or _staff_category_for(target_u)
        rec = (
            await db.execute(
                select(StaffAttendance).where(
                    StaffAttendance.organization_id == user.organization_id,
                    StaffAttendance.user_id == item.user_id,
                    StaffAttendance.date == target_date,
                )
            )
        ).scalar_one_or_none()
        if rec:
            rec.status = item.status
            rec.staff_category = cat
            rec.shift_name = item.shift_name
            rec.remarks = item.remarks
            rec.marked_by = user.id
        else:
            db.add(
                StaffAttendance(
                    organization_id=user.organization_id,
                    user_id=item.user_id,
                    date=target_date,
                    staff_category=cat,
                    shift_name=item.shift_name,
                    status=item.status,
                    remarks=item.remarks,
                    marked_by=user.id,
                )
            )
    await db.commit()
    if notify_absent:
        school_name = user.organization.name if user.organization else "EduFlow"
        channels = {c.strip().lower() for c in (notify_channels or "email,sms,whatsapp,call").split(",") if c.strip()}
        for item in body.items:
            if item.status == "absent":
                target_u = users_by_id.get(item.user_id)
                if not target_u:
                    continue
                alert_text = f"Staff Absence Alert from {school_name}: {target_u.full_name} was marked absent on {target_date}."
                if target_u.phone:
                    for ch in ("sms", "whatsapp", "call"):
                        if ch in channels:
                            background_tasks.add_task(
                                comms_service.send_hub_message,
                                channel=ch,
                                to_phone=target_u.phone,
                                category="attendance",
                                recipient_name=target_u.full_name,
                                text=alert_text,
                            )
                if target_u.email and "email" in channels:
                    background_tasks.add_task(
                        comms_service.send_categorized_email,
                        category="attendance",
                        to_email=target_u.email,
                        recipient_name=target_u.full_name,
                        context={"student_name": target_u.full_name, "date": str(target_date), "school_name": school_name},
                    )
    return {"status": "success", "date": str(target_date), "marked_count": len(body.items)}


@router.get("/summary")
async def staff_attendance_summary(
    att_date: Optional[date] = None,
    user: User = Depends(require_any_permission("attendance.view", "attendance.manage", "reports.view")),
    db: AsyncSession = Depends(get_db),
):
    target_date = att_date or date.today()
    rows = (
        await db.execute(
            select(StaffAttendance).where(
                StaffAttendance.organization_id == user.organization_id,
                StaffAttendance.date == target_date,
            )
        )
    ).scalars().all()

    summary = {
        "date": str(target_date),
        "total_marked": len(rows),
        "teaching": {"present": 0, "absent": 0, "half_day": 0, "late": 0, "leave": 0, "on_duty": 0},
        "support": {"present": 0, "absent": 0, "half_day": 0, "late": 0, "leave": 0, "on_duty": 0},
    }
    for r in rows:
        bucket = "support" if (r.staff_category or "").lower() == "support" else "teaching"
        st = r.status if r.status in summary[bucket] else "present"
        summary[bucket][st] += 1
    return summary
