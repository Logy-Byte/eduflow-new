"""Push notifications: register a device, and send through FCM when it is configured.

Nothing here runs by default. Without Firebase credentials the send path answers 503 with
a message a person can act on, and registration still works so devices are ready for the
day the credentials arrive.
"""
import json
import os
from datetime import datetime
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission
from app.core.db import get_db
from app.models import DeviceToken, User

router = APIRouter(prefix="/push", tags=["Push notifications"])

NOT_CONFIGURED = (
    "Push notifications are not configured on this server. Set FCM_SERVER_KEY (or "
    "FCM_PROJECT_ID and FCM_SERVICE_ACCOUNT_JSON) in the backend environment to turn them on."
)


class DeviceIn(BaseModel):
    token: str = Field(min_length=8, max_length=4096)
    platform: str = Field(default="android", max_length=20)   # android, ios, web


class PushIn(BaseModel):
    title: str = Field(min_length=1, max_length=120)
    body: str = Field(min_length=1, max_length=500)
    user_id: Optional[int] = None      # staff only: send to one person
    data: Optional[dict] = None


def _server_key() -> Optional[str]:
    return (os.getenv("FCM_SERVER_KEY") or "").strip() or None


def _service_account() -> Optional[dict]:
    raw = (os.getenv("FCM_SERVICE_ACCOUNT_JSON") or "").strip()
    if not raw:
        return None
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return None


def is_configured() -> bool:
    return bool(_server_key() or (_service_account() and os.getenv("FCM_PROJECT_ID")))


@router.get("/status")
async def status(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    """Whether push is switched on here, and how many devices this school has registered."""
    count = len(
        (
            await db.execute(
                select(DeviceToken.id).where(
                    DeviceToken.organization_id == user.organization_id,
                    DeviceToken.is_active.is_(True),
                )
            )
        ).scalars().all()
    )
    return {
        "configured": is_configured(),
        "provider": "fcm" if is_configured() else None,
        "devices": count,
        "message": None if is_configured() else NOT_CONFIGURED,
    }


@router.post("/devices")
async def register_device(
    data: DeviceIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Registers the phone that should receive this person's notifications.

    Registering the same token again just refreshes it, and a token that moves to another
    account is moved rather than duplicated, so a shared phone does not keep the old owner's
    notifications.
    """
    if data.platform not in ("android", "ios", "web"):
        raise HTTPException(status_code=422, detail="platform must be android, ios or web")
    row = (
        await db.execute(select(DeviceToken).where(DeviceToken.token == data.token))
    ).scalar_one_or_none()
    if row:
        row.user_id = user.id
        row.organization_id = user.organization_id
        row.platform = data.platform
        row.is_active = True
        row.last_seen_at = datetime.now()
    else:
        row = DeviceToken(
            organization_id=user.organization_id,
            user_id=user.id,
            token=data.token,
            platform=data.platform,
            is_active=True,
        )
        db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "platform": row.platform, "registered": True}


@router.delete("/devices")
async def unregister_device(
    token: str,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(DeviceToken).where(
                DeviceToken.token == token,
                DeviceToken.user_id == user.id,
                DeviceToken.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="That device is not registered to you")
    row.is_active = False
    await db.commit()
    return {"unregistered": True}


@router.get("/devices")
async def my_devices(user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)):
    rows = (
        await db.execute(
            select(DeviceToken).where(
                DeviceToken.organization_id == user.organization_id,
                DeviceToken.user_id == user.id,
                DeviceToken.is_active.is_(True),
            )
        )
    ).scalars().all()
    return [
        # The token is returned to its owner only, so the app can unregister the
        # device it is looking at without keeping a copy of it elsewhere.
        {"id": r.id, "platform": r.platform, "last_seen_at": r.last_seen_at,
         "token": r.token, "token_tail": r.token[-6:]}
        for r in rows
    ]


async def send_push(tokens: List[str], title: str, body: str, data: Optional[dict] = None) -> dict:
    """Sends through FCM. Raises 503 when this server has no credentials, so a caller
    never mistakes silence for delivery."""
    if not tokens:
        return {"sent": 0, "failed": 0, "skipped": "no devices"}
    if not is_configured():
        raise HTTPException(status_code=503, detail=NOT_CONFIGURED)

    import httpx

    key = _server_key()
    if key:
        payload = {
            "registration_ids": tokens,
            "notification": {"title": title, "body": body},
            "data": data or {},
        }
        async with httpx.AsyncClient(timeout=15.0) as client:
            response = await client.post(
                "https://fcm.googleapis.com/fcm/send",
                json=payload,
                headers={"Authorization": f"key={key}", "Content-Type": "application/json"},
            )
        if response.status_code >= 400:
            raise HTTPException(
                status_code=502,
                detail=f"FCM refused the message ({response.status_code}): {response.text[:200]}",
            )
        result = response.json()
        return {"sent": result.get("success", 0), "failed": result.get("failure", 0)}

    raise HTTPException(
        status_code=503,
        detail=(
            "FCM_SERVICE_ACCOUNT_JSON is set but sending with a service account needs the "
            "google-auth library and the HTTP v1 endpoint. Set FCM_SERVER_KEY for now, or add "
            "google-auth and switch this path over."
        ),
    )


@router.post("/test")
async def send_test(
    data: PushIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Sends one notification to your own devices, so a school can prove the wiring."""
    tokens = [
        r.token
        for r in (
            await db.execute(
                select(DeviceToken).where(
                    DeviceToken.organization_id == user.organization_id,
                    DeviceToken.user_id == user.id,
                    DeviceToken.is_active.is_(True),
                )
            )
        ).scalars().all()
    ]
    if not tokens:
        raise HTTPException(status_code=409, detail="This account has no device registered yet")
    return await send_push(tokens, data.title, data.body, data.data)


@router.post("/send")
async def send_to_user(
    data: PushIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Staff only: notify one person in the school."""
    if not has_any_permission(user, "communications.send", "students.manage", "settings.manage"):
        raise HTTPException(status_code=403, detail="You cannot send notifications")
    if not data.user_id:
        raise HTTPException(status_code=422, detail="user_id is required")
    target = (
        await db.execute(
            select(User.id).where(
                User.id == data.user_id, User.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if target is None:
        raise HTTPException(status_code=404, detail="Person not found")
    tokens = [
        r.token
        for r in (
            await db.execute(
                select(DeviceToken).where(
                    DeviceToken.organization_id == user.organization_id,
                    DeviceToken.user_id == data.user_id,
                    DeviceToken.is_active.is_(True),
                )
            )
        ).scalars().all()
    ]
    if not tokens:
        raise HTTPException(status_code=409, detail="That person has no device registered")
    return await send_push(tokens, data.title, data.body, data.data)
