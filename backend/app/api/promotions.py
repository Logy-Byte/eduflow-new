"""Student promotion, transfer and academic-year roll-over.

Every move is written to ``student_promotions`` as an immutable audit row:
who moved the student, from which class to which, on what date, under which
exam or reason. History is never rewritten - reading a student's timeline
reads the audit rows, not the current class field.
"""
from datetime import date, datetime, timezone
from typing import List, Optional
import re
import uuid

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import BaseModel, Field
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import (
    get_current_user,
    get_user_permissions,
    record_activity,
    require_permission,
)
from app.core.db import get_db
from app.models import (
    AcademicYear,
    Exam,
    SchoolClass,
    StudentProfile,
    StudentPromotion,
    StudentTermResult,
    User,
)

router = APIRouter(prefix="/promotions", tags=["Student Promotion & Roll-over"])

PROMOTION_TYPES = {"class_promotion", "single_promotion", "transfer", "rollover"}
_GRADE_RE = re.compile(r"(\d+)")


# --------------------------------------------------------------------------- #
# Helpers
# --------------------------------------------------------------------------- #
def class_label(cls: Optional[SchoolClass]) -> Optional[str]:
    if cls is None:
        return None
    return f"{cls.name} - {cls.section}" if cls.section else cls.name


def next_class_name(name: str) -> str:
    """'Grade 1' -> 'Grade 2'. Names without a number are returned unchanged."""
    match = _GRADE_RE.search(name or "")
    if not match:
        return name
    number = int(match.group(1))
    return f"{name[:match.start()]}{number + 1}{name[match.end():]}"


def grade_number(name: str) -> Optional[int]:
    match = _GRADE_RE.search(name or "")
    return int(match.group(1)) if match else None


async def _get_class(db: AsyncSession, org_id: int, class_id: int) -> SchoolClass:
    res = await db.execute(
        select(SchoolClass).where(
            SchoolClass.id == class_id, SchoolClass.organization_id == org_id
        )
    )
    cls = res.scalar_one_or_none()
    if cls is None:
        raise HTTPException(status_code=404, detail="Class not found in this institution")
    return cls


async def _get_exam(db: AsyncSession, org_id: int, exam_id: Optional[int]) -> Optional[Exam]:
    if exam_id is None:
        return None
    res = await db.execute(
        select(Exam).where(Exam.id == exam_id, Exam.organization_id == org_id)
    )
    exam = res.scalar_one_or_none()
    if exam is None:
        raise HTTPException(status_code=404, detail="Exam not found in this institution")
    return exam


async def _get_year(db: AsyncSession, org_id: int, year_id: Optional[int]) -> Optional[AcademicYear]:
    if year_id is None:
        return None
    res = await db.execute(
        select(AcademicYear).where(
            AcademicYear.id == year_id, AcademicYear.organization_id == org_id
        )
    )
    year = res.scalar_one_or_none()
    if year is None:
        raise HTTPException(status_code=404, detail="Academic year not found in this institution")
    return year


async def _class_students(
    db: AsyncSession, org_id: int, class_id: int
) -> List[StudentProfile]:
    res = await db.execute(
        select(StudentProfile)
        .options(selectinload(StudentProfile.user), selectinload(StudentProfile.school_class))
        .where(
            StudentProfile.organization_id == org_id,
            StudentProfile.class_id == class_id,
        )
        .order_by(StudentProfile.roll_number, StudentProfile.id)
    )
    return list(res.scalars().all())


async def _get_student(db: AsyncSession, org_id: int, student_id: int) -> StudentProfile:
    res = await db.execute(
        select(StudentProfile)
        .options(selectinload(StudentProfile.user), selectinload(StudentProfile.school_class))
        .where(
            StudentProfile.id == student_id,
            StudentProfile.organization_id == org_id,
        )
    )
    student = res.scalar_one_or_none()
    if student is None:
        raise HTTPException(status_code=404, detail="Student record not found")
    return student


def _student_row(profile: StudentProfile) -> dict:
    return {
        "id": profile.id,
        "user_id": profile.user_id,
        "full_name": profile.user.full_name if profile.user else None,
        "email": profile.user.email if profile.user else None,
        "roll_number": profile.roll_number,
        "admission_number": profile.admission_number,
        "class_id": profile.class_id,
        "class_name": class_label(profile.school_class),
        "status": profile.status,
    }


