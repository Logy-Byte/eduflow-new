"""Defaulters: who is overdue, how long, who has been reminded, and who to escalate."""
from datetime import date, datetime, timedelta
from typing import List, Optional

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.core.notifications.email_context import build_context as build_email_context
from app.models import (
    FeeInvoice,
    FeeReminderLog,
    StudentProfile,
    User,
)

router = APIRouter(prefix="/fees/defaulters", tags=["Fee defaulters"])

REMIND_COOLDOWN_HOURS = 24


class RemindIn(BaseModel):
    invoice_ids: Optional[List[int]] = None
    class_id: Optional[int] = None
    min_days_overdue: int = Field(default=1, ge=0)
    note: Optional[str] = Field(default=None, max_length=300)
    dry_run: bool = False


def _days_overdue(invoice: FeeInvoice, today: date) -> int:
    if not invoice.due_date or invoice.paid_amount >= invoice.total_amount:
        return 0
    return max((today - invoice.due_date).days, 0)


async def _open_invoices(db: AsyncSession, org_id: int, class_id: Optional[int]):
    query = (
        select(FeeInvoice, StudentProfile)
        .outerjoin(StudentProfile, FeeInvoice.student_id == StudentProfile.id)
        .where(
            FeeInvoice.organization_id == org_id,
            FeeInvoice.paid_amount < FeeInvoice.total_amount,
        )
    )
    if class_id:
        query = query.where(StudentProfile.class_id == class_id)
    return (await db.execute(query)).all()


async def _last_reminders(db: AsyncSession, org_id: int) -> dict:
    rows = (
        await db.execute(
            select(
                FeeReminderLog.invoice_id,
                func.max(FeeReminderLog.sent_at),
                func.count(FeeReminderLog.id),
            )
            .where(FeeReminderLog.organization_id == org_id)
            .group_by(FeeReminderLog.invoice_id)
        )
    ).all()
    return {invoice_id: (last, count) for invoice_id, last, count in rows}


@router.get("")
async def defaulters(
    class_id: Optional[int] = None,
    min_days_overdue: int = 1,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The overdue list, worst first, with what each family still owes and when they were
    last reminded. An invoice not yet due is not a defaulter."""
    if not has_any_permission(user, "fees.manage", "fees.collect", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot see fee defaulters")
    today = date.today()
    reminders = await _last_reminders(db, user.organization_id)
    rows = []
    for invoice, profile in await _open_invoices(db, user.organization_id, class_id):
        days = _days_overdue(invoice, today)
        if days < min_days_overdue:
            continue
        last, count = reminders.get(invoice.id, (None, 0))
        rows.append(
            {
                "invoice_id": invoice.id,
                "invoice_number": invoice.invoice_number,
                "student_id": invoice.student_id,
                "roll_number": profile.roll_number if profile else None,
                "class_id": profile.class_id if profile else None,
                "total_amount": invoice.total_amount,
                "paid_amount": invoice.paid_amount,
                "balance": round(float(invoice.total_amount or 0) - float(invoice.paid_amount or 0), 2),
                "due_date": invoice.due_date,
                "days_overdue": days,
                "status": invoice.status,
                "reminders_sent": count,
                "last_reminder_at": last,
                "reminder_due": last is None
                or (datetime.now(last.tzinfo) - last) > timedelta(hours=REMIND_COOLDOWN_HOURS),
            }
        )
    rows.sort(key=lambda r: (-r["days_overdue"], -r["balance"]))
    return {
        "as_of": today,
        "count": len(rows),
        "total_outstanding": round(sum(r["balance"] for r in rows), 2),
        "over_30_days": sum(1 for r in rows if r["days_overdue"] > 30),
        "never_reminded": sum(1 for r in rows if r["reminders_sent"] == 0),
        "rows": rows,
    }


@router.post("/remind")
async def remind(
    data: RemindIn,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Records a reminder against each overdue invoice and, unless it is a dry run,
    queues the email the fees module already sends. Nobody is reminded twice inside a day."""
    if not has_any_permission(user, "fees.manage", "fees.collect"):
        raise HTTPException(status_code=403, detail="You cannot send fee reminders")
    today = date.today()
    reminders = await _last_reminders(db, user.organization_id)

    targets = []
    for invoice, profile in await _open_invoices(db, user.organization_id, data.class_id):
        if data.invoice_ids and invoice.id not in data.invoice_ids:
            continue
        if _days_overdue(invoice, today) < data.min_days_overdue:
            continue
        last, _count = reminders.get(invoice.id, (None, 0))
        if last is not None and (datetime.now(last.tzinfo) - last) <= timedelta(hours=REMIND_COOLDOWN_HOURS):
            continue
        targets.append((invoice, profile))

    if data.dry_run:
        return {
            "dry_run": True,
            "would_remind": len(targets),
            "invoices": [t[0].invoice_number for t in targets],
        }

    sent = []
    for invoice, profile in targets:
        log = FeeReminderLog(
            organization_id=user.organization_id,
            invoice_id=invoice.id,
            student_id=invoice.student_id,
            channel="email",
            note=data.note,
            sent_by=user.id,
        )
        db.add(log)
        sent.append(invoice.invoice_number)

        if profile is not None:
            background_tasks.add_task(_email_reminder, invoice, profile)

    await db.commit()
    await record_activity(
        db, user.organization_id, user.id, "fees.reminders_sent",
        entity_type="fee_invoice", entity_id=None,
        details={"count": len(sent), "invoices": sent[:50], "note": data.note},
    )
    await db.commit()
    return {"reminded": len(sent), "invoices": sent}


async def _email_reminder(invoice: FeeInvoice, profile: StudentProfile) -> None:
    """Best effort: a reminder that cannot be emailed must not fail the request."""
    try:
        from app.core.notifications.email_service import email_service

        if not profile.parent_email:
            return
        await email_service.send_email(
            template_key="fee_reminder",
            to_email=profile.parent_email,
            context=build_email_context(
                "fee_reminder",
                student_name=getattr(profile, "full_name", None) or None,
                recipient_name=profile.parent_name,
                fee_amount=f"{float(invoice.total_amount or 0) - float(invoice.paid_amount or 0):.2f}",
                fee_head=invoice.title,
                invoice_number=invoice.invoice_number,
                due_date=invoice.due_date.isoformat() if invoice.due_date else "",
            ),
        )
    except Exception:
        return


@router.get("/escalation")
async def escalation(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The ones to take to the principal: overdue more than 30 days, or reminded three
    times with nothing paid."""
    if not has_any_permission(user, "fees.manage", "reports.view"):
        raise HTTPException(status_code=403, detail="You cannot see fee defaulters")
    today = date.today()
    reminders = await _last_reminders(db, user.organization_id)
    out = []
    for invoice, profile in await _open_invoices(db, user.organization_id, None):
        days = _days_overdue(invoice, today)
        last, count = reminders.get(invoice.id, (None, 0))
        if days <= 30 and count < 3:
            continue
        out.append(
            {
                "invoice_id": invoice.id,
                "invoice_number": invoice.invoice_number,
                "student_id": invoice.student_id,
                "roll_number": profile.roll_number if profile else None,
                "balance": round(float(invoice.total_amount or 0) - float(invoice.paid_amount or 0), 2),
                "days_overdue": days,
                "reminders_sent": count,
                "last_reminder_at": last,
                "reason": "over 30 days overdue" if days > 30 else "reminded three times with nothing paid",
            }
        )
    out.sort(key=lambda r: -r["days_overdue"])
    return {"count": len(out), "rows": out}
