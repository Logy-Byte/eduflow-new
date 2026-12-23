"""A student's fee statement for a year: every invoice, every payment, one running total."""
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, own_student_ids
from app.core.db import get_db
from app.models import FeeInvoice, FeePayment, StudentProfile, User

router = APIRouter(prefix="/fees", tags=["Fee statement"])


@router.get("/students/{student_id}/statement")
async def fee_statement(
    student_id: int,
    year: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """One page a school can hand a parent at the end of the year: what was billed,
    what was paid, what is still owed, and every receipt in between.

    Voided payments are listed but do not count towards what was paid.
    """
    profile = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student not found")

    staff = has_any_permission(user, "fees.manage", "fees.collect", "reports.view")
    if not staff and student_id not in await own_student_ids(db, user):
        raise HTTPException(status_code=404, detail="Student not found")

    year = year or date.today().year
    start = date(year, 1, 1)
    end = date(year, 12, 31)

    invoices = (
        await db.execute(
            select(FeeInvoice)
            .where(
                FeeInvoice.organization_id == user.organization_id,
                FeeInvoice.student_id == student_id,
                FeeInvoice.due_date >= start,
                FeeInvoice.due_date <= end,
            )
            .order_by(FeeInvoice.due_date)
        )
    ).scalars().all()

    payments = (
        await db.execute(
            select(FeePayment)
            .where(
                FeePayment.organization_id == user.organization_id,
                FeePayment.student_id == student_id,
                FeePayment.paid_at >= start,
                FeePayment.paid_at <= date(year, 12, 31),
            )
            .order_by(FeePayment.paid_at)
        )
    ).scalars().all()

    # Payments against this year's invoices belong in this statement even when the money
    # was taken in another calendar year, and payments recorded before the student column
    # existed are matched the same way.
    if invoices:
        extra = (
            await db.execute(
                select(FeePayment).where(
                    FeePayment.organization_id == user.organization_id,
                    FeePayment.invoice_id.in_([i.id for i in invoices]),
                )
            )
        ).scalars().all()
        seen = {p.id for p in payments}
        payments = list(payments) + [p for p in extra if p.id not in seen]

    billed = round(sum(float(i.total_amount or 0) for i in invoices), 2)
    paid = round(sum(float(p.amount or 0) for p in payments if p.voided_at is None), 2)
    waived = round(sum(float(i.total_amount or 0) - float(i.paid_amount or 0) for i in invoices
                       if i.status == "waived"), 2)

    student_user = (
        await db.execute(select(User).where(User.id == profile.user_id))
    ).scalar_one_or_none()

    return {
        "student": {
            "id": profile.id,
            "name": student_user.full_name if student_user else None,
            "roll_number": profile.roll_number,
            "admission_number": profile.admission_number,
            "class_id": profile.class_id,
        },
        "year": year,
        "totals": {
            "billed": billed,
            "paid": paid,
            "outstanding": round(max(billed - paid - waived, 0), 2),
            "voided_payments": round(sum(float(p.amount or 0) for p in payments if p.voided_at), 2),
        },
        "invoices": [
            {
                "id": i.id,
                "invoice_number": i.invoice_number,
                "title": i.title,
                "total_amount": i.total_amount,
                "paid_amount": i.paid_amount,
                "due_date": i.due_date,
                "status": i.status,
            }
            for i in invoices
        ],
        "payments": [
            {
                "id": p.id,
                "receipt_number": p.receipt_number,
                "invoice_id": p.invoice_id,
                "invoice_number": p.invoice_number,
                "amount": p.amount,
                "payment_method": p.payment_method,
                "paid_at": p.paid_at,
                "voided": p.voided_at is not None,
                "void_reason": p.void_reason,
            }
            for p in payments
        ],
    }
