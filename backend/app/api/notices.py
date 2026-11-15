from typing import List, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Notice, User
from app.schemas.schemas import NoticeCreate, NoticeOut

router = APIRouter(prefix="/notices", tags=["Notice Board & Circulars"])


@router.get("", response_model=List[NoticeOut])
async def list_notices(
    audience: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(Notice)
        .options(selectinload(Notice.publisher))
        .where(Notice.organization_id == user.organization_id)
    )
    if audience:
        query = query.where(Notice.target_audience.in_(["all", audience]))

    res = await db.execute(query.order_by(Notice.created_at.desc()))
    notices = res.scalars().all()

    return [
        {
            "id": n.id,
            "title": n.title,
            "content": n.content,
            "target_audience": n.target_audience,
            "priority": n.priority,
            "attachment_url": n.attachment_url,
            "created_at": n.created_at,
            "publisher_name": n.publisher.full_name if n.publisher else "Principal Office",
        }
        for n in notices
    ]


@router.post("", response_model=NoticeOut)
async def publish_notice(
    data: NoticeCreate,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("notices.manage")),
    db: AsyncSession = Depends(get_db),
):
    notice = Notice(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        title=data.title,
        content=data.content,
        target_audience=data.target_audience or "all",
        priority=data.priority or "normal",
        attachment_url=data.attachment_url,
        published_by=user.id,
    )
    db.add(notice)
    await db.commit()
    await db.refresh(notice)

    # Queue sport or competition notifications via Mailflow
    try:
        from app.core.notifications.email_service import email_service
        text_lower = f"{notice.title} {notice.content}".lower()
        if "sport" in text_lower or "athletic" in text_lower or "tournament" in text_lower:
            background_tasks.add_task(
                email_service.send_email,
                template_key="sport_notification",
                to_email=user.email,
                context={
                    "student_name": "Students & Parents",
                    "school_name": "EduFlow Academy",
                    "sport_name": notice.title,
                    "event_date": "Upcoming Event",
                    "venue": "School Sports Complex",
                    "details": notice.content[:300],
                    "rsvp_url": "/notices",
                },
            )
        elif "competition" in text_lower or "contest" in text_lower or "olympiad" in text_lower:
            background_tasks.add_task(
                email_service.send_email,
                template_key="competition_notification",
                to_email=user.email,
                context={
                    "student_name": "Students & Parents",
                    "school_name": "EduFlow Academy",
                    "competition_name": notice.title,
                    "category": "Extracurricular",
                    "registration_deadline": "Check notice details",
                    "event_date": "Upcoming Event",
                    "guidelines_url": "/notices",
                },
            )
    except Exception as e:
        print(f"[EduFlow Notices] Notice email notification failed: {e}", flush=True)

    return {
        "id": notice.id,
        "title": notice.title,
        "content": notice.content,
        "target_audience": notice.target_audience,
        "priority": notice.priority,
        "attachment_url": notice.attachment_url,
        "created_at": notice.created_at,
        "publisher_name": user.full_name,
    }
