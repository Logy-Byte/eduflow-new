from typing import List
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.config import settings
from app.core.db import get_db
from app.models import Organization, Plan, SubscriptionPayment, User

router = APIRouter(prefix="/plans", tags=["SaaS Subscription Plans"])


@router.get("")
async def list_plans(db: AsyncSession = Depends(get_db)):
    res = await db.execute(select(Plan).where(Plan.is_active == True).order_by(Plan.id))
    plans = res.scalars().all()
    return [
        {
            "id": p.id,
            "name": p.name,
            "slug": p.slug,
            "description": p.description,
            "monthly_price": p.monthly_price,
            "annual_price": p.annual_price,
            "currency": p.currency,
            "features": p.features,
            "limits": p.limits,
            "is_popular": p.is_popular,
        }
        for p in plans
    ]


@router.post("/{plan_id}/checkout")
async def checkout_plan(
    plan_id: int,
    billing_cycle: str = "monthly",
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    p_res = await db.execute(select(Plan).where(Plan.id == plan_id, Plan.is_active == True))
    plan = p_res.scalar_one_or_none()
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")

    amount = plan.annual_price if billing_cycle == "annual" else plan.monthly_price

    if settings.payment_simulation_enabled:
        # Simulated payment for demo / testing
        payment = SubscriptionPayment(
            organization_id=user.organization_id,
            plan_id=plan.id,
            amount=amount,
            currency=plan.currency,
            billing_cycle=billing_cycle,
            razorpay_order_id=f"sim_order_{user.organization_id}_{plan.id}",
            razorpay_payment_id=f"sim_pay_{user.organization_id}_{plan.id}",
            status="captured",
        )
        db.add(payment)
        user.organization.plan_id = plan.id
        user.organization.subscription_status = "active"
        await db.commit()
        return {
            "status": "success",
            "simulated": True,
            "message": f"Successfully activated plan '{plan.name}'",
        }

    return {
        "status": "order_created",
        "key_id": settings.RAZORPAY_KEY_ID,
        "amount": int(amount * 100),
        "currency": plan.currency,
        "name": user.organization.name,
        "description": f"Subscription for {plan.name} ({billing_cycle})",
    }
