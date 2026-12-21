from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, WebSocket, WebSocketDisconnect
from sqlalchemy import delete, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import ChatMessage, User
from app.schemas.schemas import ChatMessageCreate, ChatMessageOut

router = APIRouter(prefix="/chat", tags=["Communication & Chat"])


@router.get("/messages", response_model=List[ChatMessageOut])
async def list_messages(
    channel: Optional[str] = "general",
    recipient_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(ChatMessage)
        .options(selectinload(ChatMessage.sender))
        .where(ChatMessage.organization_id == user.organization_id)
    )
    if recipient_id:
        query = query.where(
            ((ChatMessage.sender_id == user.id) & (ChatMessage.recipient_id == recipient_id))
            | ((ChatMessage.sender_id == recipient_id) & (ChatMessage.recipient_id == user.id))
        )
    else:
        # The school-wide channel only shows messages meant for everyone, never direct messages.
        query = query.where(ChatMessage.channel == channel, ChatMessage.recipient_id.is_(None))

    res = await db.execute(query.order_by(ChatMessage.created_at.asc()).limit(100))
    messages = res.scalars().all()

    return [
        {
            "id": m.id,
            "sender_id": m.sender_id,
            "sender_name": m.sender.full_name if m.sender else None,
            "recipient_id": m.recipient_id,
            "channel": m.channel,
            "message": m.message,
            "created_at": m.created_at,
        }
        for m in messages
    ]


@router.post("/messages", response_model=ChatMessageOut)
async def send_message(
    data: ChatMessageCreate,
    user: User = Depends(require_permission("chat.use")),
    db: AsyncSession = Depends(get_db),
):
    if data.recipient_id is not None:
        found = await db.execute(
            select(User.id).where(User.id == data.recipient_id, User.organization_id == user.organization_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=404, detail="Recipient not found")
    msg = ChatMessage(
        organization_id=user.organization_id,
        sender_id=user.id,
        recipient_id=data.recipient_id,
        channel=data.channel or "general",
        message=data.message,
    )
    db.add(msg)
    await db.commit()
    await db.refresh(msg)

    return {
        "id": msg.id,
        "sender_id": user.id,
        "sender_name": user.full_name,
        "recipient_id": msg.recipient_id,
        "channel": msg.channel,
        "message": msg.message,
        "created_at": msg.created_at,
    }


@router.delete("/messages/{message_id}")
async def delete_message(
    message_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Withdraws a message. Its sender can always take back their own; anyone holding
    chat.manage can remove any message in the school. Either way it is audited, because a
    removed message is a thing people ask about later."""
    from app.api.deps import has_any_permission, record_activity

    row = (
        await db.execute(
            select(ChatMessage).where(
                ChatMessage.id == message_id,
                ChatMessage.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Message not found")

    is_sender = row.sender_id == user.id
    can_manage = has_any_permission(user, "chat.manage", "settings.manage")
    if not (is_sender or can_manage):
        raise HTTPException(status_code=403, detail="Only the sender or a messaging manager can remove a message")

    kept = {"sender_id": row.sender_id, "recipient_id": row.recipient_id,
            "channel": row.channel, "message": row.message}
    # A read receipt points at the message, so it goes with it; the audit entry keeps
    # the message itself, which is what anyone asking about it needs.
    from app.models import ChatRead

    await db.execute(delete(ChatRead).where(ChatRead.message_id == row.id))
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id,
        "chat.message_deleted" if is_sender else "chat.message_removed_by_manager",
        entity_type="chat_message", entity_id=message_id,
        details=kept,
    )
    await db.commit()
    return {"id": message_id, "deleted": True}
