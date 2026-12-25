"""Staff Salary Maintenance & Monthly Payroll API (Teaching & Support Staff)."""
from datetime import date, datetime, timezone
import calendar
from typing import Dict, Literal, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, require_permission
from app.core.db import get_db
from app.core.notifications.comms_service import comms_service
from app.models import LeaveRequest, Organization, SalaryPayslip, StaffAttendance, StaffSalaryStructure, User
from app.services.payslip_pdf import build_payslip_pdf
from fastapi import Response

router = APIRouter(prefix="/payroll", tags=["Staff Salary & Payroll"])

SUPPORT_TYPES = {"support_staff", "staff", "accountant", "librarian", "driver", "security", "clerk", "lab_assistant"}


class SalaryStructureUpsert(BaseModel):
    staff_category: Optional[Literal["teaching", "support"]] = None
    designation: Optional[str] = Field(default=None, max_length=100)
    basic_salary: float = Field(default=0.0, ge=0)
    hra: float = Field(default=0.0, ge=0)
    allowances: Dict[str, float] = Field(default_factory=dict)
    deductions: Dict[str, float] = Field(default_factory=dict)
    hourly_rate: float = Field(default=0.0, ge=0)
    bank_name: Optional[str] = Field(default=None, max_length=100)
    bank_account_last4: Optional[str] = Field(default=None, max_length=10)
    ifsc_code: Optional[str] = Field(default=None, max_length=20)
    payment_mode: Literal["bank_transfer", "upi", "cash", "cheque"] = "bank_transfer"
    is_active: bool = True


class PayrollGenerateRequest(BaseModel):
    month: str = Field(..., pattern=r"^\d{4}-\d{2}$", description="YYYY-MM")
    working_days: Optional[int] = Field(default=None, ge=1, le=31)
    staff_category: Optional[Literal["teaching", "support"]] = None


class PayslipPayRequest(BaseModel):
    payment_reference: Optional[str] = Field(default=None, max_length=120)
    remarks: Optional[str] = Field(default=None, max_length=255)
    notify_staff: bool = True


def _structure_out(s: StaffSalaryStructure) -> dict:
    allowances_sum = sum(float(v or 0.0) for v in (s.allowances or {}).values())
    deductions_sum = sum(float(v or 0.0) for v in (s.deductions or {}).values())
    gross = float(s.basic_salary or 0.0) + float(s.hra or 0.0) + allowances_sum
    net = max(0.0, gross - deductions_sum)
    return {
        "id": s.id,
        "user_id": s.user_id,
        "staff_name": s.user.full_name if s.user else None,
        "email": s.user.email if s.user else None,
        "staff_category": s.staff_category,
        "designation": s.designation,
        "basic_salary": s.basic_salary,
        "hra": s.hra,
        "allowances": s.allowances or {},
        "deductions": s.deductions or {},
        "gross_monthly": round(gross, 2),
        "net_monthly": round(net, 2),
        "hourly_rate": s.hourly_rate,
        "bank_name": s.bank_name,
        "bank_account_last4": s.bank_account_last4,
        "ifsc_code": s.ifsc_code,
        "payment_mode": s.payment_mode,
        "is_active": s.is_active,
    }


def _payslip_out(p: SalaryPayslip) -> dict:
    return {
        "id": p.id,
        "user_id": p.user_id,
        "staff_name": p.user.full_name if p.user else None,
        "email": p.user.email if p.user else None,
        "month": p.month,
        "staff_category": p.staff_category,
        "working_days": p.working_days,
        "present_days": p.present_days,
        "paid_leave_days": p.paid_leave_days,
        "unpaid_leave_days": p.unpaid_leave_days,
        "basic_amount": p.basic_amount,
        "allowances_total": p.allowances_total,
        "gross_salary": p.gross_salary,
        "deductions_total": p.deductions_total,
        "leave_deduction": p.leave_deduction,
        "net_salary": p.net_salary,
        "breakdown": p.breakdown or {},
        "status": p.status,
        "payment_reference": p.payment_reference,
        "paid_at": p.paid_at.isoformat() if p.paid_at else None,
        "remarks": p.remarks,
    }


