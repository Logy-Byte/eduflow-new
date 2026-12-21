"""Student ID cards: one card, or a class set, printable straight from the browser."""
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import HTMLResponse
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, own_student_ids
from app.core.db import get_db
from app.models import Organization, SchoolClass, StudentProfile, User

router = APIRouter(prefix="/students", tags=["Student ID cards"])


def _esc(value) -> str:
    return (
        str(value or "")
        .replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")
    )


def _barcode(value: str) -> str:
    """A scannable-looking stripe built from the characters themselves.

    It is a printed code, not a real symbology: the admission number is printed under it
    in full so a person can type it, and a school that needs true Code 39 can swap this
    for a library without changing anything else here.
    """
    bits = "".join(format(ord(ch), "08b") for ch in value or "0")
    bars = "".join(
        f'<span style="display:inline-block;width:{1 if b == "0" else 3}px;height:34px;'
        f'background:{"#111" if i % 2 == 0 else "#fff"}"></span>'
        for i, b in enumerate(bits)
    )
    return f'<div class="bar">{bars}</div>'


def _card(student: StudentProfile, student_user: User, klass, school: str) -> str:
    name = student_user.full_name if student_user else ""
    class_label = ""
    if klass is not None:
        class_label = f"{klass.name} {getattr(klass, 'section', '') or ''}".strip()
    return f"""
<div class="card">
  <div class="band">{_esc(school)}</div>
  <div class="photo">{_esc((name or "?")[:1])}</div>
  <div class="who">
    <div class="name">{_esc(name)}</div>
    <div class="line">Class {_esc(class_label)}</div>
    <div class="line">Roll {_esc(student.roll_number)}</div>
    <div class="line">Adm {_esc(student.admission_number)}</div>
    <div class="line">Blood group {_esc(student.blood_group)}</div>
  </div>
  {_barcode(student.admission_number or str(student.id))}
  <div class="code">{_esc(student.admission_number or student.id)}</div>
  <div class="foot">If found, please return to the school office.</div>
</div>
"""


_STYLE = """
 body{font-family:system-ui,Segoe UI,Arial,sans-serif;background:#f4f5f7;margin:0;padding:24px}
 .sheet{display:flex;flex-wrap:wrap;gap:16px;justify-content:flex-start}
 .card{width:340px;background:#fff;border-radius:12px;padding:16px 18px 14px;
       box-shadow:0 1px 3px rgba(0,0,0,.10);position:relative}
 .band{font-size:12px;letter-spacing:.08em;text-transform:uppercase;color:#5b21b6;font-weight:700;
       border-bottom:2px solid #ddd6fe;padding-bottom:6px;margin-bottom:10px}
 .photo{width:54px;height:54px;border-radius:50%;background:#ede9fe;color:#5b21b6;
        display:flex;align-items:center;justify-content:center;font-size:24px;font-weight:700;
        position:absolute;top:44px;right:18px}
 .who{min-height:78px}
 .name{font-size:17px;font-weight:700;margin-bottom:4px;padding-right:64px}
 .line{font-size:12px;color:#444}
 .bar{margin-top:10px;white-space:nowrap;overflow:hidden;height:34px}
 .code{font-family:ui-monospace,Menlo,monospace;font-size:11px;color:#333;letter-spacing:.12em}
 .foot{margin-top:8px;font-size:10px;color:#6b7280}
 @media print{body{background:#fff;padding:0}.sheet{gap:10px}.card{box-shadow:none;border:1px solid #ddd;
   page-break-inside:avoid}}
"""


@router.get("/{student_id}/id-card", response_class=HTMLResponse)
async def id_card(
    student_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """One student's card, ready to print."""
    student = (
        await db.execute(
            select(StudentProfile)
            .options(selectinload(StudentProfile.user))
            .where(
                StudentProfile.id == student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not student:
        raise HTTPException(status_code=404, detail="Student not found")
    staff = has_any_permission(user, "students.manage", "reports.view", "id_cards.print")
    if not staff and student_id not in await own_student_ids(db, user):
        raise HTTPException(status_code=404, detail="Student not found")

    klass = None
    if student.class_id:
        klass = (
            await db.execute(select(SchoolClass).where(SchoolClass.id == student.class_id))
        ).scalar_one_or_none()
    org = await db.get(Organization, user.organization_id)
    html = f"""<!doctype html><html><head><meta charset="utf-8"><title>ID card</title>
<style>{_STYLE}</style></head><body><div class="sheet">
{_card(student, student.user, klass, org.name if org else "EduFlow")}
</div></body></html>"""
    return HTMLResponse(content=html)


@router.get("/id-cards", response_class=HTMLResponse)
async def id_cards_for_class(
    class_id: Optional[int] = None,
    student_ids: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """A class set in one sheet, or the ids given, comma separated."""
    if not has_any_permission(user, "students.manage", "reports.view", "id_cards.print"):
        raise HTTPException(status_code=403, detail="You cannot print ID cards")
    query = (
        select(StudentProfile)
        .options(selectinload(StudentProfile.user))
        .where(StudentProfile.organization_id == user.organization_id)
    )
    if class_id:
        query = query.where(StudentProfile.class_id == class_id)
    if student_ids:
        wanted = [int(x) for x in student_ids.split(",") if x.strip().isdigit()]
        if not wanted:
            raise HTTPException(status_code=422, detail="student_ids must be a comma separated list of numbers")
        query = query.where(StudentProfile.id.in_(wanted))

    students = (await db.execute(query.order_by(StudentProfile.roll_number))).scalars().all()
    if not students:
        raise HTTPException(status_code=404, detail="No students matched")

    classes = {
        c.id: c
        for c in (
            await db.execute(
                select(SchoolClass).where(SchoolClass.organization_id == user.organization_id)
            )
        ).scalars().all()
    }
    org = await db.get(Organization, user.organization_id)
    school = org.name if org else "EduFlow"
    cards = "".join(
        _card(s, s.user, classes.get(s.class_id), school) for s in students
    )
    html = f"""<!doctype html><html><head><meta charset="utf-8"><title>ID cards</title>
<style>{_STYLE}</style></head><body><div class="sheet">{cards}</div></body></html>"""
    return HTMLResponse(content=html)
