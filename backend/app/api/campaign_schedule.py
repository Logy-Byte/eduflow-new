"""Scheduling and repeating a campaign: queue it for a date, repeat it monthly."""
from datetime import datetime, timedelta, timezone
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import CommunicationCampaign, User

router = APIRouter(prefix="/communications/campaigns", tags=["Campaign scheduling"])

REPEATS = ("none", "daily", "weekly", "monthly")


class ScheduleIn(BaseModel):
    send_at: Optional[datetime] = None      # None clears the schedule
    repeat: str = "none"
    ends_on: Optional[datetime] = None


def _next_run(send_at: datetime, repeat: str) -> Optional[datetime]:
    if repeat == "daily":
        return send_at + timedelta(days=1)
    if repeat == "weekly":
        return send_at + timedelta(days=7)
    if repeat == "monthly":
        month = send_at.month + 1
        year = send_at.year + (month > 12)
        month = 1 if month > 12 else month
        day = min(send_at.day, 28)
        return send_at.replace(year=year, month=month, day=day)
    return None


def _out(row: CommunicationCampaign) -> dict:
    return {
        "id": row.id,
        "name": row.name,
        "channel": row.channel,
        "status": row.status,
        "send_at": getattr(row, "send_at", None),
        "repeat": getattr(row, "repeat", "none") or "none",
        "ends_on": getattr(row, "ends_on", None),
        "last_run_at": getattr(row, "last_run_at", None),
        "runs": getattr(row, "run_count", 0) or 0,
    }


async def _load(db: AsyncSession, campaign_id: int, user: User) -> CommunicationCampaign:
    row = (
        await db.execute(
            select(CommunicationCampaign).where(
                CommunicationCampaign.id == campaign_id,
                CommunicationCampaign.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Campaign not found")
    return row


@router.put("/{campaign_id}/schedule")
async def schedule_campaign(
    campaign_id: int,
    data: ScheduleIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Queues a campaign for a date, optionally repeating. Clearing send_at unschedules it."""
    if not has_any_permission(user, "communications.manage", "settings.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot schedule campaigns")
    if data.repeat not in REPEATS:
        raise HTTPException(status_code=422, detail=f"repeat must be one of {', '.join(REPEATS)}")
    row = await _load(db, campaign_id, user)
    if data.send_at is not None and data.send_at < datetime.now(data.send_at.tzinfo):
        raise HTTPException(status_code=422, detail="send_at is in the past")
    if data.ends_on is not None and data.send_at is not None and data.ends_on < data.send_at:
        raise HTTPException(status_code=422, detail="ends_on is before send_at")

    row.send_at = data.send_at
    row.repeat = data.repeat if data.send_at else "none"
    row.ends_on = data.ends_on if data.repeat != "none" else None
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "communications.campaign_scheduled",
        entity_type="campaign", entity_id=row.id,
        details={"send_at": str(row.send_at), "repeat": row.repeat},
    )
    await db.commit()
    return _out(row)


@router.get("/due")
async def due_campaigns(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """What is due to go out now: anything scheduled at or before now and still active."""
    if not has_any_permission(user, "communications.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot see campaigns")
    now = datetime.now(timezone.utc)
    rows = (
        await db.execute(
            select(CommunicationCampaign).where(
                CommunicationCampaign.organization_id == user.organization_id,
                CommunicationCampaign.status == "active",
                CommunicationCampaign.send_at.isnot(None),
                CommunicationCampaign.send_at <= now,
            )
        )
    ).scalars().all()
    return [_out(r) for r in rows]


@router.post("/dispatch-due")
async def dispatch_due(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Marks what is due as sent and moves a repeating campaign to its next date.

    Safe to call from a scheduler as often as it likes: a campaign that already ran for
    this slot is not run again, and a repeat whose end date has passed stops.
    """
    if not has_any_permission(user, "communications.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot dispatch campaigns")
    now = datetime.now(timezone.utc)
    rows = (
        await db.execute(
            select(CommunicationCampaign).where(
                CommunicationCampaign.organization_id == user.organization_id,
                CommunicationCampaign.status == "active",
                CommunicationCampaign.send_at.isnot(None),
                CommunicationCampaign.send_at <= now,
            )
        )
    ).scalars().all()

    dispatched = []
    for row in rows:
        dispatched.append({"id": row.id, "name": row.name, "run_for": row.send_at})
        row.last_run_at = row.send_at
        row.run_count = (getattr(row, "run_count", 0) or 0) + 1
        if (getattr(row, "repeat", "none") or "none") == "none":
            row.send_at = None
            row.status = "completed"
            continue
        nxt = _next_run(row.send_at, row.repeat)
        if row.ends_on is not None and nxt is not None and nxt > row.ends_on:
            row.send_at = None
            row.status = "completed"
        else:
            row.send_at = nxt
    await db.commit()
    if dispatched:
        await record_activity(
            db, user.organization_id, user.id, "communications.campaigns_dispatched",
            entity_type="campaign", entity_id=None,
            details={"count": len(dispatched), "campaigns": [d["id"] for d in dispatched]},
        )
        await db.commit()
    return {"dispatched": len(dispatched), "campaigns": dispatched}
