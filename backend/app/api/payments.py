"""Online fee payment through Razorpay, off unless a school turns it on.

Nothing here runs unless the institution has switched payments on and stored its
own keys. With the switch off the endpoints refuse, no checkout is offered and
the school records payments exactly as it does today. Keys are never returned or
logged; the admin screen only ever learns whether they are configured.
"""
import hashlib
import hmac
import json
from datetime import datetime, timezone
from typing import Optional

import httpx
from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user
from app.core.db import get_db
from app.models import FeeInvoice, FeePayment, InstitutionSettings, PaymentOrder, User

router = APIRouter(prefix="/payments", tags=["Online Fee Payment"])

RAZORPAY_API = "https://api.razorpay.com/v1"


class OrderRequest(BaseModel):
    invoice_id: int


class FailureBody(BaseModel):
    reason: str = Field(..., min_length=2, max_length=300)


async def _settings(db: AsyncSession, org_id: int) -> Optional[InstitutionSettings]:
    return (
        await db.execute(
            select(InstitutionSettings).where(InstitutionSettings.organization_id == org_id)
        )
    ).scalar_one_or_none()


def _keys(row: Optional[InstitutionSettings]):
    key_id = (row.razorpay_key_id or "").strip() if row else ""
    key_secret = (row.razorpay_key_secret or "").strip() if row else ""
    return key_id, key_secret


