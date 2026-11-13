from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.core.security import get_password_hash
from app.models import Role, SchoolClass, StudentProfile, User
from app.schemas.schemas import StudentCreate, StudentOut, StudentUpdate

router = APIRouter(prefix="/students", tags=["Students"])


@router.get("", response_model=List[StudentOut])
async def list_students(
    class_id: Optional[int] = None,
    search: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(StudentProfile)
        .options(
            selectinload(StudentProfile.user),
            selectinload(StudentProfile.school_class),
        )
        .where(StudentProfile.organization_id == user.organization_id)
    )
    if class_id:
        query = query.where(StudentProfile.class_id == class_id)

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

    # Create User
    new_user = User(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        role_id=student_role.id,
        email=data.email.lower().strip(),
        hashed_password=get_password_hash(data.password or "student123"),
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

    # Fetch class name
    class_res = await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id))
    sc = class_res.scalar_one_or_none()
    c_name = f"{sc.name} - {sc.section}" if sc else None

    return {
        "id": profile.id,
        "user_id": new_user.id,
        "full_name": new_user.full_name,
        "email": new_user.email,
        "class_id": profile.class_id,
        "class_name": c_name,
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
