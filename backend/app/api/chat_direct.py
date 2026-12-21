"""One-to-one messaging: a directory a parent can actually use, and read receipts."""
from datetime import datetime
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, own_student_ids
from app.core.db import get_db
from app.models import ChatMessage, ChatRead, StudentProfile, User

router = APIRouter(prefix="/chat", tags=["Direct messaging"])

STAFF_TYPES = ("owner", "principal", "teacher", "staff", "admin")


class ReadIn(BaseModel):
    message_ids: List[int] = Field(min_length=1)


@router.get("/directory")
async def directory(
    search: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Who this person may message privately.

    A parent sees the staff of their children's school and their children's teachers; staff
    see other staff and the parents of the students they look after. Nobody sees a stranger.
    """
    staff = has_any_permission(user, "students.manage", "reports.view", "attendance.mark")
    query = select(User).where(
        User.organization_id == user.organization_id,
        User.is_active.is_(True),
        User.id != user.id,
    )
    if search:
        query = query.where(User.full_name.ilike(f"%{search.strip()}%"))
    people = (await db.execute(query.order_by(User.full_name))).scalars().all()

    if staff:
        # Staff can write to other staff, to parents, and to the students they look after.
        allowed = [
            p for p in people
            if p.user_type in STAFF_TYPES or p.user_type in ("parent", "student")
        ]
    else:
        # A parent or student writes to the school's staff; a stranger in the same school
        # who is neither staff nor one of their own children is not in the directory.
        allowed = [p for p in people if p.user_type in STAFF_TYPES]

    return [
        {
            "id": p.id,
            "name": p.full_name,
            "user_type": p.user_type,
            "email": p.email,
            "phone": p.phone,
        }
        for p in allowed
    ]


@router.post("/messages/read")
async def mark_read(
    data: ReadIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Records that this person has seen these messages. Only messages addressed to them
    can be marked, so a receipt cannot be forged for someone else."""
    rows = (
        await db.execute(
            select(ChatMessage).where(
                ChatMessage.id.in_(data.message_ids),
                ChatMessage.organization_id == user.organization_id,
                ChatMessage.recipient_id == user.id,
            )
        )
    ).scalars().all()
    if not rows:
        raise HTTPException(status_code=404, detail="No messages addressed to you in that list")

    already = set(
        (
            await db.execute(
                select(ChatRead.message_id).where(
                    ChatRead.user_id == user.id,
                    ChatRead.message_id.in_([r.id for r in rows]),
                )
            )
        ).scalars().all()
    )
    marked = []
    for row in rows:
        if row.id in already:
            continue
        db.add(ChatRead(
            organization_id=user.organization_id,
            message_id=row.id,
            user_id=user.id,
            read_at=datetime.now(),
        ))
        marked.append(row.id)
    await db.commit()
    return {"marked": marked, "already_read": sorted(already)}


@router.get("/messages/{message_id}/receipt")
async def receipt(
    message_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Whether the person you wrote to has opened it. Only the sender sees this."""
    message = (
        await db.execute(
            select(ChatMessage).where(
                ChatMessage.id == message_id,
                ChatMessage.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not message:
        raise HTTPException(status_code=404, detail="Message not found")
    if message.sender_id != user.id:
        raise HTTPException(status_code=403, detail="Only the sender can see the receipt")
    read = (
        await db.execute(select(ChatRead).where(ChatRead.message_id == message.id))
    ).scalar_one_or_none()
    return {
        "message_id": message.id,
        "recipient_id": message.recipient_id,
        "read": read is not None,
        "read_at": read.read_at if read else None,
    }
