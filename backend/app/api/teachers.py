from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import (
    get_current_user,
    has_any_permission,
    record_activity,
    require_any_permission,
    require_permission,
)
from app.core.db import get_db
from app.core.security import get_password_hash
from app.models import (
    ActivityLog, Assignment, Department, LeaveRequest, Role, SalaryPayslip,
    SchoolClass, Shift, StaffAttendance, Subject, TeacherProfile, TimetableSlot, User,
)
from app.schemas.schemas import TeacherCreate, TeacherOut, TeacherUpdate

router = APIRouter(prefix="/teachers", tags=["Teachers & Faculty"])


@router.get("", response_model=List[TeacherOut])
async def list_teachers(
    department_id: Optional[int] = None,
    shift_id: Optional[int] = None,
    employment_type: Optional[str] = None,
    status: str = "active",
    user: User = Depends(require_any_permission(
        "teachers.view", "teachers.manage", "timetable.manage", "subjects.manage", "library.issue"
    )),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(TeacherProfile)
        .options(
            selectinload(TeacherProfile.user),
            selectinload(TeacherProfile.department),
            selectinload(TeacherProfile.shift),
        )
        .where(TeacherProfile.organization_id == user.organization_id)
    )
    if department_id:
        query = query.where(TeacherProfile.department_id == department_id)
    if shift_id:
        query = query.where(TeacherProfile.shift_id == shift_id)
    if employment_type:
        query = query.where(TeacherProfile.employment_type == employment_type)
    if status == "active":
        query = query.join(User, TeacherProfile.user_id == User.id).where(User.is_active == True)
    elif status == "archived":
        query = query.join(User, TeacherProfile.user_id == User.id).where(User.is_active == False)
    elif status != "all":
        raise HTTPException(status_code=422, detail="status must be active, archived or all")

    res = await db.execute(query.order_by(TeacherProfile.id))
    profiles = res.scalars().all()

    output = []
    for p in profiles:
        u = p.user
        dept_name = p.department.name if p.department else None
        shift_name = p.shift.name if p.shift else None
        output.append({
            "id": p.id,
            "user_id": p.user_id,
            "full_name": u.full_name,
            "email": u.email,
            "phone": u.phone,
            "department_id": p.department_id,
            "department_name": dept_name,
            "shift_id": p.shift_id,
            "shift_name": shift_name,
            "employee_code": p.employee_code,
            "qualification": p.qualification,
            "specialization": p.specialization,
            "designation": p.designation,
            "employment_type": p.employment_type or "permanent",
            "max_weekly_hours": p.max_weekly_hours if p.max_weekly_hours is not None else 24.0,
            "hourly_rate": p.hourly_rate or 0.0,
        })
    return output


@router.post("", response_model=TeacherOut)
async def add_teacher(
    data: TeacherCreate,
    user: User = Depends(require_permission("teachers.manage")),
    db: AsyncSession = Depends(get_db),
):
    role_res = await db.execute(
        select(Role).where(Role.organization_id == user.organization_id, Role.key == "teacher")
    )
    teacher_role = role_res.scalar_one_or_none()
    if not teacher_role:
        raise HTTPException(status_code=400, detail="Teacher role not configured")

    existing = await db.execute(
        select(User).where(User.organization_id == user.organization_id, User.email == data.email.lower().strip())
    )
    if existing.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="Email already exists in this institution")

    if data.department_id is not None:
        dep = await db.execute(
            select(Department.id).where(Department.id == data.department_id, Department.organization_id == user.organization_id)
        )
        if dep.scalar_one_or_none() is None:
            raise HTTPException(status_code=400, detail="Department not found")
    if data.shift_id is not None:
        shf = await db.execute(select(Shift.id).where(Shift.id == data.shift_id, Shift.organization_id == user.organization_id))
        if shf.scalar_one_or_none() is None:
            raise HTTPException(status_code=400, detail="Shift not found")

    new_user = User(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        role_id=teacher_role.id,
        email=data.email.lower().strip(),
        hashed_password=get_password_hash(data.password),
        full_name=data.full_name,
        phone=data.phone,
        user_type="teacher",
        is_active=True,
    )
    db.add(new_user)
    await db.flush()

    profile = TeacherProfile(
        user_id=new_user.id,
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        department_id=data.department_id,
        shift_id=data.shift_id,
        employee_code=data.employee_code or f"EMP-{new_user.id:03d}",
        qualification=data.qualification,
        specialization=data.specialization,
        designation=data.designation or "Senior Faculty",
        employment_type=data.employment_type or "permanent",
        max_weekly_hours=data.max_weekly_hours if data.max_weekly_hours is not None else 24.0,
        hourly_rate=data.hourly_rate or 0.0,
    )
    db.add(profile)
    await db.commit()
    await db.refresh(profile)

    dept_name = None
    if data.department_id:
        d_res = await db.execute(select(Department).where(Department.id == data.department_id))
        d_obj = d_res.scalar_one_or_none()
        dept_name = d_obj.name if d_obj else None

    shift_name = None
    if data.shift_id:
        s_res = await db.execute(select(Shift).where(Shift.id == data.shift_id))
        s_obj = s_res.scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    return {
        "id": profile.id,
        "user_id": new_user.id,
        "full_name": new_user.full_name,
        "email": new_user.email,
        "phone": new_user.phone,
        "department_id": profile.department_id,
        "department_name": dept_name,
        "shift_id": profile.shift_id,
        "shift_name": shift_name,
        "employee_code": profile.employee_code,
        "qualification": profile.qualification,
        "specialization": profile.specialization,
        "designation": profile.designation,
        "employment_type": profile.employment_type,
        "max_weekly_hours": profile.max_weekly_hours,
        "hourly_rate": profile.hourly_rate,
    }


