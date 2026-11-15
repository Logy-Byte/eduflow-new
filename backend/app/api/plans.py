from typing import List
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import Plan, User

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

    raise HTTPException(
        status_code=501,
        detail="Online plan payment is not available yet. Contact the platform team to change your plan.",
    )
