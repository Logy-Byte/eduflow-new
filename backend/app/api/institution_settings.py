"""Per-institution settings: attendance mode, grading scheme, fee cycle,
academic-year structure, marks visibility and the notification switches.

Nothing here changes a default: a school that never saves anything keeps the
behaviour it has today.
"""
from typing import Dict, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import InstitutionSettings, User

router = APIRouter(prefix="/institution-settings", tags=["Institution Settings"])

DEFAULTS = {
    "school_wing_enabled": True,
    "college_wing_enabled": False,
    "term_model": "year",
    "attendance_mode": "daily",
    "grading_scheme": "percentage",
    "fee_cycle": "monthly",
    "academic_year_structure": "two_term",
    "marks_visibility": "after_publish",
    "custom_roles_enabled": True,
}

ALLOWED = {
    "term_model": {"year", "semester"},
    "attendance_mode": {"daily", "period"},
    "grading_scheme": {"percentage", "letter", "gpa"},
    "fee_cycle": {"monthly", "quarterly", "term", "annual"},
    "academic_year_structure": {"two_term", "three_term", "annual"},
    "marks_visibility": {"after_publish", "always", "hidden"},
}


class SettingsUpdate(BaseModel):
    school_wing_enabled: Optional[bool] = None
    college_wing_enabled: Optional[bool] = None
    term_model: Optional[str] = None
    attendance_mode: Optional[str] = None
    grading_scheme: Optional[str] = None
    fee_cycle: Optional[str] = None
    academic_year_structure: Optional[str] = None
    marks_visibility: Optional[str] = None
    notification_toggles: Optional[Dict[str, bool]] = None
    # Online payment. The secret is write-only: it is never returned.
    payments_enabled: Optional[bool] = None
    razorpay_key_id: Optional[str] = None
    razorpay_key_secret: Optional[str] = None
    razorpay_webhook_secret: Optional[str] = None
    # On by default; the owner reversed the view-only decision on 22 December.
    custom_roles_enabled: Optional[bool] = None


def _payload(row: Optional[InstitutionSettings]) -> dict:
    data = dict(DEFAULTS)
    data["notification_toggles"] = {}
    if row is not None:
        for key in DEFAULTS:
            value = getattr(row, key, None)
            if value is not None:
                data[key] = value
        data["notification_toggles"] = dict(row.notification_toggles or {})
        data["updated_at"] = row.updated_at.isoformat() if row.updated_at else None
        data["payments_enabled"] = bool(row.payments_enabled)
        data["razorpay_key_id"] = row.razorpay_key_id or ""
        data["razorpay_key_secret_set"] = bool((row.razorpay_key_secret or "").strip())
        data["razorpay_webhook_secret_set"] = bool((row.razorpay_webhook_secret or "").strip())
    else:
        data["updated_at"] = None
        data["payments_enabled"] = False
        data["razorpay_key_id"] = ""
        data["razorpay_key_secret_set"] = False
        data["razorpay_webhook_secret_set"] = False
    data["allowed"] = {k: sorted(v) for k, v in ALLOWED.items()}
    return data


async def _row(db: AsyncSession, org_id: int) -> Optional[InstitutionSettings]:
    res = await db.execute(
        select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
    )
    return res.scalar_one_or_none()


@router.get("")
async def get_settings(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    return _payload(await _row(db, user.organization_id))


@router.patch("")
async def update_settings(
    data: SettingsUpdate,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    changes = data.model_dump(exclude_unset=True)
    for key, allowed in ALLOWED.items():
        if key in changes and changes[key] is not None and changes[key] not in allowed:
            raise HTTPException(
                status_code=422,
                detail=f"{key} must be one of {', '.join(sorted(allowed))}",
            )
    row = await _row(db, user.organization_id)
    if row is None:
        row = InstitutionSettings(organization_id=user.organization_id, **DEFAULTS)
        db.add(row)
    for key, value in changes.items():
        if value is None:
            continue
        if key in ("razorpay_key_secret", "razorpay_webhook_secret") and not str(value).strip():
            continue
        setattr(row, key, value)
    # A college cannot be switched on without a term model that matches it, and a
    # school-only institution always keeps the year model.
    school_on = changes.get("school_wing_enabled", getattr(row, "school_wing_enabled", True))
    college_on = changes.get("college_wing_enabled", getattr(row, "college_wing_enabled", False))
    if not school_on and not college_on:
        raise HTTPException(status_code=422, detail="Turn on at least one wing: school or college")
    if college_on and not school_on:
        row.term_model = "semester"
    row.updated_by = user.id
    await db.commit()
    await db.refresh(row)
    return _payload(row)