@router.put("/{profile_id}", response_model=TeacherOut)
async def update_teacher(
    profile_id: int,
    data: TeacherUpdate,
    user: User = Depends(require_permission("teachers.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Edit profile fields only. Email, password and role are not changed here."""
    res = await db.execute(
        select(TeacherProfile)
        .options(selectinload(TeacherProfile.user))
        .where(TeacherProfile.id == profile_id, TeacherProfile.organization_id == user.organization_id)
    )
    profile = res.scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Faculty record not found")

    if data.department_id is not None:
        d = (await db.execute(
            select(Department).where(Department.id == data.department_id, Department.organization_id == user.organization_id)
        )).scalar_one_or_none()
        if not d:
            raise HTTPException(status_code=400, detail="Department not found")
    if data.shift_id is not None:
        s_obj = (await db.execute(
            select(Shift).where(Shift.id == data.shift_id, Shift.organization_id == user.organization_id)
        )).scalar_one_or_none()
        if not s_obj:
            raise HTTPException(status_code=400, detail="Shift not found")

    if data.full_name is not None:
        profile.user.full_name = data.full_name.strip()
    if data.phone is not None:
        profile.user.phone = data.phone
    for field in ("department_id", "shift_id", "employee_code", "qualification", "specialization",
                  "designation", "employment_type", "max_weekly_hours", "hourly_rate"):
        value = getattr(data, field)
        if value is not None:
            setattr(profile, field, value)
    await db.commit()

    dept_name = None
    if profile.department_id:
        d_obj = (await db.execute(select(Department).where(Department.id == profile.department_id))).scalar_one_or_none()
        dept_name = d_obj.name if d_obj else None
    shift_name = None
    if profile.shift_id:
        s_obj = (await db.execute(select(Shift).where(Shift.id == profile.shift_id))).scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None
    return {
        "id": profile.id,
        "user_id": profile.user_id,
        "full_name": profile.user.full_name,
        "email": profile.user.email,
        "phone": profile.user.phone,
        "department_id": profile.department_id,
        "department_name": dept_name,
        "shift_id": profile.shift_id,
        "shift_name": shift_name,
        "employee_code": profile.employee_code,
        "qualification": profile.qualification,
        "specialization": profile.specialization,
        "designation": profile.designation,
        "employment_type": profile.employment_type,
        "max_weekly_hours": profile.max_weekly_hours,
        "hourly_rate": profile.hourly_rate,
    }


@router.get("/{profile_id}/overview")
async def teacher_overview(
    profile_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """360-degree teacher/lecturer overview: profile, classes, subjects, timetable, attendance, leaves, payroll, assignments, activity."""
    res = await db.execute(
        select(TeacherProfile)
        .options(
            selectinload(TeacherProfile.user),
            selectinload(TeacherProfile.department),
            selectinload(TeacherProfile.shift),
        )
        .where(TeacherProfile.id == profile_id, TeacherProfile.organization_id == user.organization_id)
    )
    p = res.scalar_one_or_none()
    if not p:
        raise HTTPException(status_code=404, detail="Teacher profile not found")

    if p.user_id != user.id and not has_any_permission(
        user, "teachers.view", "teachers.manage", "timetable.manage", "subjects.manage"
    ):
        raise HTTPException(status_code=403, detail="Not permitted to view this teacher's overview")

    teacher_info = {
        "id": p.id,
        "user_id": p.user_id,
        "full_name": p.user.full_name if p.user else "Faculty",
        "email": p.user.email if p.user else None,
        "phone": p.user.phone if p.user else None,
        "department_id": p.department_id,
        "department_name": p.department.name if p.department else None,
        "shift_id": p.shift_id,
        "shift_name": p.shift.name if p.shift else None,
        "employee_code": p.employee_code,
        "qualification": p.qualification,
        "specialization": p.specialization,
        "designation": p.designation,
        "employment_type": p.employment_type,
        "joining_date": p.joining_date.isoformat() if p.joining_date else None,
        "max_weekly_hours": p.max_weekly_hours,
        "hourly_rate": p.hourly_rate,
        "is_active": bool(p.user.is_active) if p.user else True,
    }

    # Classes as class teacher
    cls_res = await db.execute(
        select(SchoolClass)
        .where(SchoolClass.class_teacher_id == p.user_id, SchoolClass.organization_id == user.organization_id)
        .order_by(SchoolClass.name, SchoolClass.section)
    )
    assigned_classes = [
        {"id": c.id, "name": c.name, "section": c.section, "capacity": c.capacity}
        for c in cls_res.scalars().all()
    ]

    # Assigned subjects
    subj_res = await db.execute(
        select(Subject)
        .options(selectinload(Subject.school_class))
        .where(Subject.teacher_id == p.user_id, Subject.organization_id == user.organization_id)
        .order_by(Subject.name)
    )
    assigned_subjects = [
        {
            "id": s.id,
            "name": s.name,
            "code": s.code,
            "credits": s.credits,
            "class_id": s.class_id,
            "class_name": f"{s.school_class.name} - {s.school_class.section}" if s.school_class else None,
        }
        for s in subj_res.scalars().all()
    ]

    # Timetable
    tt_res = await db.execute(
        select(TimetableSlot)
        .options(selectinload(TimetableSlot.subject), selectinload(TimetableSlot.room))
        .where(TimetableSlot.teacher_id == p.user_id, TimetableSlot.organization_id == user.organization_id)
        .order_by(TimetableSlot.day_of_week, TimetableSlot.period_number)
    )
    # Lookup class names for slots
    slot_rows = tt_res.scalars().all()
    class_ids = {sl.class_id for sl in slot_rows}
    class_map = {}
    if class_ids:
        cm_res = await db.execute(select(SchoolClass).where(SchoolClass.id.in_(class_ids)))
        for cm in cm_res.scalars().all():
            class_map[cm.id] = f"{cm.name} - {cm.section}"
    timetable = [
        {
            "id": sl.id,
            "day_of_week": sl.day_of_week,
            "period_number": sl.period_number,
            "start_time": sl.start_time,
            "end_time": sl.end_time,
            "class_name": class_map.get(sl.class_id),
            "subject_name": sl.subject.name if sl.subject else None,
            "room_number": sl.room.room_number if sl.room else None,
        }
        for sl in slot_rows
    ]

    # Staff attendance
    att_res = await db.execute(
        select(StaffAttendance)
        .where(StaffAttendance.user_id == p.user_id, StaffAttendance.organization_id == user.organization_id)
        .order_by(StaffAttendance.date.desc())
        .limit(45)
    )
    att_rows = att_res.scalars().all()
    att_counts = {"present": 0, "absent": 0, "late": 0, "half_day": 0, "leave": 0, "on_duty": 0}
    total_hours = 0.0
    att_logs = []
    for a in att_rows:
        st = (a.status or "present").lower()
        att_counts[st] = att_counts.get(st, 0) + 1
        total_hours += float(a.total_hours or 0.0)
        att_logs.append({
            "date": a.date.isoformat() if a.date else None,
            "status": st,
            "total_hours": a.total_hours,
            "remarks": a.remarks,
        })

    # Leaves
    lv_res = await db.execute(
        select(LeaveRequest)
        .where(LeaveRequest.applicant_user_id == p.user_id, LeaveRequest.organization_id == user.organization_id)
        .order_by(LeaveRequest.created_at.desc())
        .limit(20)
    )
    leaves = [
        {
            "id": lv.id,
            "leave_type": lv.leave_type,
            "start_date": lv.start_date.isoformat() if lv.start_date else None,
            "end_date": lv.end_date.isoformat() if lv.end_date else None,
            "total_days": lv.total_days,
            "reason": lv.reason,
            "status": lv.status,
        }
        for lv in lv_res.scalars().all()
    ]

    # Payslips (if permitted or own)
    payslips = []
    if p.user_id == user.id or has_any_permission(user, "payroll.view", "payroll.manage"):
        pay_res = await db.execute(
            select(SalaryPayslip)
            .where(SalaryPayslip.user_id == p.user_id, SalaryPayslip.organization_id == user.organization_id)
            .order_by(SalaryPayslip.month.desc())
            .limit(12)
        )
        payslips = [
            {
                "id": ps.id,
                "month": ps.month,
                "gross_salary": ps.gross_salary,
                "net_salary": ps.net_salary,
                "status": ps.status,
                "paid_at": ps.paid_at.isoformat() if ps.paid_at else None,
            }
            for ps in pay_res.scalars().all()
        ]

    # Assignments created
    assign_res = await db.execute(
        select(Assignment)
        .options(selectinload(Assignment.subject), selectinload(Assignment.school_class))
        .where(Assignment.teacher_id == p.user_id, Assignment.organization_id == user.organization_id)
        .order_by(Assignment.due_date.desc())
        .limit(15)
    )
    assignments = [
        {
            "id": a.id,
            "title": a.title,
            "subject_name": a.subject.name if a.subject else None,
            "class_name": f"{a.school_class.name} - {a.school_class.section}" if a.school_class else None,
            "due_date": a.due_date.isoformat() if a.due_date else None,
        }
        for a in assign_res.scalars().all()
    ]

    # Activity
    act_res = await db.execute(
        select(ActivityLog)
        .where(ActivityLog.user_id == p.user_id, ActivityLog.organization_id == user.organization_id)
        .order_by(ActivityLog.created_at.desc())
        .limit(20)
    )
    activity = [
        {
            "id": ac.id,
            "action": ac.action,
            "entity_type": ac.entity_type,
            "details": ac.details,
            "created_at": ac.created_at.isoformat() if ac.created_at else None,
        }
        for ac in act_res.scalars().all()
    ]

    return {
        "teacher": teacher_info,
        "assigned_classes": assigned_classes,
        "assigned_subjects": assigned_subjects,
        "timetable": timetable,
        "attendance": {
            "total_days": len(att_rows),
            "present": att_counts["present"],
            "absent": att_counts["absent"],
            "late": att_counts["late"],
            "half_day": att_counts["half_day"],
            "leave": att_counts["leave"],
            "on_duty": att_counts["on_duty"],
            "total_hours": round(total_hours, 1),
            "logs": att_logs[:20],
        },
        "leaves": leaves,
        "payslips": payslips,
        "assignments": assignments,
        "activity": activity,
    }


@router.delete("/{profile_id}")
async def archive_teacher(
    profile_id: int,
    user: User = Depends(require_permission("teachers.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Retires a staff account without deleting anything it did.

    The profile and every record stay; the sign-in closes and the person drops off the
    active staff list. A class teacher is refused until the section is handed to someone
    else, so a class is never left without one by accident.
    """
    profile = (
        await db.execute(
            select(TeacherProfile).where(
                TeacherProfile.id == profile_id,
                TeacherProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Teacher profile not found")
    if profile.user_id == user.id:
        raise HTTPException(status_code=409, detail="You cannot archive your own account")

    classes = (
        await db.execute(
            select(SchoolClass).where(
                SchoolClass.organization_id == user.organization_id,
                SchoolClass.class_teacher_id == profile.user_id,
            )
        )
    ).scalars().all()
    if classes:
        names = ", ".join(f"{c.name} {c.section or ''}".strip() for c in classes)
        raise HTTPException(
            status_code=409,
            detail=f"{names} still has this teacher as class teacher. Reassign it first.",
        )

    account = await db.get(User, profile.user_id)
    already = account is not None and account.is_active is False
    if account is not None and not already:
        account.is_active = False
    await record_activity(
        db, user.organization_id, user.id, "staff.archived",
        entity_type="teacher_profile", entity_id=profile.id,
        details={"user_id": profile.user_id, "email": account.email if account else None,
                 "already_archived": already},
    )
    await db.commit()
    return {"archived": True, "id": profile.id, "user_id": profile.user_id,
            "already_archived": already}
