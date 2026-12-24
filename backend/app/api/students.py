from datetime import date
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import func, or_, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, is_own_records_only, own_student_ids, require_permission
from app.core.db import get_db
from app.core.security import get_password_hash
from app.models import (
    ActivityLog, BookIssue, ExamSchedule, FeeInvoice, IssuedCertificate,
    LeaveRequest, Role, SchoolClass, Shift, StudentAttendance, StudentGrade,
    StudentProfile, User,
)
from app.schemas.schemas import StudentCreate, StudentEnroll, StudentOut, StudentUpdate

router = APIRouter(prefix="/students", tags=["Students & Admissions"])


async def _check_class_and_shift(db: AsyncSession, org_id: int, class_id: Optional[int], shift_id: Optional[int]):
    """The class and shift a student points at must belong to the same institution."""
    if class_id is not None:
        found = await db.execute(
            select(SchoolClass.id).where(SchoolClass.id == class_id, SchoolClass.organization_id == org_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=400, detail="Class not found")
    if shift_id is not None:
        found = await db.execute(select(Shift.id).where(Shift.id == shift_id, Shift.organization_id == org_id))
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=400, detail="Shift not found")


async def _resolve_or_create_parent_user(
    db: AsyncSession,
    *,
    org_id: int,
    campus_id: Optional[int],
    parent_email: Optional[str],
    parent_name: Optional[str],
    parent_phone: Optional[str],
    parent_password: Optional[str],
    fallback_password: Optional[str] = None,
) -> Optional[int]:
    """Find or create a parent User in the same institution so parents can log in and see all their children."""
    clean_email = (parent_email or "").strip().lower()
    if not clean_email:
        return None
    existing = (
        await db.execute(
            select(User).where(User.organization_id == org_id, func.lower(User.email) == clean_email)
        )
    ).scalar_one_or_none()
    if existing:
        return existing.id

    parent_role = (
        await db.execute(select(Role).where(Role.organization_id == org_id, Role.key == "parent"))
    ).scalar_one_or_none()
    if not parent_role:
        return None

    raw_pass = (parent_password or fallback_password or "").strip()
    if len(raw_pass) < 6:
        raw_pass = "Welcome@123"

    parent_user = User(
        organization_id=org_id,
        campus_id=campus_id,
        role_id=parent_role.id,
        email=clean_email,
        hashed_password=get_password_hash(raw_pass),
        full_name=(parent_name or "Parent / Guardian").strip(),
        phone=parent_phone,
        user_type="parent",
        is_active=True,
    )
    db.add(parent_user)
    await db.flush()
    return parent_user.id


@router.get("", response_model=List[StudentOut])
async def list_students(
    class_id: Optional[int] = None,
    shift_id: Optional[int] = None,
    search: Optional[str] = None,
    include_archived: bool = False,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(StudentProfile)
        .options(
            selectinload(StudentProfile.user),
            selectinload(StudentProfile.school_class),
            selectinload(StudentProfile.shift),
        )
        .where(StudentProfile.organization_id == user.organization_id)
    )
    # Staff with student access see the directory. Everyone else sees only their own record(s).
    if is_own_records_only(user) or not has_any_permission(user, "students.view", "students.manage"):
        own = await own_student_ids(db, user)
        if not own:
            return []
        query = query.where(StudentProfile.id.in_(own))
    if class_id:
        query = query.where(StudentProfile.class_id == class_id)
    if shift_id:
        query = query.where(StudentProfile.shift_id == shift_id)
    if not include_archived:
        # An archived student is off the active list, but their records stay.
        query = query.where(
            (StudentProfile.status.is_(None)) | (StudentProfile.status != "archived")
        )

    res = await db.execute(query.order_by(StudentProfile.roll_number, StudentProfile.id))
    profiles = res.scalars().all()

    output = []
    for p in profiles:
        u = p.user
        if search and search.lower() not in (u.full_name.lower() + (p.roll_number or "").lower()):
            continue
        c_name = f"{p.school_class.name} - {p.school_class.section}" if p.school_class else None
        output.append({
            "id": p.id,
            "user_id": p.user_id,
            "full_name": u.full_name,
            "email": u.email,
            "class_id": p.class_id,
            "class_name": c_name,
            "shift_id": p.shift_id,
            "shift_name": p.shift.name if p.shift else None,
            "roll_number": p.roll_number,
            "admission_number": p.admission_number,
            "dob": p.dob,
            "gender": p.gender,
            "blood_group": p.blood_group,
            "phone": p.emergency_contact,
            "parent_name": p.parent_name,
            "parent_phone": p.parent_phone,
            "parent_email": p.parent_email,
            "parent_user_id": p.parent_user_id,
            "status": p.status,
            "is_class_leader": bool(p.is_class_leader),
        })
    return output


