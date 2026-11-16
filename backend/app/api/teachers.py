from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_any_permission, require_permission
from app.core.db import get_db
from app.core.security import get_password_hash
from app.models import Department, Role, Shift, TeacherProfile, User
from app.schemas.schemas import TeacherCreate, TeacherOut, TeacherUpdate

router = APIRouter(prefix="/teachers", tags=["Teachers & Faculty"])


@router.get("", response_model=List[TeacherOut])
async def list_teachers(
    department_id: Optional[int] = None,
    shift_id: Optional[int] = None,
    employment_type: Optional[str] = None,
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
            "max_weekly_hours": p.max_weekly_hours or 24.0,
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
        max_weekly_hours=data.max_weekly_hours or 24.0,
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