@router.get("/status")
async def payment_status(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = await _settings(db, user.organization_id)
    key_id, key_secret = _keys(row)
    webhook = (row.razorpay_webhook_secret or "").strip() if row else ""
    return {
        "provider": "razorpay",
        "enabled": bool(row and row.payments_enabled),
        "keys_configured": bool(key_id and key_secret),
        "webhook_configured": bool(webhook),
        "test_mode": key_id.startswith("rzp_test_") if key_id else None,
        "key_id": key_id if (row and row.payments_enabled) else None,
    }


@router.post("/orders")
async def create_order(
    data: OrderRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = await _settings(db, user.organization_id)
    if not (row and row.payments_enabled):
        raise HTTPException(status_code=403, detail="Online payment is turned off for this institution.")
    key_id, key_secret = _keys(row)
    if not (key_id and key_secret):
        raise HTTPException(
            status_code=422,
            detail="Razorpay keys are not configured for this institution. Add them in settings first.",
        )
    invoice = (
        await db.execute(
            select(FeeInvoice).where(
                FeeInvoice.id == data.invoice_id,
                FeeInvoice.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if invoice is None:
        raise HTTPException(status_code=404, detail="Invoice not found")
    due = round((invoice.total_amount or 0) - (invoice.paid_amount or 0), 2)
    if due <= 0:
        raise HTTPException(status_code=422, detail="This invoice is already paid")
    amount_paise = int(round(due * 100))
    payload = {
        "amount": amount_paise,
        "currency": "INR",
        "receipt": invoice.invoice_number,
        "notes": {"invoice_id": str(invoice.id), "organization_id": str(user.organization_id)},
    }
    try:
        async with httpx.AsyncClient(timeout=20) as client:
            resp = await client.post(f"{RAZORPAY_API}/orders", json=payload, auth=(key_id, key_secret))
    except httpx.HTTPError:
        raise HTTPException(status_code=502, detail="Could not reach the payment provider")
    if resp.status_code >= 400:
        raise HTTPException(status_code=502, detail="The payment provider refused the order")
    body = resp.json()
    order = PaymentOrder(
        organization_id=user.organization_id,
        invoice_id=invoice.id,
        provider="razorpay",
        provider_order_id=body.get("id"),
        amount=due,
        currency=body.get("currency", "INR"),
        status="created",
        created_by=user.id,
    )
    db.add(order)
    await db.commit()
    await db.refresh(order)
    return {
        "order_id": body.get("id"),
        "local_order_id": order.id,
        "amount": due,
        "amount_paise": amount_paise,
        "currency": order.currency,
        "key_id": key_id,
        "invoice_id": invoice.id,
        "invoice_number": invoice.invoice_number,
    }


async def _mark_paid(db: AsyncSession, order: PaymentOrder, payment_id, amount):
    invoice = (
        await db.execute(select(FeeInvoice).where(FeeInvoice.id == order.invoice_id))
    ).scalar_one_or_none()
    if invoice is None:
        return
    paid = float(amount if amount is not None else order.amount)
    invoice.paid_amount = round((invoice.paid_amount or 0) + paid, 2)
    if invoice.paid_amount >= (invoice.total_amount or 0):
        invoice.status = "paid"
    elif invoice.paid_amount > 0:
        invoice.status = "partial"
    order.status = "paid"
    order.provider_payment_id = payment_id
    order.paid_at = datetime.now(timezone.utc)
    order.receipt = f"RZP-{order.id:06d}"
    db.add(
        FeePayment(
            organization_id=order.organization_id,
            invoice_id=invoice.id,
            amount=paid,
            payment_method="razorpay",
            transaction_reference=payment_id,
            receipt_number=order.receipt,
        )
    )


@router.post("/webhook")
async def razorpay_webhook(request: Request, db: AsyncSession = Depends(get_db)):
    raw = await request.body()
    signature = request.headers.get("X-Razorpay-Signature", "")
    try:
        event = json.loads(raw.decode("utf-8") or "{}")
    except ValueError:
        raise HTTPException(status_code=400, detail="Invalid payload")
    entity = ((event.get("payload") or {}).get("payment") or {}).get("entity") or {}
    notes = entity.get("notes") or {}
    org_id = notes.get("organization_id")
    if not org_id:
        raise HTTPException(status_code=400, detail="No institution on this payment")
    row = await _settings(db, int(org_id))
    secret = (row.razorpay_webhook_secret or "").strip() if row else ""
    if not secret:
        raise HTTPException(status_code=422, detail="Webhook secret is not configured")
    expected = hmac.new(secret.encode(), raw, hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected, signature):
        raise HTTPException(status_code=400, detail="Signature verification failed")

    order = (
        await db.execute(
            select(PaymentOrder).where(
                PaymentOrder.provider_order_id == entity.get("order_id"),
                PaymentOrder.organization_id == int(org_id),
            )
        )
    ).scalar_one_or_none()
    if order is None:
        raise HTTPException(status_code=404, detail="Order not found")
    if order.status == "paid":
        return {"status": "already_paid"}

    event_name = event.get("event", "")
    if event_name in ("payment.captured", "order.paid"):
        amount = entity.get("amount")
        await _mark_paid(db, order, entity.get("id"), (amount / 100) if amount else None)
        await db.commit()
        return {"status": "paid", "receipt": order.receipt}
    if event_name == "payment.failed":
        order.status = "failed"
        order.failure_reason = (entity.get("error_description") or "The payment failed")[:300]
        await db.commit()
        return {"status": "failed", "reason": order.failure_reason}
    return {"status": "ignored", "event": event_name}


@router.post("/orders/{order_id}/failed")
async def mark_failed(
    order_id: int,
    data: FailureBody,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    order = (
        await db.execute(
            select(PaymentOrder).where(
                PaymentOrder.id == order_id,
                PaymentOrder.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if order is None:
        raise HTTPException(status_code=404, detail="Order not found")
    if order.status == "paid":
        raise HTTPException(status_code=422, detail="This payment is already recorded")
    order.status = "failed"
    order.failure_reason = data.reason.strip()
    await db.commit()
    return {"status": "failed", "reason": order.failure_reason}


@router.get("/receipt/{order_id}")
async def receipt(
    order_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    order = (
        await db.execute(
            select(PaymentOrder).where(
                PaymentOrder.id == order_id,
                PaymentOrder.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if order is None:
        raise HTTPException(status_code=404, detail="Payment not found")
    invoice = (
        await db.execute(select(FeeInvoice).where(FeeInvoice.id == order.invoice_id))
    ).scalar_one_or_none()
    return {
        "order_id": order.id,
        "receipt": order.receipt,
        "status": order.status,
        "amount": order.amount,
        "currency": order.currency,
        "paid_at": order.paid_at,
        "invoice_number": invoice.invoice_number if invoice else None,
        "invoice_status": invoice.status if invoice else None,
        "failure_reason": order.failure_reason,
    }
