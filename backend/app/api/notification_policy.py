"""The notification policy: who hears about an event, on which channels, at what severity."""
from typing import Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.core.notifications import policy as policy_module
from app.models import InstitutionSettings, User

router = APIRouter(prefix="/notification-policy", tags=["Notification Policy"])


class PolicyEntry(BaseModel):
    roles: Optional[List[str]] = None
    channels: Optional[List[str]] = None
    severity: Optional[str] = None
    enabled: Optional[bool] = None


class PolicyUpdate(BaseModel):
    events: Dict[str, PolicyEntry]


async def _row(db: AsyncSession, org_id: int) -> Optional[InstitutionSettings]:
    return (
        await db.execute(
            select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
        )
    ).scalar_one_or_none()


def _payload(row: Optional[InstitutionSettings]) -> dict:
    overrides = dict(row.notification_policy or {}) if row else {}
    resolved = policy_module.resolve(overrides)
    return {
        "channels": list(policy_module.CHANNELS),
        "severities": list(policy_module.SEVERITIES),
        "roles": ["parent", "teacher", "admin"],
        "events": resolved,
    }


@router.get("")
async def get_policy(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    return _payload(await _row(db, user.organization_id))


@router.patch("")
async def update_policy(
    data: PolicyUpdate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    unknown = [k for k in data.events if k not in policy_module.DEFAULTS]
    if unknown:
        raise HTTPException(status_code=422, detail=f"Unknown event(s): {', '.join(sorted(unknown))}")
    for key, entry in data.events.items():
        if entry.severity is not None and entry.severity not in policy_module.SEVERITIES:
            raise HTTPException(
                status_code=422,
                detail=f"{key}: severity must be one of {', '.join(policy_module.SEVERITIES)}",
            )
        for channel in entry.channels or []:
            if channel not in policy_module.CHANNELS:
                raise HTTPException(status_code=422, detail=f"{key}: unknown channel {channel}")
        for role in entry.roles or []:
            if role not in ("parent", "teacher", "admin"):
                raise HTTPException(status_code=422, detail=f"{key}: unknown role {role}")

    row = await _row(db, user.organization_id)
    if row is None:
        row = InstitutionSettings(organization_id=user.organization_id)
        db.add(row)
    overrides = dict(row.notification_policy or {})
    for key, entry in data.events.items():
        current = dict(overrides.get(key) or {})
        for field in ("roles", "channels", "severity", "enabled"):
            value = getattr(entry, field)
            if value is not None:
                current[field] = value
        overrides[key] = current
    row.notification_policy = overrides
    row.updated_by = user.id
    await db.commit()
    await db.refresh(row)
    return _payload(row)
