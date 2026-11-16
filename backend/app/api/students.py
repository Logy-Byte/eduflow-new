from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, own_student_ids, require_permission
from app.core.db import get_db
from app.core.security import get_password_hash
from app.models import Role, SchoolClass, Shift, StudentProfile, User
from app.schemas.schemas import StudentCreate, StudentOut, StudentUpdate

router = APIRouter(prefix="/students", tags=["Students & Admissions"])


async def _check_class_and_shift(db: AsyncSession, org_id: int, class_id: Optional[int], shift_id: Optional[int]):
    """The class and shift a student points at must belong to the same institution."""
    if class_id is not None:
        found = await db.execute(
            select(SchoolClass.id).where(SchoolClass.id == class_id, SchoolClass.organization_id == org_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=400, detail="Class not found")
    if shift_id is not None:
        found = await db.execute(select(Shift.id).where(Shift.id == shift_id, Shift.organization_id == org_id))
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=400, detail="Shift not found")


@router.get("", response_model=List[StudentOut])
async def list_students(
    class_id: Optional[int] = None,
    shift_id: Optional[int] = None,
    search: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(StudentProfile)
        .options(
            selectinload(StudentProfile.user),
            selectinload(StudentProfile.school_class),
            selectinload(StudentProfile.shift),
        )
        .where(StudentProfile.organization_id == user.organization_id)
    )
    # Staff with student access see the directory. Everyone else sees only their own record(s).
    if not has_any_permission(user, "students.view", "students.manage"):
        own = await own_student_ids(db, user)
        if not own:
            return []
        query = query.where(StudentProfile.id.in_(own))
    if class_id:
        query = query.where(StudentProfile.class_id == class_id)
    if shift_id:
        query = query.where(StudentProfile.shift_id == shift_id)

    res = await db.execute(query.order_by(StudentProfile.roll_number, StudentProfile.id))
    profiles = res.scalars().all()

    output = []
    for p in profiles:
        u = p.user
        if search and search.lower() not in (u.full_name.lower() + (p.roll_number or "").lower()):
            continue
        c_name = f"{p.school_class.name} - {p.school_class.section}" if p.school_class else None
        output.append({
            "id": p.id,
            "user_id": p.user_id,
            "full_name": u.full_name,
            "email": u.email,
            "class_id": p.class_id,
            "class_name": c_name,
            "shift_id": p.shift_id,
            "shift_name": p.shift.name if p.shift else None,
            "roll_number": p.roll_number,
            "admission_number": p.admission_number,
            "dob": p.dob,
            "gender": p.gender,
            "blood_group": p.blood_group,
            "phone": p.emergency_contact,
            "parent_name": p.parent_name,
            "parent_phone": p.parent_phone,
            "status": p.status,
        })
    return output


@router.post("", response_model=StudentOut)
async def admit_student(
    data: StudentCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    # Verify student role
    role_res = await db.execute(
        select(Role).where(Role.organization_id == user.organization_id, Role.key == "student")
    )
    student_role = role_res.scalar_one_or_none()
    if not student_role:
        raise HTTPException(status_code=400, detail="Student role not configured in institution")

    # Check unique user email
    existing = await db.execute(
        select(User).where(User.organization_id == user.organization_id, User.email == data.email.lower().strip())
    )
    if existing.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="Email already registered in this institution")

    await _check_class_and_shift(db, user.organization_id, data.class_id, data.shift_id)

    # If class has a shift and shift_id wasn't passed, inherit from class
    resolved_shift_id = data.shift_id
    if not resolved_shift_id and data.class_id:
        c_obj = (await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id))).scalar_one_or_none()
        if c_obj and c_obj.shift_id:
            resolved_shift_id = c_obj.shift_id

    # Create User
    new_user = User(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        role_id=student_role.id,
        email=data.email.lower().strip(),
        hashed_password=get_password_hash(data.password),
        full_name=data.full_name,
        phone=data.phone,
        user_type="student",
        is_active=True,
    )
    db.add(new_user)
    await db.flush()

    # Create Student Profile
    profile = StudentProfile(
        user_id=new_user.id,
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        class_id=data.class_id,
        shift_id=resolved_shift_id,
        roll_number=data.roll_number,
        admission_number=data.admission_number or f"ADM-{new_user.id:04d}",
        dob=data.dob,
        gender=data.gender or "other",
        blood_group=data.blood_group,
        emergency_contact=data.phone,
        parent_name=data.parent_name,
        parent_phone=data.parent_phone,
        parent_email=data.parent_email,
        address=data.address,
        status="active",
    )
    db.add(profile)
    await db.commit()
    await db.refresh(profile)

    # Class & Shift names
    c_res = await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id))
    c_obj = c_res.scalar_one_or_none()
    c_name = f"{c_obj.name} - {c_obj.section}" if c_obj else None

    shift_name = None
    if resolved_shift_id:
        s_res = await db.execute(select(Shift).where(Shift.id == resolved_shift_id))
        s_obj = s_res.scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    return {
        "id": profile.id,
        "user_id": new_user.id,
        "full_name": new_user.full_name,
        "email": new_user.email,
        "class_id": profile.class_id,
        "class_name": c_name,
        "shift_id": profile.shift_id,
        "shift_name": shift_name,
        "roll_number": profile.roll_number,
        "admission_number": profile.admission_number,
        "dob": profile.dob,
        "gender": profile.gender,
        "blood_group": profile.blood_group,
        "phone": profile.emergency_contact,
        "parent_name": profile.parent_name,
        "parent_phone": profile.parent_phone,
        "status": profile.status,
    }


@router.put("/{profile_id}", response_model=StudentOut)
async def update_student(
    profile_id: int,
    data: StudentUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(StudentProfile)
        .options(selectinload(StudentProfile.user), selectinload(StudentProfile.school_class), selectinload(StudentProfile.shift))
        .where(StudentProfile.id == profile_id, StudentProfile.organization_id == user.organization_id)
    )
    profile = (await db.execute(query)).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student record not found")

    await _check_class_and_shift(db, user.organization_id, data.class_id, data.shift_id)

    if data.full_name:
        profile.user.full_name = data.full_name
    if data.class_id is not None:
        profile.class_id = data.class_id
    if data.shift_id is not None:
        profile.shift_id = data.shift_id
    if data.roll_number is not None:
        profile.roll_number = data.roll_number
    if data.phone is not None:
        profile.emergency_contact = data.phone
    if data.parent_name is not None:
        profile.parent_name = data.parent_name
    if data.parent_phone is not None:
        profile.parent_phone = data.parent_phone
    if data.parent_email is not None:
        profile.parent_email = data.parent_email
    if data.status is not None:
        profile.status = data.status

    await db.commit()
    await db.refresh(profile)

    c_name = f"{profile.school_class.name} - {profile.school_class.section}" if profile.school_class else None
    return {
        "id": profile.id,
        "user_id": profile.user_id,
        "full_name": profile.user.full_name,
        "email": profile.user.email,
        "class_id": profile.class_id,
        "class_name": c_name,
        "shift_id": profile.shift_id,
        "shift_name": profile.shift.name if profile.shift else None,
        "roll_number": profile.roll_number,
        "admission_number": profile.admission_number,
        "dob": profile.dob,
        "gender": profile.gender,
        "blood_group": profile.blood_group,
        "phone": profile.emergency_contact,
        "parent_name": profile.parent_name,
        "parent_phone": profile.parent_phone,
        "status": profile.status,
    }
