"""The notification matrix: one switch per major action, per institution."""
from typing import Dict

from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.core.notifications import notification_matrix as registry
from app.core.notifications.email_service import email_service
from app.models import InstitutionSettings, User

router = APIRouter(prefix="/notification-matrix", tags=["Notification Matrix"])


class ToggleUpdate(BaseModel):
    toggles: Dict[str, bool]


async def _row(db: AsyncSession, org_id: int):
    res = await db.execute(
        select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
    )
    return res.scalar_one_or_none()


@router.get("")
async def get_matrix(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = await _row(db, user.organization_id)
    toggles = dict(row.notification_toggles or {}) if row else {}
    actions = registry.matrix(toggles, email_service.templates.keys())
    return {
        "actions": actions,
        "missing_templates": sorted({a["template"] for a in actions if not a["template_configured"]}),
        "disabled": sorted(a["key"] for a in actions if not a["enabled"]),
    }


@router.patch("")
async def update_matrix(
    data: ToggleUpdate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    unknown = [k for k in data.toggles if k not in registry.BY_KEY]
    if unknown:
        from fastapi import HTTPException
        raise HTTPException(status_code=422, detail=f"Unknown action(s): {', '.join(sorted(unknown))}")
    row = await _row(db, user.organization_id)
    if row is None:
        row = InstitutionSettings(organization_id=user.organization_id)
        db.add(row)
    toggles = dict(row.notification_toggles or {})
    toggles.update({k: bool(v) for k, v in data.toggles.items()})
    row.notification_toggles = toggles
    row.updated_by = user.id
    await db.commit()
    await db.refresh(row)
    actions = registry.matrix(toggles, email_service.templates.keys())
    return {
        "actions": actions,
        "missing_templates": sorted({a["template"] for a in actions if not a["template_configured"]}),
        "disabled": sorted(a["key"] for a in actions if not a["enabled"]),
    }