@router.get("/structures")
async def list_salary_structures(
    staff_category: Optional[Literal["teaching", "support"]] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    q = (
        select(StaffSalaryStructure)
        .options(selectinload(StaffSalaryStructure.user))
        .where(StaffSalaryStructure.organization_id == user.organization_id)
    )
    if not has_any_permission(user, "payroll.manage", "payroll.approve"):
        q = q.where(StaffSalaryStructure.user_id == user.id)
    elif staff_category:
        q = q.where(StaffSalaryStructure.staff_category == staff_category)
    rows = (await db.execute(q.order_by(StaffSalaryStructure.id))).scalars().all()
    return [_structure_out(r) for r in rows]


@router.put("/structures/{user_id}")
async def upsert_salary_structure(
    user_id: int,
    body: SalaryStructureUpsert,
    user: User = Depends(require_permission("payroll.manage")),
    db: AsyncSession = Depends(get_db),
):
    staff = (
        await db.execute(
            select(User).where(
                User.id == user_id,
                User.organization_id == user.organization_id,
                User.user_type.notin_(["student", "parent"]),
            )
        )
    ).scalar_one_or_none()
    if not staff:
        raise HTTPException(status_code=404, detail="Staff member not found")

    inferred_cat = "support" if (staff.user_type or "").lower() in SUPPORT_TYPES else "teaching"
    cat = body.staff_category or inferred_cat

    struct = (
        await db.execute(
            select(StaffSalaryStructure).where(
                StaffSalaryStructure.organization_id == user.organization_id,
                StaffSalaryStructure.user_id == user_id,
            )
        )
    ).scalar_one_or_none()

    if not struct:
        struct = StaffSalaryStructure(organization_id=user.organization_id, user_id=user_id)
        db.add(struct)

    struct.staff_category = cat
    struct.designation = body.designation
    struct.basic_salary = body.basic_salary
    struct.hra = body.hra
    struct.allowances = body.allowances
    struct.deductions = body.deductions
    struct.hourly_rate = body.hourly_rate
    struct.bank_name = body.bank_name
    struct.bank_account_last4 = body.bank_account_last4
    struct.ifsc_code = body.ifsc_code
    struct.payment_mode = body.payment_mode
    struct.is_active = body.is_active

    await db.commit()
    struct = (
        await db.execute(
            select(StaffSalaryStructure)
            .options(selectinload(StaffSalaryStructure.user))
            .where(StaffSalaryStructure.id == struct.id)
        )
    ).scalar_one()
    return _structure_out(struct)


@router.post("/generate")
async def generate_monthly_payroll(
    body: PayrollGenerateRequest,
    user: User = Depends(require_permission("payroll.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Generate or refresh draft payslips for YYYY-MM using StaffAttendance and LeaveRequests."""
    yr, mo = map(int, body.month.split("-"))
    if mo < 1 or mo > 12:
        raise HTTPException(status_code=422, detail="Month must be YYYY-MM")
    days_in_month = calendar.monthrange(yr, mo)[1]
    month_start = date(yr, mo, 1)
    month_end = date(yr, mo, days_in_month)
    working_days = body.working_days or 26

    q = (
        select(StaffSalaryStructure)
        .options(selectinload(StaffSalaryStructure.user))
        .where(
            StaffSalaryStructure.organization_id == user.organization_id,
            StaffSalaryStructure.is_active == True,
        )
    )
    if body.staff_category:
        q = q.where(StaffSalaryStructure.staff_category == body.staff_category)
    structures = (await db.execute(q)).scalars().all()
    if not structures:
        raise HTTPException(status_code=400, detail="No active staff salary structures configured")

    created_or_updated = []
    for st in structures:
        existing = (
            await db.execute(
                select(SalaryPayslip).where(
                    SalaryPayslip.organization_id == user.organization_id,
                    SalaryPayslip.user_id == st.user_id,
                    SalaryPayslip.month == body.month,
                )
            )
        ).scalar_one_or_none()
        if existing and existing.status == "paid":
            created_or_updated.append(_payslip_out(existing))
            continue

        # Count absences & half-days from StaffAttendance
        att_rows = (
            await db.execute(
                select(StaffAttendance).where(
                    StaffAttendance.organization_id == user.organization_id,
                    StaffAttendance.user_id == st.user_id,
                    StaffAttendance.date >= month_start,
                    StaffAttendance.date <= month_end,
                )
            )
        ).scalars().all()

        absent_days = sum(1.0 for a in att_rows if a.status == "absent")
        half_days = sum(0.5 for a in att_rows if a.status == "half_day")
        leave_att_days = sum(1.0 for a in att_rows if a.status == "leave")

        # Count approved leave days overlapping this month
        leaves = (
            await db.execute(
                select(LeaveRequest).where(
                    LeaveRequest.organization_id == user.organization_id,
                    LeaveRequest.applicant_user_id == st.user_id,
                    LeaveRequest.status == "approved",
                    LeaveRequest.start_date <= month_end,
                    LeaveRequest.end_date >= month_start,
                )
            )
        ).scalars().all()
        # Count only the part of each approved leave that falls inside this month. A leave from
        # 20 Dec to 10 Jan used to count all of its days in both December and January, which put
        # more paid days on a payslip than the month has.
        approved_leave_days = 0.0
        for lv in leaves:
            overlap_start = max(lv.start_date, month_start)
            overlap_end = min(lv.end_date, month_end)
            if overlap_end < overlap_start:
                continue
            overlap_days = (overlap_end - overlap_start).days + 1
            span_days = (lv.end_date - lv.start_date).days + 1
            recorded = float(lv.total_days or 0.0)
            approved_leave_days += recorded if span_days <= 0 else recorded * overlap_days / span_days
        approved_leave_days = round(approved_leave_days, 2)

        # The three day counts must add up to the working days printed on the same payslip: cap
        # leave against the month, then absences against what is left, so present can never go
        # negative and the sheet never shows more days than the month contains.
        unpaid_days = round(absent_days + half_days, 2)
        paid_leave_days = round(max(approved_leave_days, leave_att_days), 2)
        paid_leave_days = min(paid_leave_days, float(working_days))
        unpaid_days = min(unpaid_days, max(0.0, float(working_days) - paid_leave_days))
        present_days = round(max(0.0, working_days - unpaid_days - paid_leave_days), 2)

        allowances_total = round(float(st.hra or 0.0) + sum(float(v or 0.0) for v in (st.allowances or {}).values()), 2)
        deductions_total = round(sum(float(v or 0.0) for v in (st.deductions or {}).values()), 2)
        gross = round(float(st.basic_salary or 0.0) + allowances_total, 2)
        per_day_rate = gross / working_days if working_days else 0.0
        leave_deduction = round(unpaid_days * per_day_rate, 2)
        net = round(max(0.0, gross - deductions_total - leave_deduction), 2)

        if not existing:
            existing = SalaryPayslip(
                organization_id=user.organization_id,
                user_id=st.user_id,
                month=body.month,
            )
            db.add(existing)

        existing.staff_category = st.staff_category
        existing.working_days = working_days
        existing.present_days = present_days
        existing.paid_leave_days = paid_leave_days
        existing.unpaid_leave_days = unpaid_days
        existing.basic_amount = round(float(st.basic_salary or 0.0), 2)
        existing.allowances_total = allowances_total
        existing.gross_salary = gross
        existing.deductions_total = deductions_total
        existing.leave_deduction = leave_deduction
        existing.net_salary = net
        existing.breakdown = {
            "hra": st.hra,
            "allowances": st.allowances or {},
            "deductions": st.deductions or {},
            "per_day_rate": round(per_day_rate, 2),
        }
        existing.status = "draft"
        await db.flush()
        existing.user = st.user
        created_or_updated.append(_payslip_out(existing))

    await db.commit()
    return {"month": body.month, "count": len(created_or_updated), "payslips": created_or_updated}


@router.get("/payslips")
async def list_payslips(
    month: Optional[str] = Query(default=None),
    staff_category: Optional[Literal["teaching", "support"]] = None,
    status_filter: Optional[Literal["draft", "approved", "paid"]] = Query(default=None, alias="status"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    q = (
        select(SalaryPayslip)
        .options(selectinload(SalaryPayslip.user))
        .where(SalaryPayslip.organization_id == user.organization_id)
    )
    if not has_any_permission(user, "payroll.manage", "payroll.approve"):
        q = q.where(SalaryPayslip.user_id == user.id)
    if month:
        q = q.where(SalaryPayslip.month == month)
    if staff_category:
        q = q.where(SalaryPayslip.staff_category == staff_category)
    if status_filter:
        q = q.where(SalaryPayslip.status == status_filter)
    rows = (await db.execute(q.order_by(SalaryPayslip.month.desc(), SalaryPayslip.id.desc()))).scalars().all()
    return [_payslip_out(r) for r in rows]


@router.get("/payslips/{payslip_id}/pdf")
async def download_payslip_pdf(
    payslip_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The payslip as a PDF the staff member can keep.

    Whoever runs payroll can download any payslip in the school; anyone else can download only
    their own. Nothing is recalculated here: the figures are the ones the payroll run stored.
    """
    p = (
        await db.execute(
            select(SalaryPayslip)
            .options(selectinload(SalaryPayslip.user))
            .where(SalaryPayslip.id == payslip_id, SalaryPayslip.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not p:
        raise HTTPException(status_code=404, detail="Payslip not found")
    if p.user_id != user.id and not has_any_permission(user, "payroll.manage", "payroll.approve"):
        raise HTTPException(status_code=403, detail="You can only download your own payslip")
    org = (
        await db.execute(select(Organization).where(Organization.id == user.organization_id))
    ).scalars().first()
    pdf = build_payslip_pdf(p, org)
    return Response(
        content=pdf,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="payslip-{p.month}.pdf"',
            "Content-Length": str(len(pdf)),
        },
    )


@router.post("/payslips/{payslip_id}/approve")
async def approve_payslip(
    payslip_id: int,
    user: User = Depends(require_permission("payroll.approve")),
    db: AsyncSession = Depends(get_db),
):
    p = (
        await db.execute(
            select(SalaryPayslip)
            .options(selectinload(SalaryPayslip.user))
            .where(SalaryPayslip.id == payslip_id, SalaryPayslip.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not p:
        raise HTTPException(status_code=404, detail="Payslip not found")
    if p.status == "paid":
        return _payslip_out(p)
    p.status = "approved"
    p.approved_by = user.id
    await db.commit()
    return _payslip_out(p)


@router.post("/payslips/{payslip_id}/pay")
async def disburse_payslip(
    payslip_id: int,
    body: PayslipPayRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("payroll.approve")),
    db: AsyncSession = Depends(get_db),
):
    p = (
        await db.execute(
            select(SalaryPayslip)
            .options(selectinload(SalaryPayslip.user))
            .where(SalaryPayslip.id == payslip_id, SalaryPayslip.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not p:
        raise HTTPException(status_code=404, detail="Payslip not found")

    p.status = "paid"
    p.approved_by = p.approved_by or user.id
    p.payment_reference = body.payment_reference or f"SAL-{p.month.replace('-', '')}-{p.user_id}"
    p.remarks = body.remarks
    p.paid_at = datetime.now(timezone.utc)
    await db.commit()

    if body.notify_staff and p.user and p.user.email:
        background_tasks.add_task(
            comms_service.send_categorized_email,
            category="payroll",
            to_email=p.user.email,
            recipient_name=p.user.full_name,
            context={
                "invoice_id": p.payment_reference,
                "amount": str(p.net_salary),
                "payment_method": "Bank Transfer",
                "date": p.month,
                "receipt_url": "/payroll",
                "org_name": user.organization.name if user.organization else "EduFlow",
            },
        )
    return _payslip_out(p)
