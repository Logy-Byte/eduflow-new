"""A payslip as a document the staff member can keep.

The payroll module already computes and stores a monthly payslip: days worked, basic, allowances,
deductions, leave deduction and net pay, plus a breakdown. Until now that only existed as a row in
a list. This renders the stored figures as a one-page PDF the school can hand over or email.

It computes nothing. Whatever the payroll run decided is what appears here, so a payslip can never
disagree with the record it came from. Statutory deductions (PF, ESI, TDS) are not calculated here
or anywhere in EduFlow; if a school enters them as deductions, they show up under deductions like
any other line.
"""
from datetime import datetime
from io import BytesIO
from typing import Optional

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.platypus import (
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)

from app.models import Organization, SalaryPayslip


def _money(value: Optional[float]) -> str:
    try:
        return f"{float(value or 0):,.2f}"
    except (TypeError, ValueError):
        return "0.00"


def _days(value: Optional[float]) -> str:
    try:
        number = float(value or 0)
    except (TypeError, ValueError):
        return "0"
    return f"{number:g}"


def _month_label(month: str) -> str:
    """'2026-12' -> 'December 2026'; anything unexpected is shown as stored."""
    try:
        parsed = datetime.strptime(month, "%Y-%m")
        return parsed.strftime("%B %Y")
    except (TypeError, ValueError):
        return month or ""


LABELS = {
    "hra": "House rent allowance",
    "da": "Dearness allowance",
    "ta": "Travel allowance",
    "medical": "Medical allowance",
    "pf": "Provident fund",
    "esi": "ESI",
    "tds": "TDS",
    "professional_tax": "Professional tax",
    "pt": "Professional tax",
}


def _label(key: str) -> str:
    clean = str(key).replace("_", " ").strip()
    return LABELS.get(str(key).strip().lower(), clean[:1].upper() + clean[1:])


def _deduction_lines(payslip: SalaryPayslip) -> list:
    """The deductions the payroll run recorded, as (label, amount) rows.

    `breakdown` is whatever the generator stored; if it holds named deductions we print them,
    otherwise the single stored total is shown rather than an invented split.
    """
    rows = []
    breakdown = payslip.breakdown if isinstance(payslip.breakdown, dict) else {}
    named = breakdown.get("deductions") if isinstance(breakdown.get("deductions"), dict) else None
    stored_total = float(payslip.deductions_total or 0)
    named_sum = 0.0
    if named:
        for label, amount in named.items():
            value = float(amount or 0)
            named_sum += value
            rows.append((_label(label), value))
    if not named and stored_total:
        rows.append(("Deductions", stored_total))
        named_sum = stored_total
    elif named:
        # The stored total can include deductions the breakdown does not name; show the remainder
        # so the column adds up to the total on the same sheet instead of quietly disagreeing.
        remainder = round(stored_total - named_sum, 2)
        if remainder > 0.005:
            rows.append(("Other deductions", remainder))
    leave = float(payslip.leave_deduction or 0)
    if leave:
        rows.append(("Unpaid leave", leave))
    return rows


def _allowance_lines(payslip: SalaryPayslip) -> list:
    rows = []
    breakdown = payslip.breakdown if isinstance(payslip.breakdown, dict) else {}
    named = breakdown.get("allowances") if isinstance(breakdown.get("allowances"), dict) else None
    if named:
        for label, amount in named.items():
            rows.append((_label(label), float(amount or 0)))
    hra = float(breakdown.get("hra") or 0) if isinstance(breakdown, dict) else 0.0
    if hra:
        rows.append(("House rent allowance", hra))
    return rows


