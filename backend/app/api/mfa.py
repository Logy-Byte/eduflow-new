"""Two-factor sign-in for a school's own logins: set up, turn on, turn off."""
from datetime import datetime
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, record_activity
from app.core.db import get_db
from app.core.totp import (
    generate_secret,
    new_recovery_codes,
    provisioning_uri,
    use_recovery_code,
    verify_code,
)
from app.models import User

router = APIRouter(prefix="/mfa", tags=["Two-factor sign-in"])


class CodeIn(BaseModel):
    code: str


@router.get("/status")
async def mfa_status(user: User = Depends(get_current_user)):
    return {
        "enabled": bool(user.mfa_enabled),
        "enabled_at": user.mfa_enabled_at,
        "recovery_codes_left": len(user.mfa_recovery_codes or []),
    }


@router.post("/setup")
async def start_setup(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Hands back a secret and the otpauth link an authenticator app scans. Nothing is
    enforced until the first code is confirmed, so a lost secret cannot lock anyone out."""
    if user.mfa_enabled:
        raise HTTPException(status_code=409, detail="Two-factor sign-in is already on")
    secret = generate_secret()
    user.mfa_secret = secret
    user.mfa_enabled = False
    await db.commit()
    return {
        "secret": secret,
        "otpauth_url": provisioning_uri(secret, user.email),
        "digits": 6,
        "period_seconds": 30,
    }


@router.post("/enable")
async def enable(
    data: CodeIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if user.mfa_enabled:
        raise HTTPException(status_code=409, detail="Two-factor sign-in is already on")
    if not user.mfa_secret:
        raise HTTPException(status_code=409, detail="Start the setup first")
    if not verify_code(user.mfa_secret, data.code):
        raise HTTPException(status_code=422, detail="That code does not match. Check the app and try again.")

    plain, hashed = new_recovery_codes()
    user.mfa_enabled = True
    user.mfa_recovery_codes = hashed
    user.mfa_enabled_at = datetime.now()
    await record_activity(
        db, user.organization_id, user.id, "auth.mfa_enabled",
        entity_type="user", entity_id=user.id, details={},
    )
    await db.commit()
    return {
        "enabled": True,
        "recovery_codes": plain,
        "note": "Each recovery code works once. Keep them somewhere off the phone.",
    }


@router.post("/disable")
async def disable(
    data: CodeIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Turning it off needs a live code or a recovery code, so a borrowed session cannot."""
    if not user.mfa_enabled:
        raise HTTPException(status_code=409, detail="Two-factor sign-in is not on")
    ok = verify_code(user.mfa_secret, data.code)
    if not ok:
        ok, left = use_recovery_code(data.code, user.mfa_recovery_codes)
        if ok:
            user.mfa_recovery_codes = left
    if not ok:
        raise HTTPException(status_code=422, detail="That code does not match. Check the app and try again.")

    user.mfa_enabled = False
    user.mfa_secret = None
    user.mfa_recovery_codes = []
    user.mfa_enabled_at = None
    await record_activity(
        db, user.organization_id, user.id, "auth.mfa_disabled",
        entity_type="user", entity_id=user.id, details={},
    )
    await db.commit()
    return {"enabled": False}


@router.post("/recovery-codes")
async def regenerate_recovery_codes(
    data: CodeIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """A fresh set, replacing the old ones. Needs a live code."""
    if not user.mfa_enabled:
        raise HTTPException(status_code=409, detail="Two-factor sign-in is not on")
    if not verify_code(user.mfa_secret, data.code):
        raise HTTPException(status_code=422, detail="That code does not match. Check the app and try again.")
    plain, hashed = new_recovery_codes()
    user.mfa_recovery_codes = hashed
    await record_activity(
        db, user.organization_id, user.id, "auth.mfa_recovery_regenerated",
        entity_type="user", entity_id=user.id, details={},
    )
    await db.commit()
    return {"recovery_codes": plain}
