"""Subscription plans and the upgrade checkout.

The checkout rides on the same Razorpay switch as fee collection, which is off by default
on a school. While it is off, asking to pay for a plan answers 503 with the reason instead
of pretending to work. Activation itself is a signature check, so it can be tested without
talking to the gateway.
"""
import hashlib
import hmac
import json
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import InstitutionSettings, Organization, Plan, SubscriptionPayment, User

router = APIRouter(prefix="/billing", tags=["Subscription billing"])

RAZORPAY_API = "https://api.razorpay.com/v1"


class CheckoutIn(BaseModel):
    plan_slug: str = Field(min_length=1, max_length=60)
    cycle: str = Field(default="monthly", pattern="^(monthly|annual)$")


class ConfirmIn(BaseModel):
    razorpay_order_id: str
    razorpay_payment_id: str
    razorpay_signature: str
    plan_slug: str
    cycle: str = "monthly"


def _plan_out(plan: Plan) -> dict:
    return {
        "slug": plan.slug,
        "name": plan.name,
        "description": plan.description,
        "monthly_price": plan.monthly_price,
        "annual_price": plan.annual_price,
        "currency": plan.currency,
        "features": plan.features or [],
        "limits": plan.limits or {},
        "is_popular": bool(plan.is_popular),
    }


async def _settings(db: AsyncSession, org_id: int) -> Optional[InstitutionSettings]:
    return (
        await db.execute(
            select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
        )
    ).scalar_one_or_none()


def _switch_state(row: Optional[InstitutionSettings]) -> dict:
    key_id = (row.razorpay_key_id or "").strip() if row else ""
    key_secret = (row.razorpay_key_secret or "").strip() if row else ""
    enabled = bool(row and row.payments_enabled and key_id and key_secret)
    return {
        "enabled": enabled,
        "key_id": key_id if enabled else None,
        "key_secret": key_secret if enabled else None,
        "message": None if enabled else (
            "Card payments are switched off for this school. A platform administrator turns "
            "Razorpay on and adds the keys in settings before a plan can be paid for."
        ),
    }


@router.get("/plans")
async def list_plans(db: AsyncSession = Depends(get_db)):
    """The catalogue, public so a school can see what it could move to."""
    rows = (await db.execute(select(Plan).order_by(Plan.monthly_price))).scalars().all()
    return [_plan_out(p) for p in rows]


@router.get("/current")
async def current_subscription(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    org = await db.get(Organization, user.organization_id)
    settings_row = await _settings(db, user.organization_id)
    plan = await db.get(Plan, org.plan_id) if org and org.plan_id else None
    return {
        "plan": _plan_out(plan) if plan else None,
        "subscription_status": org.subscription_status if org else None,
        "trial_ends_at": getattr(org, "trial_ends_at", None) if org else None,
        "payments": {
            "enabled": bool(settings_row and settings_row.payments_enabled),
            "message": _switch_state(settings_row)["message"],
        },
    }


@router.post("/checkout")
async def start_checkout(
    data: CheckoutIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Creates the gateway order for a plan. Refuses plainly while the switch is off."""
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="Only the school owner can change the plan")
    plan = (
        await db.execute(select(Plan).where(Plan.slug == data.plan_slug))
    ).scalar_one_or_none()
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    amount = plan.annual_price if data.cycle == "annual" else plan.monthly_price
    if not amount or amount <= 0:
        raise HTTPException(status_code=422, detail="That plan has no price on this cycle")

    state = _switch_state(await _settings(db, user.organization_id))
    if not state["enabled"]:
        raise HTTPException(status_code=503, detail=state["message"])

    import httpx

    payload = {
        "amount": int(round(amount * 100)),
        "currency": plan.currency or "INR",
        "receipt": f"plan-{plan.slug}-{data.cycle}-{user.organization_id}-{int(datetime.now().timestamp())}",
        "notes": {"plan": plan.slug, "cycle": data.cycle, "organization_id": user.organization_id},
    }
    async with httpx.AsyncClient(timeout=20.0) as client:
        response = await client.post(
            f"{RAZORPAY_API}/orders",
            json=payload,
            auth=(state["key_id"], state["key_secret"]),
        )
    if response.status_code >= 400:
        raise HTTPException(
            status_code=502,
            detail=f"The payment gateway refused the order ({response.status_code}): {response.text[:200]}",
        )
    order = response.json()
    return {
        "order_id": order.get("id"),
        "amount": payload["amount"],
        "currency": payload["currency"],
        "key_id": state["key_id"],
        "plan": plan.slug,
        "cycle": data.cycle,
        "note": "Pay with this order id, then post the payment id and signature back to /billing/confirm.",
    }


@router.post("/confirm")
async def confirm_checkout(
    data: ConfirmIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Activates the plan once the gateway's signature checks out against the school's secret."""
    if not has_any_permission(user, "settings.manage"):
        raise HTTPException(status_code=403, detail="Only the school owner can change the plan")
    state = _switch_state(await _settings(db, user.organization_id))
    if not state["enabled"]:
        raise HTTPException(status_code=503, detail=state["message"])

    expected = hmac.new(
        state["key_secret"].encode(),
        f"{data.razorpay_order_id}|{data.razorpay_payment_id}".encode(),
        hashlib.sha256,
    ).hexdigest()
    if not hmac.compare_digest(expected, data.razorpay_signature):
        raise HTTPException(status_code=422, detail="That payment signature does not match this school's keys")

    plan = (
        await db.execute(select(Plan).where(Plan.slug == data.plan_slug))
    ).scalar_one_or_none()
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")

    amount = plan.annual_price if data.cycle == "annual" else plan.monthly_price
    org = await db.get(Organization, user.organization_id)
    org.plan_id = plan.id
    org.subscription_status = "active"
    db.add(SubscriptionPayment(
        organization_id=org.id,
        plan_id=plan.id,
        amount=amount,
        currency=plan.currency or "INR",
        billing_cycle=data.cycle,
        razorpay_order_id=data.razorpay_order_id,
        razorpay_payment_id=data.razorpay_payment_id,
        status="captured",
        paid_at=datetime.now(),
    ))
    await record_activity(
        db, org.id, user.id, "billing.plan_activated",
        entity_type="organization", entity_id=org.id,
        details={"plan": plan.slug, "cycle": data.cycle, "amount": amount,
                 "order_id": data.razorpay_order_id},
    )
    await db.commit()
    return {"plan": plan.slug, "cycle": data.cycle, "subscription_status": "active",
            "amount": amount}