def build_payslip_pdf(payslip: SalaryPayslip, org: Organization) -> bytes:
    """The payslip as PDF bytes, built only from what the payroll run stored."""
    buffer = BytesIO()
    doc = SimpleDocTemplate(
        buffer,
        pagesize=A4,
        leftMargin=18 * mm,
        rightMargin=18 * mm,
        topMargin=16 * mm,
        bottomMargin=16 * mm,
        title=f"Payslip {payslip.month}",
        author=org.name or "EduFlow",
        subject="Salary payslip",
    )
    styles = getSampleStyleSheet()
    small = ParagraphStyle("small", parent=styles["Normal"], fontSize=8.5, leading=11)
    right = ParagraphStyle("right", parent=styles["Normal"], fontSize=9, alignment=2)

    story = []
    header = Table(
        [[Paragraph(f"<b>{org.name or 'School'}</b>", styles["Title"]),
          Paragraph("<b>PAYSLIP</b>", right)]],
        colWidths=[doc.width * 0.7, doc.width * 0.3],
    )
    header.setStyle(TableStyle([
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 0),
        ("RIGHTPADDING", (0, 0), (-1, -1), 0),
    ]))
    story.append(header)
    if org.address:
        story.append(Paragraph(str(org.address), small))
    story.append(Spacer(1, 6 * mm))

    staff = [
        Paragraph("<b>Paid to</b>", small),
        Paragraph(payslip.user.full_name if payslip.user else "Staff", small),
    ]
    if payslip.user and payslip.user.email:
        staff.append(Paragraph(payslip.user.email, small))
    meta = [
        Paragraph(f"<b>Month</b> {_month_label(payslip.month)}", small),
        Paragraph(f"<b>Category</b> {(payslip.staff_category or '').title()}", small),
        Paragraph(f"<b>Status</b> {(payslip.status or '').title()}", small),
    ]
    if payslip.paid_at:
        meta.append(Paragraph(f"<b>Paid on</b> {payslip.paid_at.strftime('%d %b %Y')}", small))
    if payslip.payment_reference:
        meta.append(Paragraph(f"<b>Reference</b> {payslip.payment_reference}", small))
    parties = Table([[staff, meta]], colWidths=[doc.width * 0.5, doc.width * 0.5])
    parties.setStyle(TableStyle([
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 0),
        ("RIGHTPADDING", (0, 0), (-1, -1), 0),
    ]))
    story.append(parties)
    story.append(Spacer(1, 5 * mm))

    days = [
        ["Working days", _days(payslip.working_days)],
        ["Present", _days(payslip.present_days)],
        ["Paid leave", _days(payslip.paid_leave_days)],
        ["Unpaid leave", _days(payslip.unpaid_leave_days)],
    ]
    days_table = Table(days, colWidths=[45 * mm, 30 * mm], hAlign="LEFT")
    days_table.setStyle(TableStyle([
        ("FONTSIZE", (0, 0), (-1, -1), 8.5),
        ("ALIGN", (1, 0), (1, -1), "RIGHT"),
        ("TOPPADDING", (0, 0), (-1, -1), 2),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 2),
        ("LINEBELOW", (0, 0), (-1, -1), 0.3, colors.HexColor("#E2E8F0")),
    ]))
    story.append(days_table)
    story.append(Spacer(1, 5 * mm))

    earnings = [("Basic", float(payslip.basic_amount or 0))]
    earnings.extend(_allowance_lines(payslip))
    earnings_total = sum(amount for _, amount in earnings)
    deductions = _deduction_lines(payslip)
    # Everything taken off this month: the payroll total plus any unpaid-leave deduction, which the
    # generator keeps in its own field. The sheet must tie to the stored net pay.
    deductions_total = round(float(payslip.deductions_total or 0) + float(payslip.leave_deduction or 0), 2)

    rows = [["Earnings", "Amount", "Deductions", "Amount"]]
    length = max(len(earnings), len(deductions))
    for index in range(length):
        left = earnings[index] if index < len(earnings) else ("", None)
        right_item = deductions[index] if index < len(deductions) else ("", None)
        rows.append([
            left[0],
            _money(left[1]) if left[1] is not None else "",
            right_item[0],
            _money(right_item[1]) if right_item[1] is not None else "",
        ])
    rows.append(["Gross", _money(payslip.gross_salary or earnings_total), "Total deductions", _money(deductions_total)])

    money_table = Table(
        rows,
        colWidths=[doc.width * 0.32, doc.width * 0.18, doc.width * 0.32, doc.width * 0.18],
    )
    money_table.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#F1F5F9")),
        ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
        ("FONTNAME", (0, -1), (-1, -1), "Helvetica-Bold"),
        ("FONTSIZE", (0, 0), (-1, -1), 8.5),
        ("ALIGN", (1, 0), (1, -1), "RIGHT"),
        ("ALIGN", (3, 0), (3, -1), "RIGHT"),
        ("LINEBELOW", (0, 0), (-1, -1), 0.3, colors.HexColor("#E2E8F0")),
        ("TOPPADDING", (0, 0), (-1, -1), 4),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
    ]))
    story.append(money_table)
    story.append(Spacer(1, 5 * mm))

    net = Table(
        [["Net pay", _money(payslip.net_salary)]],
        colWidths=[doc.width * 0.5, doc.width * 0.5],
    )
    net.setStyle(TableStyle([
        ("FONTNAME", (0, 0), (-1, -1), "Helvetica-Bold"),
        ("FONTSIZE", (0, 0), (-1, -1), 12),
        ("ALIGN", (1, 0), (1, -1), "RIGHT"),
        ("LINEABOVE", (0, 0), (-1, 0), 0.8, colors.HexColor("#94A3B8")),
        ("TOPPADDING", (0, 0), (-1, -1), 6),
    ]))
    story.append(net)

    if payslip.remarks:
        story.append(Spacer(1, 4 * mm))
        story.append(Paragraph(f"Remarks: {payslip.remarks}", small))

    story.append(Spacer(1, 8 * mm))
    story.append(Paragraph(
        "This payslip is a record of the figures approved in the school's payroll run. "
        "Statutory deductions are shown only if the school entered them; EduFlow does not calculate PF, ESI or TDS.",
        small,
    ))
    doc.build(story)
    return buffer.getvalue()