def _promotion_row(p: StudentPromotion, student_name: Optional[str] = None,
                   from_name: Optional[str] = None, to_name: Optional[str] = None,
                   exam_title: Optional[str] = None,
                   promoter_name: Optional[str] = None) -> dict:
    return {
        "id": p.id,
        "student_id": p.student_id,
        "student_name": student_name,
        "from_class_id": p.from_class_id,
        "from_class_name": from_name,
        "to_class_id": p.to_class_id,
        "to_class_name": to_name,
        "from_academic_year_id": p.from_academic_year_id,
        "to_academic_year_id": p.to_academic_year_id,
        "exam_id": p.exam_id,
        "exam_title": exam_title,
        "promotion_type": p.promotion_type,
        "reason": p.reason,
        "remarks": p.remarks,
        "roll_number_before": p.roll_number_before,
        "roll_number_after": p.roll_number_after,
        "batch_id": p.batch_id,
        "promoted_by": p.promoted_by,
        "promoted_by_name": promoter_name,
        "promoted_at": p.promoted_at,
    }


async def _enrich(db: AsyncSession, org_id: int, rows: List[StudentPromotion]) -> List[dict]:
    """Attach names for students, classes, exams and the staff member who acted."""
    if not rows:
        return []
    student_ids = {r.student_id for r in rows}
    class_ids = {r.from_class_id for r in rows if r.from_class_id} | {
        r.to_class_id for r in rows if r.to_class_id
    }
    exam_ids = {r.exam_id for r in rows if r.exam_id}
    user_ids = {r.promoted_by for r in rows if r.promoted_by}

    students = {}
    if student_ids:
        res = await db.execute(
            select(StudentProfile)
            .options(selectinload(StudentProfile.user))
            .where(StudentProfile.organization_id == org_id, StudentProfile.id.in_(student_ids))
        )
        for s in res.scalars().all():
            students[s.id] = s.user.full_name if s.user else None

    classes = {}
    if class_ids:
        res = await db.execute(
            select(SchoolClass).where(
                SchoolClass.organization_id == org_id, SchoolClass.id.in_(class_ids)
            )
        )
        for c in res.scalars().all():
            classes[c.id] = class_label(c)

    exams = {}
    if exam_ids:
        res = await db.execute(
            select(Exam).where(Exam.organization_id == org_id, Exam.id.in_(exam_ids))
        )
        for e in res.scalars().all():
            exams[e.id] = e.name

    people = {}
    if user_ids:
        res = await db.execute(
            select(User).where(User.organization_id == org_id, User.id.in_(user_ids))
        )
        for u in res.scalars().all():
            people[u.id] = u.full_name

    return [
        _promotion_row(
            r,
            student_name=students.get(r.student_id),
            from_name=classes.get(r.from_class_id),
            to_name=classes.get(r.to_class_id) or ("Graduated" if r.promotion_type == "rollover" and r.to_class_id is None else None),
            exam_title=exams.get(r.exam_id),
            promoter_name=people.get(r.promoted_by),
        )
        for r in rows
    ]


async def _last_promotion(db: AsyncSession, org_id: int, student_id: int) -> Optional[StudentPromotion]:
    res = await db.execute(
        select(StudentPromotion)
        .where(
            StudentPromotion.organization_id == org_id,
            StudentPromotion.student_id == student_id,
        )
        .order_by(StudentPromotion.promoted_at.desc(), StudentPromotion.id.desc())
        .limit(1)
    )
    return res.scalar_one_or_none()


# --------------------------------------------------------------------------- #
# Schemas
# --------------------------------------------------------------------------- #
class PromotionPreviewIn(BaseModel):
    from_class_id: int
    to_class_id: Optional[int] = None
    academic_year_id: Optional[int] = None
    exam_id: Optional[int] = None
    student_ids: Optional[List[int]] = None


class ClassPromotionIn(BaseModel):
    from_class_id: int
    to_class_id: int
    academic_year_id: Optional[int] = None
    exam_id: Optional[int] = None
    reason: Optional[str] = Field(None, max_length=255)
    remarks: Optional[str] = None
    renumber_rolls: bool = True
    student_ids: Optional[List[int]] = None


class SinglePromotionIn(BaseModel):
    to_class_id: int
    academic_year_id: Optional[int] = None
    exam_id: Optional[int] = None
    reason: Optional[str] = Field(None, max_length=255)
    remarks: Optional[str] = None
    # Moving a failed or debarred student up is a deliberate act: it must be forced
    # and it must carry a reason.
    force: bool = False


