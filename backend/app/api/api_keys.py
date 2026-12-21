"""API keys for a school's own integrations, and webhooks that tell them when things happen."""
import hashlib
import secrets
from datetime import datetime
from typing import List, Optional

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import ApiKey, User, Webhook

router = APIRouter(tags=["API keys and webhooks"])

WEBHOOK_EVENTS = (
    "fees.payment_recorded",
    "fees.invoice_created",
    "student.created",
    "attendance.marked",
    "admission.application_received",
)


def hash_key(raw: str) -> str:
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


class ApiKeyIn(BaseModel):
    name: str = Field(min_length=1, max_length=120)


class WebhookIn(BaseModel):
    url: str = Field(min_length=8, max_length=500)
    events: List[str] = Field(default_factory=list)


@router.get("/api-keys")
async def list_api_keys(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot see API keys")
    rows = (
        await db.execute(
            select(ApiKey)
            .where(ApiKey.organization_id == user.organization_id)
            .order_by(ApiKey.created_at.desc())
        )
    ).scalars().all()
    return [
        {
            "id": r.id,
            "name": r.name,
            "prefix": r.prefix,
            "created_by": r.created_by,
            "created_at": r.created_at,
            "last_used_at": r.last_used_at,
            "revoked": r.revoked_at is not None,
            "revoked_at": r.revoked_at,
        }
        for r in rows
    ]


@router.post("/api-keys")
async def create_api_key(
    data: ApiKeyIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The key is shown once, here. Only its hash is kept, so it can never be read back."""
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot create API keys")
    raw = "ef_live_" + secrets.token_urlsafe(32)
    row = ApiKey(
        organization_id=user.organization_id,
        name=data.name.strip(),
        prefix=raw[:16],
        key_hash=hash_key(raw),
        created_by=user.id,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "api_key.created",
        entity_type="api_key", entity_id=row.id, details={"name": row.name},
    )
    await db.commit()
    return {
        "id": row.id,
        "name": row.name,
        "api_key": raw,
        "note": "Copy it now. It is not shown again, and it acts as the person who created it.",
    }


@router.delete("/api-keys/{key_id}")
async def revoke_api_key(
    key_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot revoke API keys")
    row = (
        await db.execute(
            select(ApiKey).where(
                ApiKey.id == key_id, ApiKey.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="API key not found")
    row.revoked_at = datetime.now()
    await record_activity(
        db, user.organization_id, user.id, "api_key.revoked",
        entity_type="api_key", entity_id=row.id, details={"name": row.name},
    )
    await db.commit()
    return {"id": key_id, "revoked": True}


@router.get("/webhooks")
async def list_webhooks(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot see webhooks")
    rows = (
        await db.execute(
            select(Webhook)
            .where(Webhook.organization_id == user.organization_id)
            .order_by(Webhook.created_at.desc())
        )
    ).scalars().all()
    return [
        {
            "id": r.id,
            "url": r.url,
            "events": r.events or [],
            "is_active": bool(r.is_active),
            "created_at": r.created_at,
            "last_fired_at": r.last_fired_at,
            "last_status": r.last_status,
            "last_error": r.last_error,
        }
        for r in rows
    ]


def _check_events(events: List[str]) -> List[str]:
    wanted = [e.strip() for e in events if e and e.strip()]
    unknown = [e for e in wanted if e not in WEBHOOK_EVENTS]
    if unknown:
        raise HTTPException(
            status_code=422,
            detail=f"Unknown event(s): {', '.join(sorted(unknown))}. Known: {', '.join(WEBHOOK_EVENTS)}",
        )
    return wanted


@router.post("/webhooks")
async def create_webhook(
    data: WebhookIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot add webhooks")
    if not data.url.lower().startswith(("http://", "https://")):
        raise HTTPException(status_code=422, detail="url must start with http:// or https://")
    events = _check_events(data.events)
    secret = secrets.token_hex(24)
    row = Webhook(
        organization_id=user.organization_id,
        url=data.url.strip(),
        events=events,
        secret=secret,
        is_active=True,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "webhook.created",
        entity_type="webhook", entity_id=row.id, details={"url": row.url, "events": events},
    )
    await db.commit()
    return {
        "id": row.id,
        "url": row.url,
        "events": events,
        "secret": secret,
        "note": "Each request carries X-EduFlow-Signature: sha256=<hmac of the body with this secret>.",
    }


@router.delete("/webhooks/{webhook_id}")
async def delete_webhook(
    webhook_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot remove webhooks")
    row = (
        await db.execute(
            select(Webhook).where(
                Webhook.id == webhook_id, Webhook.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Webhook not found")
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id, "webhook.deleted",
        entity_type="webhook", entity_id=webhook_id, details={"url": row.url},
    )
    await db.commit()
    return {"id": webhook_id, "deleted": True}


@router.post("/webhooks/{webhook_id}/test")
async def test_webhook(
    webhook_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Sends one sample event now, so a school can see the shape and confirm its endpoint."""
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot test webhooks")
    row = (
        await db.execute(
            select(Webhook).where(
                Webhook.id == webhook_id, Webhook.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Webhook not found")
    status_code, error = await deliver(row, "webhook.test", {"message": "EduFlow test event"})
    await db.commit()
    return {"id": webhook_id, "status": status_code, "error": error}


async def deliver(webhook: Webhook, event: str, payload: dict) -> tuple:
    """Post one event to one endpoint and remember how it went."""
    import hashlib as _hashlib
    import hmac
    import json

    import httpx

    body = json.dumps({"event": event, "data": payload, "sent_at": datetime.now().isoformat()})
    signature = hmac.new((webhook.secret or "").encode("utf-8"), body.encode("utf-8"), _hashlib.sha256).hexdigest()
    status_code = None
    error = None
    try:
        async with httpx.AsyncClient(timeout=8.0) as client:
            response = await client.post(
                webhook.url,
                content=body,
                headers={
                    "Content-Type": "application/json",
                    "X-EduFlow-Event": event,
                    "X-EduFlow-Signature": f"sha256={signature}",
                },
            )
        status_code = response.status_code
        if response.status_code >= 400:
            error = response.text[:300]
    except Exception as exc:  # a dead endpoint must never break the request that fired it
        error = str(exc)[:300]
    webhook.last_status = status_code
    webhook.last_error = error
    webhook.last_fired_at = datetime.now()
    return status_code, error


async def dispatch_event(db: AsyncSession, organization_id: int, event: str, payload: dict) -> int:
    """Send one event to every active webhook in the school that listens for it.

    Called from the routes that record the thing, after their own commit, so a school
    that is not using webhooks pays nothing for them.
    """
    if event not in WEBHOOK_EVENTS:
        return 0
    rows = (
        await db.execute(
            select(Webhook).where(
                Webhook.organization_id == organization_id, Webhook.is_active.is_(True)
            )
        )
    ).scalars().all()
    sent = 0
    for hook in rows:
        if event in (hook.events or []):
            await deliver(hook, event, payload)
            sent += 1
    if sent:
        await db.commit()
    return sent
