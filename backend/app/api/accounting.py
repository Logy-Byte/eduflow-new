"""Accounting export: the day book a school's accountant or Tally needs.

Fee receipts are the vouchers a school posts every day. This exports them for a
date range in the shape a bookkeeper reads - date, voucher number, narration,
ledger, debit, credit - and keeps voided receipts visible with the reason, because
an accountant needs to see a cancelled receipt, not have it disappear.

It is a CSV, not a Tally XML import file: Tally's own import format is a licensed
product's format, and guessing at it would produce a file that silently mis-posts.
A CSV opens in Tally, in Excel and in any accounting package.
"""
import csv
import io
from datetime import date, datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import StreamingResponse
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission
from app.core.db import get_db
from app.models import FeePayment, Organization, SchoolClass, StudentProfile, User

router = APIRouter(prefix="/accounting", tags=["Accounting export"])


def _window(start: Optional[date], end: Optional[date]):
    today = date.today()
    end_date = end or today
    start_date = start or (end_date - timedelta(days=30))
    if start_date > end_date:
        raise HTTPException(status_code=422, detail="The start date is after the end date")
    return start_date, end_date


async def _rows(db: AsyncSession, org_id: int, start: date, end: date):
    """Receipts in the window, with the student and class named."""
    stamp_from = datetime.combine(start, datetime.min.time())
    stamp_to = datetime.combine(end + timedelta(days=1), datetime.min.time())
    rows = (
        await db.execute(
            select(FeePayment, StudentProfile.id, User.full_name, SchoolClass.name, SchoolClass.section)
            .outerjoin(StudentProfile, StudentProfile.id == FeePayment.student_id)
            .outerjoin(User, User.id == StudentProfile.user_id)
            .outerjoin(SchoolClass, SchoolClass.id == StudentProfile.class_id)
            .where(
                FeePayment.organization_id == org_id,
                FeePayment.paid_at >= stamp_from,
                FeePayment.paid_at < stamp_to,
            )
            .order_by(FeePayment.paid_at, FeePayment.id)
        )
    ).all()
    return rows


@router.get("/day-book")
async def day_book(
    start: Optional[date] = None,
    end: Optional[date] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Fee receipts for a date range, as a CSV day book."""
    if not has_any_permission(user, "fees.manage", "fees.collect", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot read the day book")
    start_date, end_date = _window(start, end)
    rows = await _rows(db, user.organization_id, start_date, end_date)
    org = (
        await db.execute(select(Organization).where(Organization.id == user.organization_id))
    ).scalar_one()

    def money(value) -> str:
        return f"{float(value or 0):.2f}"

    lines = []
    for payment, student_id, full_name, class_name, section in rows:
        narration = " ".join(
            part for part in [
                full_name or "Student",
                f"({class_name} - {section})" if class_name else "",
                f"invoice {payment.invoice_number}" if payment.invoice_number else "",
            ] if part
        )
        voided = payment.voided_at is not None
        lines.append([
            payment.paid_at.date().isoformat() if payment.paid_at else "",
            f"RCT-{payment.receipt_number}",
            "Fee receipt" + (" (voided)" if voided else ""),
            narration,
            "Fees receivable" if not voided else "Fees receivable (reversed)",
            "" if voided else money(payment.amount),
            money(payment.amount) if voided else "",
            payment.payment_method or "",
            payment.transaction_reference or "",
            payment.void_reason or "",
        ])

    total = sum(float(payment.amount or 0) for payment, *_ in rows if payment.voided_at is None)
    buffer = io.StringIO()
    writer = csv.writer(buffer)
    writer.writerow([
        "Date", "Voucher no", "Voucher type", "Narration", "Ledger",
        "Debit", "Credit", "Mode", "Reference", "Void reason",
    ])
    writer.writerows(lines)
    writer.writerow([])
    writer.writerow(["", "", "", f"Total receipts {start_date} to {end_date}", "", money(total), "", "", "", ""])
    buffer.seek(0)
    return StreamingResponse(
        iter([buffer.getvalue()]),
        media_type="text/csv",
        headers={
            "Content-Disposition": (
                f'attachment; filename="day-book-{org.slug}-{start_date}-to-{end_date}.csv"'
            )
        },
    )


@router.get("/day-book/summary")
async def day_book_summary(
    start: Optional[date] = None,
    end: Optional[date] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """What the day book adds up to, before anyone downloads it."""
    if not has_any_permission(user, "fees.manage", "fees.collect", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot read the day book")
    start_date, end_date = _window(start, end)
    rows = await _rows(db, user.organization_id, start_date, end_date)
    by_mode: dict = {}
    total = 0.0
    voided = 0
    voided_total = 0.0
    for payment, *_rest in rows:
        if payment.voided_at is not None:
            voided += 1
            voided_total += float(payment.amount or 0)
            continue
        total += float(payment.amount or 0)
        mode = payment.payment_method or "unspecified"
        by_mode[mode] = round(by_mode.get(mode, 0.0) + float(payment.amount or 0), 2)
    days = {}
    for payment, *_rest in rows:
        if payment.voided_at is not None or not payment.paid_at:
            continue
        day = payment.paid_at.date().isoformat()
        days[day] = round(days.get(day, 0.0) + float(payment.amount or 0), 2)
    return {
        "start": start_date,
        "end": end_date,
        "receipts": len(rows) - voided,
        "total": round(total, 2),
        "by_mode": by_mode,
        "by_day": days,
        "voided": voided,
        "voided_total": round(voided_total, 2),
    }