@router.post("", response_model=StudentOut)
async def admit_student(
    data: StudentCreate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    # Verify student role
    role_res = await db.execute(
        select(Role).where(Role.organization_id == user.organization_id, Role.key == "student")
    )
    student_role = role_res.scalar_one_or_none()
    if not student_role:
        raise HTTPException(status_code=400, detail="Student role not configured in institution")

    # Check unique user email
    existing = await db.execute(
        select(User).where(User.organization_id == user.organization_id, User.email == data.email.lower().strip())
    )
    if existing.scalar_one_or_none():
        raise HTTPException(status_code=400, detail="Email already registered in this institution")

    if data.dob is not None and data.dob > date.today():
        raise HTTPException(status_code=422, detail="Date of birth cannot be in the future")
    if data.gender is not None and data.gender not in ("male", "female", "other"):
        raise HTTPException(status_code=422, detail="gender must be male, female or other")
    await _check_class_and_shift(db, user.organization_id, data.class_id, data.shift_id)

    # If class has a shift and shift_id wasn't passed, inherit from class
    resolved_shift_id = data.shift_id
    if not resolved_shift_id and data.class_id:
        c_obj = (await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id))).scalar_one_or_none()
        if c_obj and c_obj.shift_id:
            resolved_shift_id = c_obj.shift_id

    # Create User
    new_user = User(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        role_id=student_role.id,
        email=data.email.lower().strip(),
        hashed_password=get_password_hash(data.password),
        full_name=data.full_name,
        phone=data.phone,
        user_type="student",
        is_active=True,
    )
    db.add(new_user)
    await db.flush()

    # Create or link Parent User (supports multiple children per parent login)
    parent_user_id = await _resolve_or_create_parent_user(
        db,
        org_id=user.organization_id,
        campus_id=user.campus_id,
        parent_email=data.parent_email,
        parent_name=data.parent_name,
        parent_phone=data.parent_phone,
        parent_password=data.parent_password,
        fallback_password=data.password,
    )

    # Create Student Profile
    profile = StudentProfile(
        user_id=new_user.id,
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        class_id=data.class_id,
        shift_id=resolved_shift_id,
        roll_number=data.roll_number,
        admission_number=data.admission_number or f"ADM-{new_user.id:04d}",
        dob=data.dob,
        gender=data.gender or "other",
        blood_group=data.blood_group,
        emergency_contact=data.phone,
        parent_user_id=parent_user_id,
        parent_name=data.parent_name,
        parent_phone=data.parent_phone,
        parent_email=data.parent_email,
        address=data.address,
        status="active" if data.class_id is not None else "registered",
    )
    db.add(profile)
    await db.commit()
    await db.refresh(profile)

    # Class & Shift names
    c_name = None
    if data.class_id is not None:
        c_res = await db.execute(select(SchoolClass).where(SchoolClass.id == data.class_id))
        c_obj = c_res.scalar_one_or_none()
        c_name = f"{c_obj.name} - {c_obj.section}" if c_obj else None

    shift_name = None
    if resolved_shift_id:
        s_res = await db.execute(select(Shift).where(Shift.id == resolved_shift_id))
        s_obj = s_res.scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    return {
        "id": profile.id,
        "user_id": new_user.id,
        "full_name": new_user.full_name,
        "email": new_user.email,
        "class_id": profile.class_id,
        "class_name": c_name,
        "shift_id": profile.shift_id,
        "shift_name": shift_name,
        "roll_number": profile.roll_number,
        "admission_number": profile.admission_number,
        "dob": profile.dob,
        "gender": profile.gender,
        "blood_group": profile.blood_group,
        "address": profile.address,
        "phone": profile.emergency_contact,
        "parent_name": profile.parent_name,
        "parent_phone": profile.parent_phone,
        "parent_email": profile.parent_email,
        "parent_user_id": profile.parent_user_id,
        "status": profile.status,
    }


