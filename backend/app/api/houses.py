"""Houses and clubs, with the teacher in charge and their student members.

A house is a pastoral or sporting group across classes; a club is a society. Both
carry an in-charge and their members.
"""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import (
    Club,
    ClubMembership,
    House,
    HouseMembership,
    StudentProfile,
    User,
)

router = APIRouter(tags=["Houses & Clubs"])


class HouseCreate(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    colour: Optional[str] = Field(default=None, max_length=30)
    in_charge_user_id: Optional[int] = None
    campus_id: Optional[int] = None


class ClubCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    description: Optional[str] = Field(default=None, max_length=300)
    in_charge_user_id: Optional[int] = None
    campus_id: Optional[int] = None


class MemberIn(BaseModel):
    student_id: int
    role: str = "member"


async def _student(db: AsyncSession, org_id: int, student_id: int) -> StudentProfile:
    row = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == student_id, StudentProfile.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Student not found")
    return row


async def _check_staff(db: AsyncSession, org_id: int, user_id: Optional[int]) -> None:
    if user_id is None:
        return
    found = (
        await db.execute(select(User.id).where(User.id == user_id, User.organization_id == org_id))
    ).scalar_one_or_none()
    if found is None:
        raise HTTPException(status_code=422, detail="in_charge_user_id is not a user in this institution")


def _staff_names(rows) -> dict:
    return {uid: name for uid, name in rows}


@router.get("/houses")
async def list_houses(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    rows = (
        await db.execute(
            select(House)
            .where(House.organization_id == user.organization_id, House.is_active.is_(True))
            .order_by(House.name)
        )
    ).scalars().all()
    counts = dict(
        (
            await db.execute(
                select(HouseMembership.house_id, func.count(HouseMembership.id))
                .where(HouseMembership.organization_id == user.organization_id)
                .group_by(HouseMembership.house_id)
            )
        ).all()
    )
    names = _staff_names(
        (
            await db.execute(
                select(User.id, User.full_name).where(User.organization_id == user.organization_id)
            )
        ).all()
    )
    return [
        {
            "id": h.id,
            "name": h.name,
            "colour": h.colour,
            "in_charge_user_id": h.in_charge_user_id,
            "in_charge_name": names.get(h.in_charge_user_id),
            "member_count": counts.get(h.id, 0),
        }
        for h in rows
    ]


@router.post("/houses")
async def create_house(
    data: HouseCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    await _check_staff(db, user.organization_id, data.in_charge_user_id)
    row = House(
        organization_id=user.organization_id,
        campus_id=data.campus_id,
        name=data.name.strip(),
        colour=data.colour,
        in_charge_user_id=data.in_charge_user_id,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "name": row.name,
        "colour": row.colour,
        "in_charge_user_id": row.in_charge_user_id,
        "member_count": 0,
    }


@router.get("/houses/{house_id}")
async def house_detail(
    house_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(House).where(House.id == house_id, House.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="House not found")
    members = (
        await db.execute(
            select(HouseMembership, StudentProfile, User)
            .join(StudentProfile, HouseMembership.student_id == StudentProfile.id)
            .join(User, StudentProfile.user_id == User.id)
            .where(HouseMembership.house_id == row.id)
        )
    ).all()
    return {
        "id": row.id,
        "name": row.name,
        "colour": row.colour,
        "in_charge_user_id": row.in_charge_user_id,
        "members": [
            {"student_id": s.id, "full_name": u.full_name, "class_id": s.class_id}
            for _m, s, u in members
        ],
    }


@router.post("/houses/{house_id}/members")
async def add_house_member(
    house_id: int,
    data: MemberIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    house = (
        await db.execute(
            select(House).where(House.id == house_id, House.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not house:
        raise HTTPException(status_code=404, detail="House not found")
    await _student(db, user.organization_id, data.student_id)
    existing = (
        await db.execute(
            select(HouseMembership).where(
                HouseMembership.house_id == house.id,
                HouseMembership.student_id == data.student_id,
            )
        )
    ).scalar_one_or_none()
    if existing:
        return {"house_id": house.id, "student_id": data.student_id, "already_member": True}
    db.add(
        HouseMembership(
            organization_id=user.organization_id, house_id=house.id, student_id=data.student_id
        )
    )
    await db.commit()
    return {"house_id": house.id, "student_id": data.student_id, "already_member": False}


@router.delete("/houses/{house_id}/members/{student_id}")
async def remove_house_member(
    house_id: int,
    student_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(HouseMembership).where(
                HouseMembership.house_id == house_id,
                HouseMembership.student_id == student_id,
                HouseMembership.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="That student is not in this house")
    await db.delete(row)
    await db.commit()
    return {"house_id": house_id, "student_id": student_id, "removed": True}


@router.get("/clubs")
async def list_clubs(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    rows = (
        await db.execute(
            select(Club)
            .where(Club.organization_id == user.organization_id, Club.is_active.is_(True))
            .order_by(Club.name)
        )
    ).scalars().all()
    counts = dict(
        (
            await db.execute(
                select(ClubMembership.club_id, func.count(ClubMembership.id))
                .where(ClubMembership.organization_id == user.organization_id)
                .group_by(ClubMembership.club_id)
            )
        ).all()
    )
    names = _staff_names(
        (
            await db.execute(
                select(User.id, User.full_name).where(User.organization_id == user.organization_id)
            )
        ).all()
    )
    return [
        {
            "id": c.id,
            "name": c.name,
            "description": c.description,
            "in_charge_user_id": c.in_charge_user_id,
            "in_charge_name": names.get(c.in_charge_user_id),
            "member_count": counts.get(c.id, 0),
        }
        for c in rows
    ]


@router.post("/clubs")
async def create_club(
    data: ClubCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    await _check_staff(db, user.organization_id, data.in_charge_user_id)
    row = Club(
        organization_id=user.organization_id,
        campus_id=data.campus_id,
        name=data.name.strip(),
        description=data.description,
        in_charge_user_id=data.in_charge_user_id,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "name": row.name,
        "description": row.description,
        "in_charge_user_id": row.in_charge_user_id,
        "member_count": 0,
    }


@router.get("/clubs/{club_id}")
async def club_detail(
    club_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(Club).where(Club.id == club_id, Club.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Club not found")
    members = (
        await db.execute(
            select(ClubMembership, StudentProfile, User)
            .join(StudentProfile, ClubMembership.student_id == StudentProfile.id)
            .join(User, StudentProfile.user_id == User.id)
            .where(ClubMembership.club_id == row.id)
        )
    ).all()
    return {
        "id": row.id,
        "name": row.name,
        "description": row.description,
        "in_charge_user_id": row.in_charge_user_id,
        "members": [
            {"student_id": s.id, "full_name": u.full_name, "role": m.role}
            for m, s, u in members
        ],
    }


@router.post("/clubs/{club_id}/members")
async def add_club_member(
    club_id: int,
    data: MemberIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    club = (
        await db.execute(
            select(Club).where(Club.id == club_id, Club.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not club:
        raise HTTPException(status_code=404, detail="Club not found")
    await _student(db, user.organization_id, data.student_id)
    if data.role not in ("member", "captain", "secretary"):
        raise HTTPException(status_code=422, detail="role must be member, captain or secretary")
    existing = (
        await db.execute(
            select(ClubMembership).where(
                ClubMembership.club_id == club.id, ClubMembership.student_id == data.student_id
            )
        )
    ).scalar_one_or_none()
    if existing:
        existing.role = data.role
        await db.commit()
        return {"club_id": club.id, "student_id": data.student_id, "role": existing.role}
    db.add(
        ClubMembership(
            organization_id=user.organization_id,
            club_id=club.id,
            student_id=data.student_id,
            role=data.role,
        )
    )
    await db.commit()
    return {"club_id": club.id, "student_id": data.student_id, "role": data.role}


@router.delete("/clubs/{club_id}/members/{student_id}")
async def remove_club_member(
    club_id: int,
    student_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(ClubMembership).where(
                ClubMembership.club_id == club_id,
                ClubMembership.student_id == student_id,
                ClubMembership.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="That student is not in this club")
    await db.delete(row)
    await db.commit()
    return {"club_id": club_id, "student_id": student_id, "removed": True}
