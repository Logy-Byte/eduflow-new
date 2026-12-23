from datetime import date, datetime, timezone
from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from fastapi.responses import HTMLResponse
from sqlalchemy import delete, func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, is_own_records_only, own_student_ids, require_permission
from app.core.db import get_db
from app.core.notifications.email_context import build_context as build_email_context
from app.models import (
    FeeCategory,
    FeeConcession,
    FeeInstallment,
    FeeInvoice,
    FeePayment,
    FeeRefund,
    FeeStructure,
    LateFeeRule,
    Organization,
    SchoolClass,
    StudentProfile,
    User,
)
from app.schemas.schemas import (
    FeeCategoryCreate,
    FeeConcessionCreate,
    FeeInstallmentPlan,
    FeeRefundCreate,
    LateFeeRuleIn,
    FeeInvoiceCreate,
    FeeInvoiceOut,
    FeePaymentCreate,
    FeePaymentOut,
)

router = APIRouter(prefix="/fees", tags=["Fees & Invoicing"])


@router.get("/invoices", response_model=List[FeeInvoiceOut])
async def list_invoices(
    student_id: Optional[int] = None,
    status_filter: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(FeeInvoice)
        .options(
            selectinload(FeeInvoice.student).selectinload(StudentProfile.user)
        )
        .where(FeeInvoice.organization_id == user.organization_id)
    )
    if student_id:
        query = query.where(FeeInvoice.student_id == student_id)
    if status_filter:
        query = query.where(FeeInvoice.status == status_filter)

    res = await db.execute(query.order_by(FeeInvoice.due_date.desc()))
    invoices = res.scalars().all()

    # Staff who bill or collect fees see every invoice. Everyone else sees only their own.
    if is_own_records_only(user) or not has_any_permission(user, "fees.manage", "fees.collect", "reports.view"):
        own = await own_student_ids(db, user)
        invoices = [i for i in invoices if i.student_id in own]

    rule = (
        await db.execute(
            select(LateFeeRule).where(LateFeeRule.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    today = datetime.now().date()

    return [
        {
            "id": inv.id,
            "student_id": inv.student_id,
            "student_name": inv.student.user.full_name if inv.student and inv.student.user else None,
            "roll_number": inv.student.roll_number if inv.student else None,
            "invoice_number": inv.invoice_number,
            "title": inv.title,
            "total_amount": inv.total_amount,
            "paid_amount": inv.paid_amount,
            "late_fee": _late_fee_for(inv, rule, today)[1],
            "days_overdue": _late_fee_for(inv, rule, today)[0],
            "tax_rate": getattr(inv, "tax_rate", 0.0) or 0.0,
            "tax_amount": getattr(inv, "tax_amount", 0.0) or 0.0,
            "due_date": inv.due_date,
            "status": inv.status,
            "created_at": inv.created_at,
        }
        for inv in invoices
    ]


@router.post("/invoices", response_model=FeeInvoiceOut)
async def create_invoice(
    data: FeeInvoiceCreate,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    sp_res = await db.execute(select(StudentProfile).where(
        StudentProfile.id == data.student_id, StudentProfile.organization_id == user.organization_id))
    student = sp_res.scalar_one_or_none()
    if not student:
        raise HTTPException(status_code=404, detail="Student not found")

    if data.total_amount <= 0:
        raise HTTPException(status_code=422, detail="Invoice amount must be greater than zero")

    # A number per institution per month, in sequence. The old form used the
    # student id as the last block, so two invoices for one student collided
    # and the number never advanced.
    prefix = f"INV-{datetime.now().strftime('%Y%m')}-"
    existing = set(
        (
            await db.execute(
                select(FeeInvoice.invoice_number).where(
                    FeeInvoice.organization_id == user.organization_id,
                    FeeInvoice.invoice_number.like(f"{prefix}%"),
                )
            )
        ).scalars().all()
    )
    sequence = len(existing) + 1
    inv_num = f"{prefix}{sequence:04d}"
    while inv_num in existing:
        sequence += 1
        inv_num = f"{prefix}{sequence:04d}"
    invoice = FeeInvoice(
        organization_id=user.organization_id,
        student_id=data.student_id,
        invoice_number=inv_num,
        title=data.title,
        total_amount=data.total_amount,
        paid_amount=0.0,
        due_date=data.due_date,
        status="unpaid",
        tax_rate=max(data.tax_rate or 0.0, 0.0),
        tax_amount=round(
            data.total_amount * (data.tax_rate or 0.0) / (100 + (data.tax_rate or 0.0)), 2
        ) if data.tax_rate else 0.0,
        gstin=data.gstin,
        place_of_supply=data.place_of_supply,
    )
    db.add(invoice)
    await db.commit()
    await db.refresh(invoice)

    u_res = await db.execute(select(User).where(User.id == student.user_id))
    u = u_res.scalar_one_or_none()

    # Queue fee_reminder email
    try:
        from app.core.notifications.email_service import email_service
        if u and u.email:
            background_tasks.add_task(
                email_service.send_email,
                template_key="fee_reminder",
                to_email=u.email,
                context=build_email_context(
                    "fee_reminder",
                    student_name=u.full_name or "Student",
                    recipient_name="Parent / Guardian",
                    school_name=u.organization.name if getattr(u, "organization", None) else "EduFlow Academy",
                    fee_amount=f"{float(invoice.total_amount or 0):.2f}",
                    fee_head=invoice.title,
                    invoice_number=invoice.invoice_number,
                    due_date=str(invoice.due_date),
                    currency="INR",
                    login_url="/fees",
                    pay_url="/fees",
                ),
            )
    except Exception as e:
        print(f"[EduFlow Fees] Fee reminder email failed: {e}", flush=True)

    return {
        "id": invoice.id,
        "student_id": student.id,
        "student_name": u.full_name if u else None,
        "roll_number": student.roll_number,
        "invoice_number": invoice.invoice_number,
        "title": invoice.title,
        "total_amount": invoice.total_amount,
        "paid_amount": 0.0,
        "due_date": invoice.due_date,
        "status": invoice.status,
        "created_at": invoice.created_at,
    }


@router.post("/payments", response_model=FeePaymentOut)
async def record_payment(
    data: FeePaymentCreate,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("fees.collect")),
    db: AsyncSession = Depends(get_db),
):
    inv_res = await db.execute(
        select(FeeInvoice).where(FeeInvoice.id == data.invoice_id, FeeInvoice.organization_id == user.organization_id)
    )
    invoice = inv_res.scalar_one_or_none()
    if not invoice:
        raise HTTPException(status_code=404, detail="Invoice not found")

    if data.amount <= 0:
        raise HTTPException(status_code=422, detail="Payment amount must be greater than zero")
    if data.amount > invoice.total_amount - invoice.paid_amount + 1e-9:
        raise HTTPException(status_code=422, detail="Payment is more than the amount still due on this invoice")

    receipt_no = f"REC-{datetime.now().strftime('%Y%m%d%H%M%S')}"
    payment = FeePayment(
        organization_id=user.organization_id,
        invoice_id=invoice.id,
        student_id=invoice.student_id,
        invoice_number=invoice.invoice_number,
        amount=data.amount,
        payment_method=data.payment_method,
        transaction_reference=data.transaction_reference or receipt_no,
        receipt_number=receipt_no,
    )
    db.add(payment)

    # Update invoice paid amount
    invoice.paid_amount += data.amount
    if invoice.paid_amount >= invoice.total_amount:
        invoice.status = "paid"
    elif invoice.paid_amount > 0:
        invoice.status = "partial"

    await db.commit()
    await db.refresh(payment)

    # Tell any webhook the school set up, after our own commit so a slow endpoint
    # cannot hold up the payment.
    try:
        from app.api.api_keys import dispatch_event

        await dispatch_event(db, user.organization_id, "fees.payment_recorded", {
            "payment_id": payment.id,
            "receipt_number": payment.receipt_number,
            "invoice_number": invoice.invoice_number,
            "student_id": invoice.student_id,
            "amount": payment.amount,
            "payment_method": payment.payment_method,
        })
    except Exception:
        pass

    # Queue payment_recorded email to student/parent
    try:
        from app.core.notifications.email_service import email_service
        sp_res = await db.execute(select(StudentProfile).where(StudentProfile.id == invoice.student_id))
        st = sp_res.scalar_one_or_none()
        if st:
            u_res = await db.execute(select(User).where(User.id == st.user_id))
            st_user = u_res.scalar_one_or_none()
            if st_user and st_user.email:
                background_tasks.add_task(
                    email_service.send_email,
                    template_key="payment_recorded",
                    to_email=st_user.email,
                    context=build_email_context(
                        "payment_recorded",
                        invoice_number=invoice.invoice_number,
                        fee_amount=f"{float(payment.amount or 0):.2f}",
                        payment_method=payment.payment_method,
                        paid_on=(payment.paid_at.strftime("%Y-%m-%d")
                                 if getattr(payment, "paid_at", None)
                                 else datetime.now().strftime("%Y-%m-%d")),
                        currency="INR",
                        pay_url=f"/fees/receipt/{payment.id}",
                        school_name=(st_user.organization.name
                                     if getattr(st_user, "organization", None) else "EduFlow Academy"),
                    ),
                )
    except Exception as e:
        print(f"[EduFlow Fees] Payment email failed: {e}", flush=True)

    return {
        "id": payment.id,
        "invoice_id": payment.invoice_id,
        "amount": payment.amount,
        "payment_method": payment.payment_method,
        "receipt_number": payment.receipt_number,
        "transaction_reference": payment.transaction_reference,
        "paid_at": payment.paid_at,
    }


class FeeStructureCreate(BaseModel):
    class_id: int
    fee_category_id: int
    amount: float = Field(..., gt=0)
    frequency: str = "term"


@router.get("/categories")
async def list_categories(
    user: User = Depends(require_permission("fees.view")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(FeeCategory).where(FeeCategory.organization_id == user.organization_id).order_by(FeeCategory.name)
    )
    return [{"id": c.id, "name": c.name, "description": c.description} for c in res.scalars().all()]


@router.post("/categories")
async def create_category(
    data: FeeCategoryCreate,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    name = (data.name or "").strip()
    if not name:
        raise HTTPException(status_code=422, detail="Category name is required")
    dup = await db.execute(
        select(FeeCategory.id).where(
            FeeCategory.organization_id == user.organization_id, func.lower(FeeCategory.name) == name.lower()
        )
    )
    if dup.first():
        raise HTTPException(status_code=409, detail="A fee category with this name already exists")
    cat = FeeCategory(organization_id=user.organization_id, name=name, description=getattr(data, "description", None))
    db.add(cat)
    await db.commit()
    await db.refresh(cat)
    return {"id": cat.id, "name": cat.name, "description": cat.description}


@router.get("/structures")
async def list_structures(
    user: User = Depends(require_permission("fees.view")),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(FeeStructure)
        .options(selectinload(FeeStructure.fee_category), selectinload(FeeStructure.school_class))
        .where(FeeStructure.organization_id == user.organization_id)
        .order_by(FeeStructure.class_id, FeeStructure.id)
    )
    return [
        {
            "id": st.id,
            "class_id": st.class_id,
            "class_name": f"{st.school_class.name} - {st.school_class.section}" if st.school_class else None,
            "fee_category_id": st.fee_category_id,
            "category_name": st.fee_category.name if st.fee_category else None,
            "amount": st.amount,
            "frequency": st.frequency,
        }
        for st in res.scalars().all()
    ]


@router.post("/structures")
async def create_structure(
    data: FeeStructureCreate,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.frequency not in ("monthly", "term", "annual"):
        raise HTTPException(status_code=422, detail="Frequency must be monthly, term or annual")
    cls = (await db.execute(
        select(SchoolClass.id).where(SchoolClass.id == data.class_id, SchoolClass.organization_id == user.organization_id)
    )).first()
    if not cls:
        raise HTTPException(status_code=404, detail="Class not found")
    cat = (await db.execute(
        select(FeeCategory.id).where(
            FeeCategory.id == data.fee_category_id, FeeCategory.organization_id == user.organization_id
        )
    )).first()
    if not cat:
        raise HTTPException(status_code=404, detail="Fee category not found")
    dup = (await db.execute(
        select(FeeStructure.id).where(
            FeeStructure.organization_id == user.organization_id,
            FeeStructure.class_id == data.class_id,
            FeeStructure.fee_category_id == data.fee_category_id,
        )
    )).first()
    if dup:
        raise HTTPException(status_code=409, detail="This class already has a fee for this category")
    st = FeeStructure(
        organization_id=user.organization_id,
        class_id=data.class_id,
        fee_category_id=data.fee_category_id,
        amount=data.amount,
        frequency=data.frequency,
    )
    db.add(st)
    await db.commit()
    await db.refresh(st)
    return {"id": st.id, "class_id": st.class_id, "fee_category_id": st.fee_category_id,
            "amount": st.amount, "frequency": st.frequency}


@router.get("/summary")
async def fee_summary(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # School-wide totals are institution finance data. Roles without fee access and roles
    # that only see their own invoices (student, parent) get nothing here.
    role_key = user.role.key if user.role else None
    if not has_any_permission(user, "fees.view") or role_key in ("student", "parent"):
        return None
    res_tot = await db.execute(
        select(func.sum(FeeInvoice.total_amount), func.sum(FeeInvoice.paid_amount)).where(
            FeeInvoice.organization_id == user.organization_id
        )
    )
    row = res_tot.first()
    total_billed = float(row[0] or 0.0)
    total_collected = float(row[1] or 0.0)
    pending_amount = max(0.0, total_billed - total_collected)
    collection_rate = round((total_collected / total_billed * 100), 1) if total_billed > 0 else 0.0

    return {
        "total_billed": total_billed,
        "total_collected": total_collected,
        "pending_amount": pending_amount,
        "collection_rate_percent": collection_rate,
        "currency": user.organization.currency,
        }

@router.get("/payments")
async def list_payments(
    invoice_id: Optional[int] = None,
    student_id: Optional[int] = None,
    start: Optional[date] = None,
    end: Optional[date] = None,
    method: Optional[str] = None,
    voided: str = "live",
    limit: int = 500,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The payments register: every rupee collected, in one list.

    Voided payments are kept as the record, so they are asked for explicitly:
    `voided=live` (the default) lists only live payments, `voided=voided` only the
    voided ones, `voided=all` both. A deleted invoice no longer holds its voided
    payments, which is why the student and invoice number are read from the payment
    row when the invoice is gone.
    """
    from sqlalchemy import or_

    want = (voided or "live").strip().lower()
    if want not in ("live", "voided", "all"):
        raise HTTPException(
            status_code=422, detail="voided must be one of live, voided or all"
        )

    effective_student = func.coalesce(FeeInvoice.student_id, FeePayment.student_id)
    query = (
        select(FeePayment, FeeInvoice, StudentProfile, User)
        .outerjoin(FeeInvoice, FeePayment.invoice_id == FeeInvoice.id)
        .outerjoin(StudentProfile, effective_student == StudentProfile.id)
        .outerjoin(User, StudentProfile.user_id == User.id)
        .where(FeePayment.organization_id == user.organization_id)
    )
    if invoice_id:
        query = query.where(FeePayment.invoice_id == invoice_id)
    if student_id:
        query = query.where(effective_student == student_id)
    if start:
        query = query.where(FeePayment.paid_at >= datetime.combine(start, datetime.min.time()))
    if end:
        query = query.where(FeePayment.paid_at <= datetime.combine(end, datetime.max.time()))
    if method:
        query = query.where(func.lower(FeePayment.payment_method) == method.strip().lower())
    if want == "live":
        query = query.where(FeePayment.voided_at.is_(None))
    elif want == "voided":
        query = query.where(FeePayment.voided_at.isnot(None))

    rows = (
        await db.execute(
            query.order_by(FeePayment.paid_at.desc(), FeePayment.id.desc())
            .limit(max(1, min(limit, 2000)))
        )
    ).all()

    # Staff who bill or collect fees see every payment. Everyone else sees only their own.
    if is_own_records_only(user) or not has_any_permission(
        user, "fees.manage", "fees.collect", "reports.view"
    ):
        own = await own_student_ids(db, user)
        rows = [
            r for r in rows
            if (r[1].student_id if r[1] is not None else r[0].student_id) in own
        ]

    return [
        {
            "id": payment.id,
            "invoice_id": payment.invoice_id,
            "invoice_number": (invoice.invoice_number if invoice is not None else payment.invoice_number),
            "invoice_title": invoice.title if invoice is not None else None,
            "invoice_deleted": invoice is None,
            "student_id": invoice.student_id if invoice is not None else payment.student_id,
            "student_name": student_user.full_name if student_user is not None else None,
            "roll_number": profile.roll_number if profile is not None else None,
            "admission_number": profile.admission_number if profile is not None else None,
            "amount": payment.amount,
            "payment_method": payment.payment_method,
            "transaction_reference": payment.transaction_reference,
            "receipt_number": payment.receipt_number,
            "paid_at": payment.paid_at,
            "voided": payment.voided_at is not None,
            "voided_at": payment.voided_at,
            "void_reason": payment.void_reason,
        }
        for payment, invoice, profile, student_user in rows
    ]


@router.get("/receipt/{payment_id}")
async def fee_receipt(
    payment_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """A printable receipt for one recorded payment. Staff who handle fees see any
    receipt; a parent or student sees only their own. This is the URL the payment
    email and the fees screen already point at."""
    row = (
        await db.execute(
            select(FeePayment, FeeInvoice, StudentProfile, User)
            # Outer, so a voided payment kept after its invoice was deleted still prints.
            .outerjoin(FeeInvoice, FeePayment.invoice_id == FeeInvoice.id)
            .outerjoin(
                StudentProfile,
                func.coalesce(FeeInvoice.student_id, FeePayment.student_id) == StudentProfile.id,
            )
            .outerjoin(User, StudentProfile.user_id == User.id)
            .where(FeePayment.id == payment_id, FeePayment.organization_id == user.organization_id)
        )
    ).first()
    if not row:
        raise HTTPException(status_code=404, detail="Receipt not found")
    payment, invoice, student, student_user = row

    staff = has_any_permission(user, "fees.manage", "fees.collect", "reports.view")
    if not staff:
        own = await own_student_ids(db, user) if invoice is not None else set()
        if invoice is None or invoice.student_id not in own:
            raise HTTPException(status_code=404, detail="Receipt not found")

    org = await db.get(Organization, user.organization_id)
    school = org.name if org else "EduFlow"
    student_name = student_user.full_name if student_user else ""
    roll = student.roll_number if student else ""
    paid_on = payment.paid_at.strftime("%d %b %Y, %I:%M %p") if payment.paid_at else ""
    roll_bit = " - Roll " + str(roll) if roll else ""

    def esc(value) -> str:
        return (
            str(value or "")
            .replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
            .replace('"', "&quot;")
        )

    balance = max(invoice.total_amount - invoice.paid_amount, 0) if invoice is not None else 0.0
    invoice_label = (
        f"{invoice.invoice_number} - {invoice.title}"
        if invoice is not None
        else "Invoice deleted (voided payment kept on record)"
    )
    if payment.voided_at:
        voided_on = payment.voided_at.strftime("%d %b %Y, %I:%M %p")
        invoice_label += f" - VOIDED {voided_on}"
        if payment.void_reason:
            invoice_label += f": {payment.void_reason}"
    if invoice is not None:
        footer = (
            f"Invoice total Rs {invoice.total_amount:,.2f} - paid to date "
            f"Rs {invoice.paid_amount:,.2f} - balance Rs {balance:,.2f}"
        )
    else:
        footer = "The invoice this payment was recorded against has been deleted. This receipt is the record of the payment."

    html = f"""<!doctype html>
<html><head><meta charset="utf-8"><title>Receipt {esc(payment.receipt_number)}</title>
<style>
 body{{font-family:system-ui,Segoe UI,Arial,sans-serif;color:#1b1b1f;margin:0;padding:32px;background:#f4f5f7}}
 .card{{max-width:640px;margin:0 auto;background:#fff;border-radius:12px;padding:28px 32px;box-shadow:0 1px 3px rgba(0,0,0,.08)}}
 h1{{font-size:20px;margin:0 0 4px}} .muted{{color:#5c5f66;font-size:13px}}
 table{{width:100%;border-collapse:collapse;margin-top:20px;font-size:14px}}
 td{{padding:8px 0;border-bottom:1px solid #eceef1}} td:last-child{{text-align:right}}
 .total td{{font-weight:700;border-bottom:none;padding-top:14px}}
 .foot{{margin-top:22px;font-size:12px;color:#5c5f66}}
 @media print{{body{{background:#fff;padding:0}} .card{{box-shadow:none}}}}
</style></head><body>
<div class="card">
 <h1>{esc(school)}</h1>
 <div class="muted">Fee payment receipt</div>
 <table>
  <tr><td>Receipt number</td><td>{esc(payment.receipt_number)}</td></tr>
  <tr><td>Student</td><td>{esc(student_name)}{esc(roll_bit)}</td></tr>
  <tr><td>Invoice</td><td>{esc(invoice_label)}</td></tr>
  <tr><td>Paid on</td><td>{esc(paid_on)}</td></tr>
  <tr><td>Method</td><td>{esc((payment.payment_method or "").upper())}</td></tr>
  <tr><td>Reference</td><td>{esc(payment.transaction_reference)}</td></tr>
  <tr class="total"><td>Amount paid</td><td>Rs {payment.amount:,.2f}</td></tr>
 </table>
 <div class="foot">{esc(footer)}</div>
</div>
</body></html>"""
    return HTMLResponse(content=html)

# --- Instalments, concessions, refunds and late fees ---------------------------

def _money(value: float) -> float:
    return round(float(value or 0), 2)


def _invoice_status(invoice: FeeInvoice) -> str:
    if invoice.paid_amount >= invoice.total_amount - 1e-9:
        return "paid"
    return "partial" if invoice.paid_amount > 0 else "unpaid"


async def _may_see_invoice(db: AsyncSession, user: User, invoice: FeeInvoice) -> bool:
    if has_any_permission(user, "fees.manage", "fees.collect", "reports.view"):
        return True
    return invoice.student_id in await own_student_ids(db, user)


async def _installment_rows(db: AsyncSession, invoice_id: int):
    rows = (
        await db.execute(
            select(FeeInstallment)
            .where(FeeInstallment.invoice_id == invoice_id)
            .order_by(FeeInstallment.seq)
        )
    ).scalars().all()
    return [
        {
            "id": r.id,
            "seq": r.seq,
            "due_date": r.due_date,
            "amount": r.amount,
            "status": r.status,
            "paid_at": r.paid_at,
        }
        for r in rows
    ]


@router.get("/invoices/{invoice_id}")
async def invoice_detail(
    invoice_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """One invoice with the payments recorded against it, so the fees screen can show
    the whole story in a single read."""
    row = (
        await db.execute(
            select(FeeInvoice, StudentProfile, User)
            .outerjoin(StudentProfile, FeeInvoice.student_id == StudentProfile.id)
            .outerjoin(User, StudentProfile.user_id == User.id)
            .where(
                FeeInvoice.id == invoice_id,
                FeeInvoice.organization_id == user.organization_id,
            )
        )
    ).first()
    if not row:
        raise HTTPException(status_code=404, detail="Invoice not found")
    invoice, profile, student_user = row
    if not await _may_see_invoice(db, user, invoice):
        raise HTTPException(status_code=404, detail="Invoice not found")

    payments = (
        await db.execute(
            select(FeePayment)
            .where(FeePayment.invoice_id == invoice.id)
            .order_by(FeePayment.paid_at.desc(), FeePayment.id.desc())
        )
    ).scalars().all()

    return {
        "id": invoice.id,
        "student_id": invoice.student_id,
        "student_name": student_user.full_name if student_user is not None else None,
        "roll_number": profile.roll_number if profile is not None else None,
        "invoice_number": invoice.invoice_number,
        "title": invoice.title,
        "total_amount": invoice.total_amount,
        "paid_amount": invoice.paid_amount,
        "balance": _money(max(invoice.total_amount - invoice.paid_amount, 0)),
        "tax_rate": invoice.tax_rate or 0.0,
        "tax_amount": invoice.tax_amount or 0.0,
        "gstin": invoice.gstin,
        "place_of_supply": invoice.place_of_supply,
        "due_date": invoice.due_date,
        "status": invoice.status,
        "created_at": invoice.created_at,
        "installments": await _installment_rows(db, invoice.id),
        "payments": [
            {
                "id": p.id,
                "amount": p.amount,
                "payment_method": p.payment_method,
                "transaction_reference": p.transaction_reference,
                "receipt_number": p.receipt_number,
                "paid_at": p.paid_at,
                "voided": p.voided_at is not None,
                "voided_at": p.voided_at,
                "void_reason": p.void_reason,
            }
            for p in payments
        ],
    }


@router.post("/invoices/{invoice_id}/installments")
async def set_installment_plan(
    invoice_id: int,
    data: FeeInstallmentPlan,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Set the due schedule for one invoice. The amounts must add up to the invoice."""
    invoice = (
        await db.execute(
            select(FeeInvoice).where(
                FeeInvoice.id == invoice_id, FeeInvoice.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not invoice:
        raise HTTPException(status_code=404, detail="Invoice not found")
    if not data.installments:
        raise HTTPException(status_code=422, detail="Give at least one instalment")
    total = sum(_money(i.amount) for i in data.installments)
    if abs(total - invoice.total_amount) > 1.0:
        raise HTTPException(
            status_code=422,
            detail=f"Instalments add up to {total:.2f}, the invoice is {invoice.total_amount:.2f}",
        )
    paid_rows = (
        await db.execute(
            select(FeeInstallment).where(
                FeeInstallment.invoice_id == invoice.id, FeeInstallment.status == "paid"
            )
        )
    ).scalars().all()
    if paid_rows:
        raise HTTPException(status_code=409, detail="This invoice already has a paid instalment")
    await db.execute(delete(FeeInstallment).where(FeeInstallment.invoice_id == invoice.id))
    for seq, item in enumerate(sorted(data.installments, key=lambda i: i.due_date), start=1):
        db.add(
            FeeInstallment(
                organization_id=user.organization_id,
                invoice_id=invoice.id,
                seq=seq,
                due_date=item.due_date,
                amount=_money(item.amount),
                status="pending",
            )
        )
    await db.commit()
    return {"invoice_id": invoice.id, "installments": await _installment_rows(db, invoice.id)}


@router.get("/invoices/{invoice_id}/installments")
async def list_installments(
    invoice_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    invoice = (
        await db.execute(
            select(FeeInvoice).where(
                FeeInvoice.id == invoice_id, FeeInvoice.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not invoice or not await _may_see_invoice(db, user, invoice):
        raise HTTPException(status_code=404, detail="Invoice not found")
    return await _installment_rows(db, invoice.id)


@router.post("/concessions")
async def create_concession(
    data: FeeConcessionCreate,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Record a scholarship, discount or waiver. With an invoice it reduces what is
    owed straight away; without one it stays on the student's record."""
    student = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == data.student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not student:
        raise HTTPException(status_code=404, detail="Student not found")
    if data.kind not in ("amount", "percent"):
        raise HTTPException(status_code=422, detail="kind must be amount or percent")
    if data.kind == "percent" and data.value > 100:
        raise HTTPException(status_code=422, detail="A percentage concession cannot be over 100")

    invoice = None
    if data.invoice_id is not None:
        invoice = (
            await db.execute(
                select(FeeInvoice).where(
                    FeeInvoice.id == data.invoice_id,
                    FeeInvoice.organization_id == user.organization_id,
                    FeeInvoice.student_id == data.student_id,
                )
            )
        ).scalar_one_or_none()
        if not invoice:
            raise HTTPException(status_code=404, detail="Invoice not found for that student")

    applied = 0.0
    if invoice is not None:
        applied = _money(
            data.value if data.kind == "amount" else invoice.total_amount * data.value / 100
        )
        if applied >= invoice.total_amount:
            raise HTTPException(
                status_code=422, detail="The concession cannot cover the whole invoice"
            )
        invoice.total_amount = _money(invoice.total_amount - applied)
        invoice.status = _invoice_status(invoice)

    row = FeeConcession(
        organization_id=user.organization_id,
        student_id=data.student_id,
        invoice_id=data.invoice_id,
        kind=data.kind,
        value=data.value,
        reason=data.reason,
        status="approved",
        approved_by=user.id,
        applied_amount=applied,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "student_id": row.student_id,
        "invoice_id": row.invoice_id,
        "kind": row.kind,
        "value": row.value,
        "reason": row.reason,
        "status": row.status,
        "applied_amount": row.applied_amount,
        "invoice_total_after": invoice.total_amount if invoice is not None else None,
    }


@router.get("/concessions")
async def list_concessions(
    student_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(FeeConcession).where(FeeConcession.organization_id == user.organization_id)
    if student_id:
        query = query.where(FeeConcession.student_id == student_id)
    if not has_any_permission(user, "fees.manage", "fees.collect", "reports.view"):
        own = await own_student_ids(db, user)
        query = query.where(FeeConcession.student_id.in_(own or {-1}))
    rows = (await db.execute(query.order_by(FeeConcession.created_at.desc()))).scalars().all()
    # Names, so the screen lists who got what instead of bare ids.
    names = {}
    if rows:
        student_ids = {r.student_id for r in rows}
        people = (
            await db.execute(
                select(StudentProfile.id, User.full_name, SchoolClass.name, SchoolClass.section)
                .join(User, User.id == StudentProfile.user_id)
                .outerjoin(SchoolClass, SchoolClass.id == StudentProfile.class_id)
                .where(
                    StudentProfile.organization_id == user.organization_id,
                    StudentProfile.id.in_(student_ids),
                )
            )
        ).all()
        names = {
            sid: {
                "student_name": full_name,
                "class_name": f"{class_name} - {section}" if class_name else None,
            }
            for sid, full_name, class_name, section in people
        }
    return [
        {
            "id": r.id,
            "student_id": r.student_id,
            "student_name": names.get(r.student_id, {}).get("student_name"),
            "class_name": names.get(r.student_id, {}).get("class_name"),
            "invoice_id": r.invoice_id,
            "kind": r.kind,
            "value": r.value,
            "reason": r.reason,
            "status": r.status,
            "applied_amount": r.applied_amount,
            "created_at": r.created_at,
        }
        for r in rows
    ]


@router.post("/refunds")
async def create_refund(
    data: FeeRefundCreate,
    user: User = Depends(require_permission("fees.collect")),
    db: AsyncSession = Depends(get_db),
):
    """Give money back against a recorded payment. The payment stays on record; the
    invoice goes back to what is actually owed."""
    payment = (
        await db.execute(
            select(FeePayment).where(
                FeePayment.id == data.payment_id,
                FeePayment.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not payment:
        raise HTTPException(status_code=404, detail="Payment not found")
    already = _money(
        (
            await db.execute(
                select(func.coalesce(func.sum(FeeRefund.amount), 0.0)).where(
                    FeeRefund.payment_id == payment.id
                )
            )
        ).scalar()
    )
    refundable = _money(payment.amount - already)
    if _money(data.amount) > refundable + 1e-9:
        raise HTTPException(
            status_code=422, detail=f"Only {refundable:.2f} is left to refund on this payment"
        )
    invoice = await db.get(FeeInvoice, payment.invoice_id)
    if not invoice or invoice.organization_id != user.organization_id:
        raise HTTPException(status_code=404, detail="Invoice not found")
    invoice.paid_amount = max(_money(invoice.paid_amount - data.amount), 0.0)
    invoice.status = _invoice_status(invoice)
    row = FeeRefund(
        organization_id=user.organization_id,
        payment_id=payment.id,
        invoice_id=invoice.id,
        amount=_money(data.amount),
        reason=data.reason,
        created_by=user.id,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "payment_id": row.payment_id,
        "invoice_id": row.invoice_id,
        "amount": row.amount,
        "reason": row.reason,
        "invoice_paid_amount": invoice.paid_amount,
        "invoice_status": invoice.status,
    }


def _late_fee_for(invoice: FeeInvoice, rule: Optional[LateFeeRule], today) -> tuple:
    """(days_overdue, late_fee) for one invoice under the institution's rule."""
    if not rule or not rule.is_active or not rule.value:
        return max((today - invoice.due_date).days, 0), 0.0
    if invoice.paid_amount >= invoice.total_amount - 1e-9:
        return max((today - invoice.due_date).days, 0), 0.0
    overdue_days = (today - invoice.due_date).days
    if overdue_days <= (rule.grace_days or 0):
        return max(overdue_days, 0), 0.0
    fee = rule.value if rule.kind == "amount" else invoice.total_amount * rule.value / 100
    if rule.max_amount:
        fee = min(fee, rule.max_amount)
    return overdue_days, _money(fee)


@router.get("/late-fee-rule")
async def get_late_fee_rule(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    rule = (
        await db.execute(
            select(LateFeeRule).where(LateFeeRule.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not rule:
        return {"grace_days": 7, "kind": "amount", "value": 0.0, "max_amount": None, "is_active": False}
    return {
        "grace_days": rule.grace_days,
        "kind": rule.kind,
        "value": rule.value,
        "max_amount": rule.max_amount,
        "is_active": rule.is_active,
    }


@router.put("/late-fee-rule")
async def set_late_fee_rule(
    data: LateFeeRuleIn,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    if data.kind not in ("amount", "percent"):
        raise HTTPException(status_code=422, detail="kind must be amount or percent")
    if data.kind == "percent" and data.value > 100:
        raise HTTPException(status_code=422, detail="A percentage late fee cannot be over 100")
    rule = (
        await db.execute(
            select(LateFeeRule).where(LateFeeRule.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not rule:
        rule = LateFeeRule(organization_id=user.organization_id)
        db.add(rule)
    rule.grace_days = data.grace_days
    rule.kind = data.kind
    rule.value = data.value
    rule.max_amount = data.max_amount
    rule.is_active = data.is_active
    await db.commit()
    return await get_late_fee_rule(user=user, db=db)

@router.delete("/invoices/{invoice_id}")
async def delete_invoice(
    invoice_id: int,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Remove an invoice that was raised by mistake. An invoice with money on it is
    refused: reverse the payments first, so a receipt never points at a missing bill."""
    invoice = (
        await db.execute(
            select(FeeInvoice).where(
                FeeInvoice.id == invoice_id, FeeInvoice.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not invoice:
        raise HTTPException(status_code=404, detail="Invoice not found")

    # A voided payment is not a live payment: the row stays as the record, but it no
    # longer holds the invoice. A live payment still blocks the delete.
    live_payments = (
        await db.execute(
            select(func.count(FeePayment.id)).where(
                FeePayment.invoice_id == invoice.id, FeePayment.voided_at.is_(None)
            )
        )
    ).scalar() or 0
    if live_payments:
        raise HTTPException(
            status_code=409,
            detail=(
                f"This invoice has {live_payments} live payment(s) recorded against it. "
                "Void or refund them first, then delete it."
            ),
        )
    voided_payments = (
        await db.execute(
            select(FeePayment).where(
                FeePayment.invoice_id == invoice.id, FeePayment.voided_at.isnot(None)
            )
        )
    ).scalars().all()
    refunds = (
        await db.execute(
            select(func.count(FeeRefund.id)).where(FeeRefund.invoice_id == invoice.id)
        )
    ).scalar() or 0
    if refunds:
        raise HTTPException(
            status_code=409, detail="This invoice has refunds on record and cannot be deleted."
        )
    await db.execute(delete(FeeInstallment).where(FeeInstallment.invoice_id == invoice.id))
    await db.execute(delete(FeeConcession).where(FeeConcession.invoice_id == invoice.id))
    # Keep the payment rows and their identity, then let the invoice go.
    for p in voided_payments:
        p.invoice_id = None
        p.student_id = p.student_id or invoice.student_id
        p.invoice_number = p.invoice_number or invoice.invoice_number
    await db.flush()
    await db.delete(invoice)

    from app.api.deps import record_activity

    await record_activity(
        db, user.organization_id, user.id, "fees.invoice_delete",
        entity_type="fee_invoice", entity_id=invoice_id,
        details={
            "invoice_number": invoice.invoice_number,
            "total_amount": invoice.total_amount,
            "paid_amount": invoice.paid_amount,
            "voided_payments": [
                {"id": p.id, "receipt_number": p.receipt_number, "amount": p.amount,
                 "void_reason": p.void_reason}
                for p in voided_payments
            ],
        },
    )
    await db.commit()
    return {
        "id": invoice_id,
        "deleted": True,
        "voided_payments_kept": [p.id for p in voided_payments],
    }

class VoidPaymentIn(BaseModel):
    reason: str = Field(min_length=3, max_length=300)


@router.post("/payments/{payment_id}/void")
async def void_payment(
    payment_id: int,
    data: VoidPaymentIn,
    user: User = Depends(require_permission("fees.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Undo a payment recorded by mistake. The payment row stays, marked void with the
    reason and who voided it; the invoice goes back to what is actually owed. A payment
    with a refund against it cannot be voided, because the refund would point at nothing."""
    payment = (
        await db.execute(
            select(FeePayment).where(
                FeePayment.id == payment_id,
                FeePayment.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not payment:
        raise HTTPException(status_code=404, detail="Payment not found")
    if getattr(payment, "voided_at", None) is not None:
        raise HTTPException(status_code=409, detail="This payment has already been voided")

    refunds = (
        await db.execute(
            select(func.count(FeeRefund.id)).where(FeeRefund.payment_id == payment.id)
        )
    ).scalar() or 0
    if refunds:
        raise HTTPException(
            status_code=409,
            detail="This payment has a refund against it. Reverse the refund first, then void the payment.",
        )

    invoice = await db.get(FeeInvoice, payment.invoice_id)
    if not invoice or invoice.organization_id != user.organization_id:
        raise HTTPException(status_code=404, detail="Invoice not found")

    payment.voided_at = datetime.now(timezone.utc)
    payment.voided_by = user.id
    payment.void_reason = data.reason
    invoice.paid_amount = max(_money(invoice.paid_amount - payment.amount), 0.0)
    invoice.status = _invoice_status(invoice)

    from app.api.deps import record_activity

    await record_activity(
        db, user.organization_id, user.id, "fees.payment_void",
        entity_type="fee_payment", entity_id=payment.id,
        details={
            "reason": data.reason,
            "amount": payment.amount,
            "receipt_number": payment.receipt_number,
            "invoice_id": invoice.id,
        },
    )
    await db.commit()
    return {
        "id": payment.id,
        "voided": True,
        "void_reason": payment.void_reason,
        "invoice_id": invoice.id,
        "invoice_paid_amount": invoice.paid_amount,
        "invoice_status": invoice.status,
    }
