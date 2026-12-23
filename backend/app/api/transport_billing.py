"""Billing the transport fee head: what each rider owes for a month, and the invoices for it."""
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import (
    FeeInvoice,
    StudentProfile,
    TransportAssignment,
    TransportRoute,
    TransportStop,
    User,
)

router = APIRouter(prefix="/transport-billing", tags=["Transport fee head"])


class BillingIn(BaseModel):
    month: str = Field(pattern=r"^\d{4}-\d{2}$")   # YYYY-MM
    class_id: Optional[int] = None
    due_date: Optional[date] = None
    dry_run: bool = False


def _month_bounds(month: str):
    year, mon = (int(part) for part in month.split("-"))
    if not 1 <= mon <= 12:
        raise HTTPException(status_code=422, detail="month must be like 2027-01")
    start = date(year, mon, 1)
    end = date(year + (mon == 12), (mon % 12) + 1, 1)
    last_day = date.fromordinal(end.toordinal() - 1)
    return start, last_day


def _title(month: str) -> str:
    return f"Transport fee {month}"


async def _rider_fees(db: AsyncSession, org_id: int, class_id: Optional[int]):
    """Every rider with their fee for the month: the stop's fee if it has one, else the route's."""
    query = (
        select(TransportAssignment, TransportRoute, TransportStop, StudentProfile, User)
        .join(TransportRoute, TransportAssignment.route_id == TransportRoute.id)
        .outerjoin(TransportStop, TransportAssignment.stop_id == TransportStop.id)
        .join(StudentProfile, TransportAssignment.student_id == StudentProfile.id)
        .join(User, StudentProfile.user_id == User.id)
        .where(
            TransportAssignment.organization_id == org_id,
            TransportRoute.is_active.is_(True),
        )
    )
    if class_id:
        query = query.where(
            TransportAssignment.student_id.in_(
                select(StudentProfile.id).where(
                    StudentProfile.organization_id == org_id, StudentProfile.class_id == class_id
                )
            )
        )
    rows = (await db.execute(query)).all()
    out = []
    for assignment, route, stop, profile, learner in rows:
        fee = stop.monthly_fee if (stop is not None and stop.monthly_fee is not None) else (route.monthly_fee or 0)
        out.append(
            {
                "student_id": assignment.student_id,
                "student_name": learner.full_name if learner else None,
                "admission_number": profile.admission_number if profile else None,
                "route_id": route.id,
                "route_name": route.name,
                "stop_id": stop.id if stop is not None else None,
                "stop_name": stop.name if stop is not None else None,
                "amount": round(float(fee or 0), 2),
            }
        )
    return out


@router.get("/preview")
async def preview(
    month: str,
    class_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Who would be billed and for how much, before anything is created."""
    if not has_any_permission(user, "fees.manage", "fees.collect", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot bill transport fees")
    _month_bounds(month)
    riders = await _rider_fees(db, user.organization_id, class_id)
    already = set(
        (
            await db.execute(
                select(FeeInvoice.student_id).where(
                    FeeInvoice.organization_id == user.organization_id,
                    FeeInvoice.title == _title(month),
                )
            )
        ).scalars().all()
    )
    for rider in riders:
        rider["already_billed"] = rider["student_id"] in already
        rider["will_bill"] = rider["amount"] > 0 and not rider["already_billed"]
    return {
        "month": month,
        "riders": len(riders),
        "to_bill": sum(1 for r in riders if r["will_bill"]),
        "total": round(sum(r["amount"] for r in riders if r["will_bill"]), 2),
        "zero_fee": sum(1 for r in riders if r["amount"] <= 0),
        "already_billed": sum(1 for r in riders if r["already_billed"]),
        "rows": riders,
    }


@router.post("/run")
async def run_billing(
    data: BillingIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Creates one transport invoice per rider for the month. A rider already billed for that
    month is skipped, so running it twice cannot charge anyone twice."""
    if not has_any_permission(user, "fees.manage"):
        raise HTTPException(status_code=403, detail="You cannot bill transport fees")
    _, last_day = _month_bounds(data.month)
    due = data.due_date or last_day
    riders = await _rider_fees(db, user.organization_id, data.class_id)
    already = set(
        (
            await db.execute(
                select(FeeInvoice.student_id).where(
                    FeeInvoice.organization_id == user.organization_id,
                    FeeInvoice.title == _title(data.month),
                )
            )
        ).scalars().all()
    )
    to_bill = [r for r in riders if r["amount"] > 0 and r["student_id"] not in already]

    if data.dry_run:
        return {"month": data.month, "dry_run": True, "would_create": len(to_bill),
                "total": round(sum(r["amount"] for r in to_bill), 2), "rows": to_bill}

    created = []
    for rider in to_bill:
        number = f"TRN-{data.month.replace('-', '')}-{rider['student_id']}"
        invoice = FeeInvoice(
            organization_id=user.organization_id,
            student_id=rider["student_id"],
            invoice_number=number,
            title=_title(data.month),
            total_amount=rider["amount"],
            paid_amount=0.0,
            due_date=due,
            status="unpaid",
        )
        db.add(invoice)
        created.append({"student_id": rider["student_id"],
                        "student_name": rider.get("student_name"),
                        "invoice_number": number,
                        "amount": rider["amount"], "route": rider["route_name"]})
    await db.commit()
    await record_activity(
        db, user.organization_id, user.id, "fees.transport_billed",
        entity_type="fee_invoice", entity_id=None,
        details={"month": data.month, "invoices": len(created),
                 "total": round(sum(c["amount"] for c in created), 2)},
    )
    await db.commit()
    return {"month": data.month, "created": len(created),
            "total": round(sum(c["amount"] for c in created), 2),
            "skipped_already_billed": len(already), "invoices": created}