@router.put("/{profile_id}", response_model=StudentOut)
async def update_student(
    profile_id: int,
    data: StudentUpdate,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(StudentProfile)
        .options(selectinload(StudentProfile.user), selectinload(StudentProfile.school_class), selectinload(StudentProfile.shift))
        .where(StudentProfile.id == profile_id, StudentProfile.organization_id == user.organization_id)
    )
    profile = (await db.execute(query)).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student record not found")

    await _check_class_and_shift(db, user.organization_id, data.class_id, data.shift_id)

    if data.full_name:
        profile.user.full_name = data.full_name
    if data.dob is not None:
        if data.dob > date.today():
            raise HTTPException(status_code=422, detail="Date of birth cannot be in the future")
        profile.dob = data.dob
    if data.gender is not None:
        if data.gender not in ("male", "female", "other"):
            raise HTTPException(status_code=422, detail="gender must be male, female or other")
        profile.gender = data.gender
    if data.blood_group is not None:
        profile.blood_group = data.blood_group
    if data.address is not None:
        profile.address = data.address
    if data.class_id is not None:
        profile.class_id = data.class_id
    if data.shift_id is not None:
        profile.shift_id = data.shift_id
    if data.roll_number is not None:
        profile.roll_number = data.roll_number
    if data.phone is not None:
        profile.emergency_contact = data.phone
    if data.parent_name is not None:
        profile.parent_name = data.parent_name
    if data.parent_phone is not None:
        profile.parent_phone = data.parent_phone
    if data.parent_email is not None:
        profile.parent_email = data.parent_email
        linked_parent_id = await _resolve_or_create_parent_user(
            db,
            org_id=user.organization_id,
            campus_id=user.campus_id,
            parent_email=data.parent_email,
            parent_name=data.parent_name or profile.parent_name,
            parent_phone=data.parent_phone or profile.parent_phone,
            parent_password=data.parent_password,
        )
        if linked_parent_id is not None:
            profile.parent_user_id = linked_parent_id
    if data.status is not None:
        profile.status = data.status

    await db.commit()
    await db.refresh(profile)

    c_name = f"{profile.school_class.name} - {profile.school_class.section}" if profile.school_class else None
    return {
        "id": profile.id,
        "user_id": profile.user_id,
        "full_name": profile.user.full_name,
        "email": profile.user.email,
        "class_id": profile.class_id,
        "class_name": c_name,
        "shift_id": profile.shift_id,
        "shift_name": profile.shift.name if profile.shift else None,
        "roll_number": profile.roll_number,
        "admission_number": profile.admission_number,
        "dob": profile.dob,
        "gender": profile.gender,
        "blood_group": profile.blood_group,
        "address": profile.address,
        "phone": profile.emergency_contact,
        "parent_name": profile.parent_name,
        "parent_phone": profile.parent_phone,
        "parent_email": profile.parent_email,
        "parent_user_id": profile.parent_user_id,
        "status": profile.status,
    }