class TransferIn(BaseModel):
    to_class_id: int
    academic_year_id: Optional[int] = None
    reason: str = Field(..., min_length=3, max_length=255)
    remarks: Optional[str] = None


class RolloverPlanIn(BaseModel):
    from_academic_year_id: int
    to_academic_year_id: int


class RolloverMapping(BaseModel):
    from_class_id: int
    to_class_id: Optional[int] = None
    action: str = "promote"  # promote | graduate | skip


class RolloverIn(BaseModel):
    from_academic_year_id: int
    to_academic_year_id: int
    mappings: List[RolloverMapping]
    reason: Optional[str] = Field(None, max_length=255)
    remarks: Optional[str] = None
    renumber_rolls: bool = True
    set_current_year: bool = True


# --------------------------------------------------------------------------- #
# Reads
# --------------------------------------------------------------------------- #

# --------------------------------------------------------------------------- #
# Term results: who passed, who failed, who was debarred
# --------------------------------------------------------------------------- #
TERM_RESULTS = {"pass", "fail", "debarred"}


class TermResultIn(BaseModel):
    student_id: int
    academic_year: Optional[str] = None
    term_label: Optional[str] = None
    result: str
    reason: Optional[str] = None


@router.post("/term-results")
async def record_term_result(
    data: TermResultIn,
    user: User = Depends(require_permission("promotions.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Record one student's outcome for a term or year. Re-recording the same student
    and term replaces it, so a correction does not leave two answers behind."""
    if data.result not in TERM_RESULTS:
        raise HTTPException(status_code=422, detail=f"result must be one of {sorted(TERM_RESULTS)}")
    profile = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == data.student_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student not found")
    row = (
        await db.execute(
            select(StudentTermResult).where(
                StudentTermResult.student_id == data.student_id,
                StudentTermResult.organization_id == user.organization_id,
                StudentTermResult.academic_year == data.academic_year,
                StudentTermResult.term_label == data.term_label,
            )
        )
    ).scalar_one_or_none()
    if row is None:
        row = StudentTermResult(
            organization_id=user.organization_id,
            student_id=data.student_id,
            academic_year=data.academic_year,
            term_label=data.term_label,
        )
        db.add(row)
    row.result = data.result
    row.reason = data.reason
    row.recorded_by = user.id
    await db.commit()
    await db.refresh(row)
    return {
        "id": row.id,
        "student_id": row.student_id,
        "academic_year": row.academic_year,
        "term_label": row.term_label,
        "result": row.result,
        "reason": row.reason,
        "held_back": row.result in ("fail", "debarred"),
    }


@router.get("/term-results")
async def list_term_results(
    student_id: Optional[int] = None,
    academic_year: Optional[str] = None,
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    query = select(StudentTermResult).where(
        StudentTermResult.organization_id == user.organization_id
    )
    if student_id:
        query = query.where(StudentTermResult.student_id == student_id)
    if academic_year:
        query = query.where(StudentTermResult.academic_year == academic_year)
    rows = (
        await db.execute(query.order_by(StudentTermResult.created_at.desc()))
    ).scalars().all()
    return [
        {
            "id": r.id,
            "student_id": r.student_id,
            "academic_year": r.academic_year,
            "term_label": r.term_label,
            "result": r.result,
            "reason": r.reason,
            "held_back": r.result in ("fail", "debarred"),
            "created_at": r.created_at,
        }
        for r in rows
    ]


async def _year_name(db: AsyncSession, org_id: int, year_id: Optional[int]) -> Optional[str]:
    if not year_id:
        return None
    row = (
        await db.execute(
            select(AcademicYear).where(
                AcademicYear.id == year_id, AcademicYear.organization_id == org_id
            )
        )
    ).scalar_one_or_none()
    return row.name if row else None


async def _held_back_map(db: AsyncSession, org_id: int, student_ids: List[int], academic_year: Optional[str]):
    """student_id -> (result, reason) for everyone held back for this year. With no
    year given, the newest result on record decides."""
    if not student_ids:
        return {}
    query = select(StudentTermResult).where(
        StudentTermResult.organization_id == org_id,
        StudentTermResult.student_id.in_(student_ids),
        StudentTermResult.result.in_(("fail", "debarred")),
    )
    if academic_year:
        query = query.where(StudentTermResult.academic_year == academic_year)
    rows = (
        await db.execute(query.order_by(StudentTermResult.created_at.desc()))
    ).scalars().all()
    held = {}
    for r in rows:
        if r.student_id not in held:
            held[r.student_id] = (r.result, r.reason)
    return held

@router.get("")
async def list_promotions(
    student_id: Optional[int] = None,
    from_class_id: Optional[int] = None,
    to_class_id: Optional[int] = None,
    academic_year_id: Optional[int] = None,
    promotion_type: Optional[str] = None,
    batch_id: Optional[str] = None,
    limit: int = 200,
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    query = select(StudentPromotion).where(
        StudentPromotion.organization_id == user.organization_id
    )
    if student_id is not None:
        query = query.where(StudentPromotion.student_id == student_id)
    if from_class_id is not None:
        query = query.where(StudentPromotion.from_class_id == from_class_id)
    if to_class_id is not None:
        query = query.where(StudentPromotion.to_class_id == to_class_id)
    if academic_year_id is not None:
        query = query.where(
            (StudentPromotion.to_academic_year_id == academic_year_id)
            | (StudentPromotion.from_academic_year_id == academic_year_id)
        )
    if promotion_type:
        if promotion_type not in PROMOTION_TYPES:
            raise HTTPException(status_code=422, detail="Unknown promotion_type")
        query = query.where(StudentPromotion.promotion_type == promotion_type)
    if batch_id:
        query = query.where(StudentPromotion.batch_id == batch_id)

    query = query.order_by(
        StudentPromotion.promoted_at.desc(), StudentPromotion.id.desc()
    ).limit(max(1, min(limit, 500)))
    rows = list((await db.execute(query)).scalars().all())
    return await _enrich(db, user.organization_id, rows)


@router.get("/summary")
async def promotion_summary(
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    org_id = user.organization_id
    total = (
        await db.execute(
            select(func.count(StudentPromotion.id)).where(
                StudentPromotion.organization_id == org_id
            )
        )
    ).scalar() or 0
    by_type = (
        await db.execute(
            select(StudentPromotion.promotion_type, func.count(StudentPromotion.id))
            .where(StudentPromotion.organization_id == org_id)
            .group_by(StudentPromotion.promotion_type)
        )
    ).all()
    last = (
        await db.execute(
            select(StudentPromotion.promoted_at)
            .where(StudentPromotion.organization_id == org_id)
            .order_by(StudentPromotion.promoted_at.desc())
            .limit(1)
        )
    ).scalar_one_or_none()
    return {
        "total_promotions": int(total),
        "by_type": {row[0]: int(row[1]) for row in by_type},
        "last_promotion_at": last,
    }


@router.get("/batches")
async def list_batches(
    limit: int = 30,
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    """Whole-class and roll-over runs grouped by their batch id."""
    rows = list(
        (
            await db.execute(
                select(StudentPromotion)
                .where(
                    StudentPromotion.organization_id == user.organization_id,
                    StudentPromotion.batch_id.is_not(None),
                )
                .order_by(StudentPromotion.promoted_at.desc(), StudentPromotion.id.desc())
                .limit(1000)
            )
        )
        .scalars()
        .all()
    )
    enriched = await _enrich(db, user.organization_id, rows)
    grouped: dict = {}
    order: List[str] = []
    for row in enriched:
        key = row["batch_id"]
        if key not in grouped:
            grouped[key] = {
                "batch_id": key,
                "promotion_type": row["promotion_type"],
                "from_class_name": row["from_class_name"],
                "to_class_name": row["to_class_name"],
                "exam_title": row["exam_title"],
                "reason": row["reason"],
                "promoted_by_name": row["promoted_by_name"],
                "promoted_at": row["promoted_at"],
                "student_count": 0,
            }
            order.append(key)
        grouped[key]["student_count"] += 1
    return [grouped[k] for k in order[: max(1, min(limit, 100))]]


@router.get("/students")
async def list_candidates(
    class_id: Optional[int] = None,
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    """Students available to promote, with their current class and last move."""
    query = (
        select(StudentProfile)
        .options(selectinload(StudentProfile.user), selectinload(StudentProfile.school_class))
        .where(StudentProfile.organization_id == user.organization_id)
        .order_by(StudentProfile.class_id, StudentProfile.roll_number, StudentProfile.id)
    )
    if class_id is not None:
        await _get_class(db, user.organization_id, class_id)
        query = query.where(StudentProfile.class_id == class_id)

    students = list((await db.execute(query)).scalars().all())
    out = []
    for profile in students:
        last = await _last_promotion(db, user.organization_id, profile.id)
        row = _student_row(profile)
        row["last_promotion"] = (
            {
                "promotion_type": last.promotion_type,
                "to_class_id": last.to_class_id,
                "promoted_at": last.promoted_at,
                "reason": last.reason,
            }
            if last
            else None
        )
        out.append(row)
    return out


@router.get("/history/{student_id}")
async def student_history(
    student_id: int,
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    await _get_student(db, user.organization_id, student_id)
    rows = list(
        (
            await db.execute(
                select(StudentPromotion)
                .where(
                    StudentPromotion.organization_id == user.organization_id,
                    StudentPromotion.student_id == student_id,
                )
                .order_by(StudentPromotion.promoted_at.asc(), StudentPromotion.id.asc())
            )
        )
        .scalars()
        .all()
    )
    return await _enrich(db, user.organization_id, rows)


@router.post("/preview")
async def preview_promotion(
    data: PromotionPreviewIn,
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    org_id = user.organization_id
    from_class = await _get_class(db, org_id, data.from_class_id)
    to_class = (
        await _get_class(db, org_id, data.to_class_id) if data.to_class_id else None
    )
    await _get_exam(db, org_id, data.exam_id)
    target_year = await _get_year(db, org_id, data.academic_year_id)

    students = await _class_students(db, org_id, data.from_class_id)
    if data.student_ids:
        wanted = set(data.student_ids)
        students = [s for s in students if s.id in wanted]

    leaving_year = await _year_name(db, org_id, from_class.academic_year_id)
    held_back = await _held_back_map(db, org_id, [s.id for s in students], leaving_year)
    eligible, skipped, held_rows = [], [], []
    for profile in students:
        if (profile.status or "active") != "active":
            skipped.append({**_student_row(profile), "skip_reason": f"Student is {profile.status}"})
            continue
        if profile.id in held_back:
            result, why = held_back[profile.id]
            row = {
                **_student_row(profile),
                "skip_reason": f"{result.capitalize()} this term" + (f": {why}" if why else ""),
            }
            skipped.append(row)
            held_rows.append(row)
            continue
        eligible.append(_student_row(profile))

    seat_warning = None
    if to_class is not None:
        if to_class.id == from_class.id:
            raise HTTPException(status_code=400, detail="Pick a different target class")
        if to_class.capacity and len(eligible) > to_class.capacity:
            seat_warning = (
                f"{len(eligible)} students will move but {class_label(to_class)} has "
                f"{to_class.capacity} seats."
            )

    return {
        "from_class": {"id": from_class.id, "name": class_label(from_class),
                       "academic_year_id": from_class.academic_year_id},
        "to_class": (
            {"id": to_class.id, "name": class_label(to_class),
             "capacity": to_class.capacity, "academic_year_id": to_class.academic_year_id}
            if to_class else None
        ),
        "academic_year": target_year.name if target_year else None,
        "student_count": len(eligible),
        "students": eligible,
        "skipped": skipped,
        "held_back": held_rows,
        "held_back_count": len(held_rows),
        "seat_warning": seat_warning,
    }


# --------------------------------------------------------------------------- #
# Writes
# --------------------------------------------------------------------------- #
async def _apply_moves(
    db: AsyncSession,
    user: User,
    *,
    profiles: List[StudentProfile],
    from_class: Optional[SchoolClass],
    to_class: Optional[SchoolClass],
    promotion_type: str,
    exam: Optional[Exam],
    reason: Optional[str],
    remarks: Optional[str],
    batch_id: Optional[str],
    renumber_rolls: bool,
    to_year_id: Optional[int],
) -> List[StudentPromotion]:
    created: List[StudentPromotion] = []
    from_year_id = from_class.academic_year_id if from_class else None
    for position, profile in enumerate(profiles, start=1):
        roll_before = profile.roll_number
        roll_after = str(position) if renumber_rolls else roll_before
        record = StudentPromotion(
            organization_id=user.organization_id,
            student_id=profile.id,
            from_class_id=profile.class_id,
            to_class_id=to_class.id if to_class else None,
            from_academic_year_id=from_year_id,
            to_academic_year_id=(to_year_id or (to_class.academic_year_id if to_class else None)),
            exam_id=exam.id if exam else None,
            promotion_type=promotion_type,
            reason=reason,
            remarks=remarks,
            roll_number_before=roll_before,
            roll_number_after=roll_after,
            batch_id=batch_id,
            promoted_by=user.id,
        )
        db.add(record)
        created.append(record)

        if to_class is not None:
            profile.class_id = to_class.id
            if to_class.shift_id:
                profile.shift_id = to_class.shift_id
            if renumber_rolls:
                profile.roll_number = roll_after
        else:
            # Graduation from a roll-over: the student keeps their last class as
            # history but leaves the active roll.
            profile.status = "graduated"

    await db.commit()
    return created


@router.post("/class")
async def promote_class(
    data: ClassPromotionIn,
    request: Request,
    user: User = Depends(require_permission("promotions.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Promote every active student of a class into another class, in one run."""
    org_id = user.organization_id
    from_class = await _get_class(db, org_id, data.from_class_id)
    to_class = await _get_class(db, org_id, data.to_class_id)
    if from_class.id == to_class.id:
        raise HTTPException(status_code=400, detail="Pick a different target class")
    exam = await _get_exam(db, org_id, data.exam_id)
    year = await _get_year(db, org_id, data.academic_year_id)
    if year and to_class.academic_year_id and to_class.academic_year_id != year.id:
        raise HTTPException(
            status_code=400,
            detail="Target class belongs to a different academic year than the one selected",
        )

    students = await _class_students(db, org_id, data.from_class_id)
    if data.student_ids:
        wanted = set(data.student_ids)
        students = [s for s in students if s.id in wanted]
    students = [s for s in students if (s.status or "active") == "active"]
    if not students:
        raise HTTPException(status_code=400, detail="No active students in this class to promote")

    leaving_year = await _year_name(db, org_id, from_class.academic_year_id)
    held_back = await _held_back_map(db, org_id, [s.id for s in students], leaving_year)
    held_rows, moving = [], []
    for profile in students:
        if profile.id in held_back:
            result, why = held_back[profile.id]
            held_rows.append({
                **_student_row(profile),
                "result": result,
                "reason": why,
                "skip_reason": f"{result.capitalize()} this term" + (f": {why}" if why else ""),
            })
            continue
        moving.append(profile)
    if not moving:
        raise HTTPException(
            status_code=400,
            detail="Every student in this class is held back this term. Record a pass first, or move them one by one.",
        )
    students = moving

    batch_id = uuid.uuid4().hex
    created = await _apply_moves(
        db, user,
        profiles=students,
        from_class=from_class,
        to_class=to_class,
        promotion_type="class_promotion",
        exam=exam,
        reason=data.reason or (f"Promoted after {exam.title}" if exam else "Class promotion"),
        remarks=data.remarks,
        batch_id=batch_id,
        renumber_rolls=data.renumber_rolls,
        to_year_id=year.id if year else None,
    )
    await record_activity(
        db, org_id, user.id, "promotion.class",
        entity_type="school_class", entity_id=from_class.id,
        details={
            "batch_id": batch_id,
            "from_class": class_label(from_class),
            "to_class": class_label(to_class),
            "students": len(created),
            "exam_id": exam.id if exam else None,
        },
        ip_address=request.client.host if request.client else None,
    )
    rows = await _enrich(db, org_id, created)
    return {
        "batch_id": batch_id,
        "promotion_type": "class_promotion",
        "from_class": class_label(from_class),
        "to_class": class_label(to_class),
        "promoted_count": len(created),
        "held_back_count": len(held_rows),
        "held_back": held_rows,
        "promotions": rows,
    }


async def _single_move(
    db: AsyncSession,
    user: User,
    request: Request,
    *,
    student_id: int,
    to_class_id: int,
    academic_year_id: Optional[int],
    exam_id: Optional[int],
    reason: Optional[str],
    remarks: Optional[str],
    promotion_type: str,
) -> dict:
    org_id = user.organization_id
    profile = await _get_student(db, org_id, student_id)
    to_class = await _get_class(db, org_id, to_class_id)
    exam = await _get_exam(db, org_id, exam_id)
    year = await _get_year(db, org_id, academic_year_id)
    if profile.class_id == to_class.id:
        raise HTTPException(status_code=400, detail="Student is already in that class")

    from_class = None
    if profile.class_id:
        from_class = (
            await db.execute(
                select(SchoolClass).where(
                    SchoolClass.id == profile.class_id,
                    SchoolClass.organization_id == org_id,
                )
            )
        ).scalar_one_or_none()

    created = await _apply_moves(
        db, user,
        profiles=[profile],
        from_class=from_class,
        to_class=to_class,
        promotion_type=promotion_type,
        exam=exam,
        reason=reason,
        remarks=remarks,
        batch_id=None,
        renumber_rolls=False,
        to_year_id=year.id if year else None,
    )
    await record_activity(
        db, org_id, user.id, f"promotion.{promotion_type}",
        entity_type="student_profile", entity_id=profile.id,
        details={
            "from_class": class_label(from_class),
            "to_class": class_label(to_class),
            "exam_id": exam.id if exam else None,
            "reason": reason,
        },
        ip_address=request.client.host if request.client else None,
    )
    rows = await _enrich(db, org_id, created)
    return rows[0]


@router.post("/student/{student_id}")
async def promote_student(
    student_id: int,
    data: SinglePromotionIn,
    request: Request,
    user: User = Depends(require_permission("promotions.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Promote one student on their own. A student who failed or was debarred is
    refused unless the operator forces it, so nobody is moved up silently."""
    held = await _held_back_map(db, user.organization_id, [student_id], None)
    if student_id in held:
        result, why = held[student_id]
        if not bool(getattr(data, "force", False)):
            raise HTTPException(
                status_code=409,
                detail=f"This student is {result} this term"
                + (f" ({why})" if why else "")
                + ". Record a pass first, or force the promotion with a reason.",
            )
    return await _single_move(
        db, user, request,
        student_id=student_id,
        to_class_id=data.to_class_id,
        academic_year_id=data.academic_year_id,
        exam_id=data.exam_id,
        reason=data.reason or "Single student promotion",
        remarks=data.remarks,
        promotion_type="single_promotion",
    )


@router.post("/transfer/{student_id}")
async def transfer_student(
    student_id: int,
    data: TransferIn,
    request: Request,
    user: User = Depends(require_permission("promotions.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Move one student straight to any class (a jump, not the next one)."""
    return await _single_move(
        db, user, request,
        student_id=student_id,
        to_class_id=data.to_class_id,
        academic_year_id=data.academic_year_id,
        exam_id=None,
        reason=data.reason,
        remarks=data.remarks,
        promotion_type="transfer",
    )


# --------------------------------------------------------------------------- #
# Academic-year roll-over
# --------------------------------------------------------------------------- #
@router.post("/rollover/plan")
async def rollover_plan(
    data: RolloverPlanIn,
    user: User = Depends(require_permission("promotions.view")),
    db: AsyncSession = Depends(get_db),
):
    """Propose where every class of the old year lands in the new year."""
    org_id = user.organization_id
    from_year = await _get_year(db, org_id, data.from_academic_year_id)
    to_year = await _get_year(db, org_id, data.to_academic_year_id)
    if from_year.id == to_year.id:
        raise HTTPException(status_code=400, detail="Pick two different academic years")

    from_classes = list(
        (
            await db.execute(
                select(SchoolClass)
                .where(SchoolClass.organization_id == org_id,
                       or_(SchoolClass.academic_year_id == from_year.id,
                           SchoolClass.academic_year_id.is_(None)))
                .order_by(SchoolClass.name, SchoolClass.section)
            )
        )
        .scalars()
        .all()
    )
    to_classes = list(
        (
            await db.execute(
                select(SchoolClass)
                .where(SchoolClass.organization_id == org_id,
                       SchoolClass.academic_year_id == to_year.id)
                .order_by(SchoolClass.name, SchoolClass.section)
            )
        )
        .scalars()
        .all()
    )
    by_name = {(c.name.strip().lower(), (c.section or "").strip().lower()): c for c in to_classes}
    highest = max([g for g in (grade_number(c.name) for c in from_classes) if g is not None], default=None)

    rows = []
    for cls in from_classes:
        students = await _class_students(db, org_id, cls.id)
        active = [s for s in students if (s.status or "active") == "active"]
        grade = grade_number(cls.name)
        target = by_name.get((next_class_name(cls.name).strip().lower(), (cls.section or "").strip().lower()))
        if grade is not None and highest is not None and grade == highest:
            rows.append({
                "from_class_id": cls.id,
                "from_class_name": class_label(cls),
                "to_class_id": None,
                "to_class_name": None,
                "student_count": len(active),
                "action": "graduate",
                "suggested_name": None,
            })
        elif target is not None:
            rows.append({
                "from_class_id": cls.id,
                "from_class_name": class_label(cls),
                "to_class_id": target.id,
                "to_class_name": class_label(target),
                "student_count": len(active),
                "action": "promote",
                "suggested_name": None,
            })
        else:
            rows.append({
                "from_class_id": cls.id,
                "from_class_name": class_label(cls),
                "to_class_id": None,
                "to_class_name": None,
                "student_count": len(active),
                "action": "unmapped",
                "suggested_name": f"{next_class_name(cls.name)} - {cls.section}",
            })

    return {
        "from_academic_year": {"id": from_year.id, "name": from_year.name},
        "to_academic_year": {"id": to_year.id, "name": to_year.name},
        "rows": rows,
        "unmapped_count": sum(1 for r in rows if r["action"] == "unmapped"),
        "message": (
            None
            if rows
            else f"No classes are set up for {from_year.name}. Add the classes for that year first, "
                 "or pick another year."
        ),
    }


@router.post("/rollover")
async def rollover(
    data: RolloverIn,
    request: Request,
    user: User = Depends(require_permission("promotions.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Apply a roll-over: promote or graduate every class of the old year."""
    org_id = user.organization_id
    from_year = await _get_year(db, org_id, data.from_academic_year_id)
    to_year = await _get_year(db, org_id, data.to_academic_year_id)
    if from_year.id == to_year.id:
        raise HTTPException(status_code=400, detail="Pick two different academic years")
    if not data.mappings:
        raise HTTPException(status_code=400, detail="No class mappings supplied")

    batch_id = uuid.uuid4().hex
    promoted = 0
    graduated = 0
    created_rows: List[StudentPromotion] = []

    for mapping in data.mappings:
        if mapping.action not in {"promote", "graduate", "skip"}:
            raise HTTPException(status_code=422, detail="action must be promote, graduate or skip")
        if mapping.action == "skip":
            continue
        from_class = await _get_class(db, org_id, mapping.from_class_id)
        if from_class.academic_year_id and from_class.academic_year_id != from_year.id:
            raise HTTPException(
                status_code=400,
                detail=f"{class_label(from_class)} does not belong to {from_year.name}",
            )
        students = [
            s for s in await _class_students(db, org_id, from_class.id)
            if (s.status or "active") == "active"
        ]
        if mapping.action == "graduate":
            created = await _apply_moves(
                db, user,
                profiles=students,
                from_class=from_class,
                to_class=None,
                promotion_type="rollover",
                exam=None,
                reason=data.reason or f"Academic year roll-over to {to_year.name}",
                remarks=data.remarks or "Graduated at the end of the academic year",
                batch_id=batch_id,
                renumber_rolls=False,
                to_year_id=to_year.id,
            )
            graduated += len(created)
            created_rows.extend(created)
            continue

        if not mapping.to_class_id:
            raise HTTPException(
                status_code=400,
                detail=f"No target class for {class_label(from_class)}",
            )
        to_class = await _get_class(db, org_id, mapping.to_class_id)
        if to_class.academic_year_id and to_class.academic_year_id != to_year.id:
            raise HTTPException(
                status_code=400,
                detail=f"{class_label(to_class)} is not in {to_year.name}",
            )
        created = await _apply_moves(
            db, user,
            profiles=students,
            from_class=from_class,
            to_class=to_class,
            promotion_type="rollover",
            exam=None,
            reason=data.reason or f"Academic year roll-over to {to_year.name}",
            remarks=data.remarks,
            batch_id=batch_id,
            renumber_rolls=data.renumber_rolls,
            to_year_id=to_year.id,
        )
        promoted += len(created)
        created_rows.extend(created)

    if data.set_current_year:
        for year in (
            await db.execute(
                select(AcademicYear).where(AcademicYear.organization_id == org_id)
            )
        ).scalars().all():
            year.is_current = year.id == to_year.id
        await db.commit()

    await record_activity(
        db, org_id, user.id, "promotion.rollover",
        entity_type="academic_year", entity_id=from_year.id,
        details={
            "batch_id": batch_id,
            "from_year": from_year.name,
            "to_year": to_year.name,
            "promoted": promoted,
            "graduated": graduated,
        },
        ip_address=request.client.host if request.client else None,
    )
    return {
        "batch_id": batch_id,
        "from_academic_year": from_year.name,
        "to_academic_year": to_year.name,
        "promoted_count": promoted,
        "graduated_count": graduated,
        "current_year_set_to": to_year.name if data.set_current_year else None,
        "promotions": await _enrich(db, org_id, created_rows),
    }