@router.post("/{profile_id}/enroll", response_model=StudentOut)
async def enroll_student(
    profile_id: int,
    data: StudentEnroll,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Enroll an already-added student into a class/section and activate their profile."""
    query = (
        select(StudentProfile)
        .options(selectinload(StudentProfile.user))
        .where(StudentProfile.id == profile_id, StudentProfile.organization_id == user.organization_id)
    )
    profile = (await db.execute(query)).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student record not found")

    await _check_class_and_shift(db, user.organization_id, data.class_id, data.shift_id)

    c_obj = (
        await db.execute(
            select(SchoolClass).where(SchoolClass.id == data.class_id, SchoolClass.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    resolved_shift_id = data.shift_id or (c_obj.shift_id if c_obj else None)

    profile.class_id = data.class_id
    profile.shift_id = resolved_shift_id
    if data.roll_number is not None and data.roll_number.strip():
        profile.roll_number = data.roll_number.strip()
    if data.admission_number is not None and data.admission_number.strip():
        profile.admission_number = data.admission_number.strip()
    profile.status = "active"

    await db.commit()
    await db.refresh(profile)

    shift_name = None
    if resolved_shift_id:
        s_obj = (await db.execute(select(Shift).where(Shift.id == resolved_shift_id))).scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    c_name = f"{c_obj.name} - {c_obj.section}" if c_obj else None
    return {
        "id": profile.id,
        "user_id": profile.user_id,
        "full_name": profile.user.full_name,
        "email": profile.user.email,
        "class_id": profile.class_id,
        "class_name": c_name,
        "shift_id": profile.shift_id,
        "shift_name": shift_name,
        "roll_number": profile.roll_number,
        "admission_number": profile.admission_number,
        "dob": profile.dob,
        "gender": profile.gender,
        "blood_group": profile.blood_group,
        "address": profile.address,
        "phone": profile.emergency_contact,
        "parent_name": profile.parent_name,
        "parent_phone": profile.parent_phone,
        "status": profile.status,
    }


@router.get("/{profile_id}/overview")
async def student_overview(
    profile_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """360-degree student history: profile, parent contact, attendance, exams taken & missed, fees, leaves, certificates, activity."""
    if is_own_records_only(user) or not has_any_permission(user, "students.view", "students.manage"):
        own = await own_student_ids(db, user)
        if profile_id not in own:
            raise HTTPException(status_code=403, detail="Not permitted to view this student's overview")

    res = await db.execute(
        select(StudentProfile)
        .options(
            selectinload(StudentProfile.user),
            selectinload(StudentProfile.school_class),
            selectinload(StudentProfile.shift),
        )
        .where(StudentProfile.id == profile_id, StudentProfile.organization_id == user.organization_id)
    )
    p = res.scalar_one_or_none()
    if not p:
        raise HTTPException(status_code=404, detail="Student record not found")

    c_name = f"{p.school_class.name} - {p.school_class.section}" if p.school_class else None
    student_info = {
        "id": p.id,
        "user_id": p.user_id,
        "full_name": p.user.full_name if p.user else "Student",
        "email": p.user.email if p.user else None,
        "phone": p.emergency_contact or (p.user.phone if p.user else None),
        "class_id": p.class_id,
        "class_name": c_name,
        "shift_id": p.shift_id,
        "shift_name": p.shift.name if p.shift else None,
        "roll_number": p.roll_number,
        "admission_number": p.admission_number,
        "admission_date": p.admission_date.isoformat() if p.admission_date else None,
        "dob": p.dob.isoformat() if p.dob else None,
        "gender": p.gender,
        "blood_group": p.blood_group,
        "address": p.address,
        "medical_notes": p.medical_notes,
        "parent_name": p.parent_name,
        "parent_phone": p.parent_phone,
        "parent_email": p.parent_email,
        "status": p.status,
    }

    # Attendance
    att_res = await db.execute(
        select(StudentAttendance)
        .where(StudentAttendance.student_id == p.id, StudentAttendance.organization_id == user.organization_id)
        .order_by(StudentAttendance.date.desc())
    )
    att_rows = att_res.scalars().all()
    counts = {"present": 0, "absent": 0, "late": 0, "excused": 0}
    att_history = []
    for a in att_rows:
        st = (a.status or "present").lower()
        counts[st] = counts.get(st, 0) + 1
        if len(att_history) < 30:
            att_history.append({
                "date": a.date.isoformat() if a.date else None,
                "status": st,
                "remarks": a.remarks,
            })
    total_days = len(att_rows)
    att_rate = round(((counts["present"] + counts["late"]) / total_days) * 100, 1) if total_days else 0.0

    # Exams taken & exams missed
    grades_res = await db.execute(
        select(StudentGrade)
        .options(
            selectinload(StudentGrade.exam_schedule).selectinload(ExamSchedule.exam),
            selectinload(StudentGrade.exam_schedule).selectinload(ExamSchedule.subject),
        )
        .where(StudentGrade.student_id == p.id)
        .order_by(StudentGrade.created_at.desc())
    )
    taken_schedule_ids = set()
    exams_taken = []
    for g in grades_res.scalars().all():
        sc = g.exam_schedule
        if sc:
            taken_schedule_ids.add(sc.id)
        exams_taken.append({
            "id": g.id,
            "exam_schedule_id": g.exam_schedule_id,
            "exam_name": sc.exam.name if sc and sc.exam else "Exam",
            "subject_name": sc.subject.name if sc and sc.subject else "Subject",
            "exam_date": sc.exam_date.isoformat() if sc and sc.exam_date else None,
            "marks_obtained": float(g.marks_obtained),
            "max_marks": float(sc.max_marks) if sc else 100.0,
            "passing_marks": float(sc.passing_marks) if sc else 35.0,
            "grade_letter": g.grade_letter,
            "remarks": g.remarks,
        })

    exams_missed = []
    if p.class_id is not None:
        today = date.today()
        class_scheds = await db.execute(
            select(ExamSchedule)
            .options(selectinload(ExamSchedule.exam), selectinload(ExamSchedule.subject))
            .where(ExamSchedule.class_id == p.class_id, ExamSchedule.exam_date <= today)
            .order_by(ExamSchedule.exam_date.desc())
        )
        for sc in class_scheds.scalars().all():
            if sc.id not in taken_schedule_ids:
                exams_missed.append({
                    "schedule_id": sc.id,
                    "exam_name": sc.exam.name if sc.exam else "Exam",
                    "subject_name": sc.subject.name if sc.subject else "Subject",
                    "exam_date": sc.exam_date.isoformat() if sc.exam_date else None,
                    "start_time": sc.start_time,
                    "end_time": sc.end_time,
                    "max_marks": float(sc.max_marks),
                })

    # Fees
    inv_res = await db.execute(
        select(FeeInvoice)
        .where(FeeInvoice.student_id == p.id, FeeInvoice.organization_id == user.organization_id)
        .order_by(FeeInvoice.due_date.desc())
    )
    invoices = []
    total_inv = 0.0
    total_paid = 0.0
    for inv in inv_res.scalars().all():
        t_amt = float(inv.total_amount or 0.0)
        p_amt = float(inv.paid_amount or 0.0)
        total_inv += t_amt
        total_paid += p_amt
        invoices.append({
            "id": inv.id,
            "invoice_number": inv.invoice_number,
            "title": inv.title,
            "total_amount": t_amt,
            "paid_amount": p_amt,
            "due_date": inv.due_date.isoformat() if inv.due_date else None,
            "status": inv.status,
        })

    # Leaves
    leave_res = await db.execute(
        select(LeaveRequest)
        .where(
            LeaveRequest.organization_id == user.organization_id,
            or_(LeaveRequest.student_id == p.id, LeaveRequest.applicant_user_id == p.user_id),
        )
        .order_by(LeaveRequest.created_at.desc())
        .limit(20)
    )
    leaves = [
        {
            "id": lv.id,
            "leave_type": lv.leave_type,
            "start_date": lv.start_date.isoformat() if lv.start_date else None,
            "end_date": lv.end_date.isoformat() if lv.end_date else None,
            "total_days": lv.total_days,
            "reason": lv.reason,
            "status": lv.status,
        }
        for lv in leave_res.scalars().all()
    ]

    # Certificates
    cert_res = await db.execute(
        select(IssuedCertificate)
        .where(
            IssuedCertificate.organization_id == user.organization_id,
            or_(IssuedCertificate.student_id == p.id, IssuedCertificate.recipient_user_id == p.user_id),
        )
        .order_by(IssuedCertificate.created_at.desc())
        .limit(20)
    )
    certificates = [
        {
            "id": ct.id,
            "certificate_type": ct.certificate_type,
            "certificate_number": ct.certificate_number,
            "title": ct.title,
            "issued_date": ct.issued_date.isoformat() if ct.issued_date else None,
            "status": ct.status,
        }
        for ct in cert_res.scalars().all()
    ]

    # Library books
    lib_res = await db.execute(
        select(BookIssue)
        .options(selectinload(BookIssue.book))
        .where(BookIssue.user_id == p.user_id, BookIssue.organization_id == user.organization_id)
        .order_by(BookIssue.issue_date.desc())
        .limit(15)
    )
    library_issues = [
        {
            "id": bi.id,
            "book_title": bi.book.title if bi.book else "Book",
            "issue_date": bi.issue_date.isoformat() if bi.issue_date else None,
            "due_date": bi.due_date.isoformat() if bi.due_date else None,
            "return_date": bi.return_date.isoformat() if bi.return_date else None,
            "status": bi.status,
        }
        for bi in lib_res.scalars().all()
    ]

    # Activity logs
    act_res = await db.execute(
        select(ActivityLog)
        .where(
            ActivityLog.organization_id == user.organization_id,
            or_(
                ActivityLog.user_id == p.user_id,
                (ActivityLog.entity_type == "student") & (ActivityLog.entity_id == p.id),
            ),
        )
        .order_by(ActivityLog.created_at.desc())
        .limit(25)
    )
    activity = [
        {
            "id": ac.id,
            "action": ac.action,
            "entity_type": ac.entity_type,
            "details": ac.details,
            "created_at": ac.created_at.isoformat() if ac.created_at else None,
        }
        for ac in act_res.scalars().all()
    ]

    return {
        "student": student_info,
        "attendance": {
            "total_days": total_days,
            "present": counts["present"],
            "absent": counts["absent"],
            "late": counts["late"],
            "excused": counts["excused"],
            "rate_percent": att_rate,
            "history": att_history,
        },
        "exams_taken": exams_taken,
        "exams_missed": exams_missed,
        "fees": {
            "total_invoiced": round(total_inv, 2),
            "total_paid": round(total_paid, 2),
            "balance_due": round(max(0.0, total_inv - total_paid), 2),
            "invoices": invoices,
        },
        "leaves": leaves,
        "certificates": certificates,
        "library_issues": library_issues,
        "activity": activity,
    }


@router.post("/bulk-import")
async def bulk_import_students(
    payload: dict,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Bulk import students from CSV text or JSON rows, auto-linking parent logins and matching classes."""
    import csv
    import io

    rows = payload.get("rows")
    if not isinstance(rows, list):
        csv_text = (payload.get("csv_text") or "").strip()
        if not csv_text:
            raise HTTPException(status_code=422, detail="Provide 'rows' list or 'csv_text'")
        reader = csv.DictReader(io.StringIO(csv_text))
        rows = [dict(r) for r in reader]

    student_role = (
        await db.execute(select(Role).where(Role.organization_id == user.organization_id, Role.key == "student"))
    ).scalar_one_or_none()
    if not student_role:
        raise HTTPException(status_code=400, detail="Student role not configured")

    classes_list = (
        await db.execute(select(SchoolClass).where(SchoolClass.organization_id == user.organization_id))
    ).scalars().all()
    class_lookup = {f"{c.name} - {c.section}".strip().lower(): c for c in classes_list}
    class_name_only = {c.name.strip().lower(): c for c in classes_list}

    imported = 0
    skipped = 0
    errors: List[str] = []

    for idx, row in enumerate(rows, start=1):
        full_name = (row.get("full_name") or "").strip()
        email = (row.get("email") or "").strip().lower()
        password = row.get("password") or ""
        if not isinstance(password, str) or not password.strip() or not 8 <= len(password) <= 128:
            skipped += 1
            errors.append(f"Row {idx}: provide an explicit 8–128 character password")
            continue
        dob_raw = (row.get("dob") or "").strip()
        try:
            dob = date.fromisoformat(dob_raw) if dob_raw else None
            if dob is not None and (dob.isoformat() != dob_raw or dob > date.today()):
                raise ValueError("invalid date of birth")
        except ValueError:
            skipped += 1
            errors.append(f"Row {idx}: invalid date of birth; use YYYY-MM-DD")
            continue
        gender = (row.get("gender") or "other").strip().lower() or "other"
        if gender not in ("male", "female", "other"):
            skipped += 1
            errors.append(f"Row {idx}: gender must be male, female or other")
            continue
        blood_group = (row.get("blood_group") or "").strip().upper() or None
        if blood_group is not None and blood_group not in ("A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"):
            skipped += 1
            errors.append(f"Row {idx}: invalid blood group")
            continue
        address = (row.get("address") or "").strip() or None
        if not full_name or not email:
            skipped += 1
            errors.append(f"Row {idx}: missing full_name or email")
            continue

        dup = (
            await db.execute(
                select(User.id).where(User.organization_id == user.organization_id, func.lower(User.email) == email)
            )
        ).scalar_one_or_none()
        if dup:
            skipped += 1
            errors.append(f"Row {idx}: duplicate email {email}")
            continue

        cls_key = (row.get("class_name") or "").strip().lower()
        matched_cls = class_lookup.get(cls_key) or class_name_only.get(cls_key)

        new_user = User(
            organization_id=user.organization_id,
            campus_id=user.campus_id,
            role_id=student_role.id,
            email=email,
            hashed_password=get_password_hash(password),
            full_name=full_name,
            phone=(row.get("phone") or "").strip() or None,
            user_type="student",
            is_active=True,
        )
        db.add(new_user)
        await db.flush()

        p_email = (row.get("parent_email") or "").strip() or None
        p_name = (row.get("parent_name") or "").strip() or None
        p_phone = (row.get("parent_phone") or "").strip() or None
        parent_uid = await _resolve_or_create_parent_user(
            db,
            org_id=user.organization_id,
            campus_id=user.campus_id,
            parent_email=p_email,
            parent_name=p_name,
            parent_phone=p_phone,
            parent_password=None,
            fallback_password=password,
        )

        db.add(
            StudentProfile(
                user_id=new_user.id,
                organization_id=user.organization_id,
                campus_id=user.campus_id,
                class_id=matched_cls.id if matched_cls else None,
                shift_id=matched_cls.shift_id if matched_cls else None,
                roll_number=(row.get("roll_number") or "").strip() or None,
                admission_number=f"ADM-{new_user.id:04d}",
                dob=dob,
                gender=gender,
                blood_group=blood_group,
                address=address,
                emergency_contact=(row.get("phone") or "").strip() or None,
                parent_user_id=parent_uid,
                parent_name=p_name,
                parent_phone=p_phone,
                parent_email=p_email,
                status="active" if matched_cls else "registered",
            )
        )
        imported += 1

    await db.commit()
    return {"imported": imported, "skipped": skipped, "errors": errors[:20]}

@router.delete("/{profile_id}")
async def archive_student(
    profile_id: int,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Archive a student rather than deleting them. Fees, attendance, marks and
    documents all point at this record, so the row stays; it just stops being an
    active student. Restore by setting status back to active."""
    profile = (
        await db.execute(
            select(StudentProfile)
            .options(selectinload(StudentProfile.user))
            .where(
                StudentProfile.id == profile_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student record not found")
    if profile.status == "archived":
        return {"id": profile.id, "status": profile.status, "already_archived": True}

    open_invoices = (
        await db.execute(
            select(func.count(FeeInvoice.id)).where(
                FeeInvoice.student_id == profile.id,
                FeeInvoice.organization_id == user.organization_id,
                FeeInvoice.status != "paid",
            )
        )
    ).scalar() or 0
    profile.status = "archived"
    # The sign-in closes too, so an archived student cannot keep using the app.
    if profile.user:
        profile.user.is_active = False
    await db.commit()
    return {
        "id": profile.id,
        "status": profile.status,
        "open_invoices": open_invoices,
        "note": "Archived. Records are kept; the student is off the active list.",
    }


class ClassLeaderIn(BaseModel):
    is_leader: bool = True


@router.post("/{profile_id}/class-leader")
async def set_class_leader(
    profile_id: int,
    data: ClassLeaderIn,
    user: User = Depends(require_permission("students.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Mark one student as the class leader for their section. Only one student per
    section can hold it: naming a new leader clears the previous one."""
    profile = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.id == profile_id,
                StudentProfile.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not profile:
        raise HTTPException(status_code=404, detail="Student record not found")
    if not data.is_leader:
        profile.is_class_leader = False
        await db.commit()
        return {"id": profile.id, "is_class_leader": False}
    if profile.class_id is None:
        raise HTTPException(
            status_code=422,
            detail="Enrol the student in a class before naming them class leader",
        )
    previous = (
        await db.execute(
            select(StudentProfile).where(
                StudentProfile.organization_id == user.organization_id,
                StudentProfile.class_id == profile.class_id,
                StudentProfile.is_class_leader.is_(True),
                StudentProfile.id != profile.id,
            )
        )
    ).scalars().all()
    for other in previous:
        other.is_class_leader = False
    profile.is_class_leader = True
    await db.commit()
    return {
        "id": profile.id,
        "class_id": profile.class_id,
        "is_class_leader": True,
        "replaced": [p.id for p in previous],
    }
