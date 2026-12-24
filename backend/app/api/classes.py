from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, require_permission
from app.core.db import get_db
from app.models import (
    AcademicYear, Assignment, Campus, ClassRoom, Exam, ExamSchedule, FeeInvoice, FeeStructure,
    SchoolClass, Shift, StudentAttendance, StudentGrade, StudentProfile, Subject,
    TimetableSlot, User,
)
from app.schemas.schemas import ClassRoomCreate, ClassRoomOut, SchoolClassCreate, SchoolClassOut

router = APIRouter(prefix="/classes", tags=["Classes, Batches & Rooms"])


class SchoolClassUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=80)
    programme_id: Optional[int] = None
    semester_number: Optional[int] = None
    wing: Optional[str] = None
    section: Optional[str] = Field(None, min_length=1, max_length=20)
    campus_id: Optional[int] = None
    shift_id: Optional[int] = None
    academic_year_id: Optional[int] = None
    room_id: Optional[int] = None
    class_teacher_id: Optional[int] = None
    capacity: Optional[int] = Field(None, ge=1, le=1000)


async def _check_same_org(db: AsyncSession, user: User, values: dict) -> None:
    """Every related id must belong to the caller's organization."""
    checks = {
        "campus_id": Campus,
        "shift_id": Shift,
        "academic_year_id": AcademicYear,
        "room_id": ClassRoom,
        "class_teacher_id": User,
    }
    for field, model in checks.items():
        value = values.get(field)
        if value is None:
            continue
        found = await db.execute(
            select(model.id).where(model.id == value, model.organization_id == user.organization_id)
        )
        if found.scalar_one_or_none() is None:
            raise HTTPException(status_code=422, detail=f"{field} does not exist in this institution")


async def _get_own_class(db: AsyncSession, user: User, class_id: int) -> SchoolClass:
    res = await db.execute(
        select(SchoolClass)
        .options(selectinload(SchoolClass.shift))
        .where(SchoolClass.id == class_id, SchoolClass.organization_id == user.organization_id)
    )
    c = res.scalar_one_or_none()
    if c is None:
        raise HTTPException(status_code=404, detail="Class not found")
    return c


def _class_out(c: SchoolClass) -> dict:
    return {
        "id": c.id,
        "academic_year_id": c.academic_year_id,
        "name": c.name,
        "section": c.section,
        "campus_id": c.campus_id,
        "shift_id": c.shift_id,
        "shift_name": c.shift.name if c.shift else None,
        "room_id": c.room_id,
        "class_teacher_id": c.class_teacher_id,
        "capacity": c.capacity,
        "programme_id": c.programme_id,
        "semester_number": c.semester_number,
        "wing": c.wing or "school",
    }


def _class_sort_key(cls: SchoolClass):
    """Natural order for class lists: Nursery, LKG, UKG, then Grade 1 to 10, then the
    rest alphabetically. Plain text sorting put Grade 10 before Grade 2."""
    name = (cls.name or "").strip().lower()
    early = {"nursery": 0, "lkg": 1, "ukg": 2}
    if name in early:
        return (0, early[name], name)
    digits = "".join(ch for ch in name if ch.isdigit())
    if digits:
        return (1, int(digits), name)
    return (2, 0, name)


@router.get("", response_model=List[SchoolClassOut])
async def list_classes(
    campus_id: Optional[int] = None,
    shift_id: Optional[int] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = (
        select(SchoolClass)
        .options(selectinload(SchoolClass.shift))
        .where(SchoolClass.organization_id == user.organization_id)
    )
    if campus_id:
        query = query.where(SchoolClass.campus_id == campus_id)
    if shift_id:
        query = query.where(SchoolClass.shift_id == shift_id)

    res = await db.execute(query.order_by(SchoolClass.name, SchoolClass.section))
    classes = sorted(res.scalars().all(), key=_class_sort_key)
    return [
        {
            "id": c.id,
        "academic_year_id": c.academic_year_id,
            "name": c.name,
            "section": c.section,
            "campus_id": c.campus_id,
            "shift_id": c.shift_id,
            "shift_name": c.shift.name if c.shift else None,
            "room_id": c.room_id,
            "class_teacher_id": c.class_teacher_id,
            "capacity": c.capacity,
        "programme_id": c.programme_id,
        "semester_number": c.semester_number,
        "wing": c.wing or "school",
        }
        for c in classes
    ]


@router.post("", response_model=SchoolClassOut)
async def create_class(
    data: SchoolClassCreate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    await _check_same_org(db, user, data.model_dump())
    c = SchoolClass(
        organization_id=user.organization_id,
        campus_id=data.campus_id or user.campus_id,
        academic_year_id=data.academic_year_id,
        shift_id=data.shift_id,
        name=data.name,
        section=data.section,
        room_id=data.room_id,
        class_teacher_id=data.class_teacher_id,
        capacity=data.capacity,
        programme_id=data.programme_id,
        semester_number=data.semester_number,
        wing=data.wing or "school",
    )
    db.add(c)
    await db.commit()
    await db.refresh(c)

    shift_name = None
    if c.shift_id:
        s_res = await db.execute(select(Shift).where(Shift.id == c.shift_id))
        s_obj = s_res.scalar_one_or_none()
        shift_name = s_obj.name if s_obj else None

    return {
        "id": c.id,
        "academic_year_id": c.academic_year_id,
        "name": c.name,
        "section": c.section,
        "campus_id": c.campus_id,
        "shift_id": c.shift_id,
        "shift_name": shift_name,
        "room_id": c.room_id,
        "class_teacher_id": c.class_teacher_id,
        "capacity": c.capacity,
        "programme_id": c.programme_id,
        "semester_number": c.semester_number,
        "wing": c.wing or "school",
    }


@router.get("/rooms", response_model=List[ClassRoomOut])
async def list_rooms(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(ClassRoom)
        .where(ClassRoom.organization_id == user.organization_id)
        .order_by(ClassRoom.building, ClassRoom.room_number)
    )
    return res.scalars().all()


@router.post("/rooms", response_model=ClassRoomOut)
async def create_room(
    data: ClassRoomCreate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    r = ClassRoom(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        room_number=data.room_number,
        building=data.building,
        capacity=data.capacity,
        room_type=data.room_type,
    )
    db.add(r)
    await db.commit()
    await db.refresh(r)
    return r


@router.put("/{class_id}", response_model=SchoolClassOut)
async def update_class(
    class_id: int,
    data: SchoolClassUpdate,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    c = await _get_own_class(db, user, class_id)
    changes = data.model_dump(exclude_unset=True)
    for required in ("name", "section", "capacity"):
        if required in changes and changes[required] is None:
            raise HTTPException(status_code=422, detail=f"{required} cannot be empty")
    await _check_same_org(db, user, changes)
    for key, value in changes.items():
        setattr(c, key, value)
    await db.commit()
    c = await _get_own_class(db, user, class_id)
    return _class_out(c)


@router.delete("/{class_id}")
async def delete_class(
    class_id: int,
    user: User = Depends(require_permission("classes.manage")),
    db: AsyncSession = Depends(get_db),
):
    c = await _get_own_class(db, user, class_id)
    dependents = {
        "students": StudentProfile,
        "subjects": Subject,
        "timetable slots": TimetableSlot,
        "attendance records": StudentAttendance,
        "assignments": Assignment,
        "exam schedules": ExamSchedule,
        "fee structures": FeeStructure,
    }
    used = []
    for label, model in dependents.items():
        n = (await db.execute(select(func.count()).select_from(model).where(model.class_id == c.id))).scalar_one()
        if n:
            used.append(f"{n} {label}")
    if used:
        raise HTTPException(
            status_code=409,
            detail="This class is still used by " + ", ".join(used) + ". Move or remove them first.",
        )
    await db.delete(c)
    await db.commit()
    return {"deleted": True, "id": class_id}


@router.get("/{class_id}/overview")
async def class_overview(
    class_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """360-degree overview of a class: students, teachers, subjects, timetable, attendance, fees, and exam toppers."""
    res = await db.execute(
        select(SchoolClass)
        .options(
            selectinload(SchoolClass.shift),
            selectinload(SchoolClass.campus),
            selectinload(SchoolClass.academic_year),
            selectinload(SchoolClass.room),
            selectinload(SchoolClass.class_teacher),
        )
        .where(SchoolClass.id == class_id, SchoolClass.organization_id == user.organization_id)
    )
    c = res.scalar_one_or_none()
    if c is None:
        raise HTTPException(status_code=404, detail="Class not found")

    is_staff_viewer = has_any_permission(
        user,
        "students.view",
        "students.manage",
        "teachers.view",
        "teachers.manage",
        "classes.manage",
        "attendance.mark",
    ) or (user.user_type or "").lower() not in ("student", "parent")

    # Students
    stud_res = await db.execute(
        select(StudentProfile)
        .options(selectinload(StudentProfile.user), selectinload(StudentProfile.shift))
        .where(StudentProfile.class_id == class_id, StudentProfile.organization_id == user.organization_id)
        .order_by(StudentProfile.roll_number, StudentProfile.id)
    )
    students = []
    student_ids = []
    student_name_map = {}
    for s in stud_res.scalars().all():
        student_ids.append(s.id)
        sname = s.user.full_name if s.user else f"Student #{s.id}"
        student_name_map[s.id] = sname
        is_self = s.user_id == user.id or s.parent_user_id == user.id
        if is_staff_viewer or is_self:
            students.append({
                "id": s.id,
                "user_id": s.user_id,
                "full_name": sname,
                "email": s.user.email if s.user else None,
                "roll_number": s.roll_number,
                "admission_number": s.admission_number,
                "phone": s.emergency_contact,
                "parent_name": s.parent_name,
                "parent_phone": s.parent_phone,
                "status": s.status,
                "shift_name": s.shift.name if s.shift else None,
                "is_self": is_self,
                "can_open_detail": True,
            })
        else:
            # Student/parent peer view: name, roll number, shift, status only (no private details)
            students.append({
                "id": s.id,
                "full_name": sname,
                "roll_number": s.roll_number,
                "status": s.status,
                "shift_name": s.shift.name if s.shift else None,
                "is_self": False,
                "can_open_detail": False,
            })

    # Subjects
    subj_res = await db.execute(
        select(Subject)
        .options(selectinload(Subject.teacher))
        .where(Subject.class_id == class_id, Subject.organization_id == user.organization_id)
        .order_by(Subject.name)
    )
    subjects = []
    teacher_map = {}
    if c.class_teacher:
        teacher_map[c.class_teacher.id] = {
            "user_id": c.class_teacher.id,
            "full_name": c.class_teacher.full_name,
            "email": c.class_teacher.email,
            "phone": c.class_teacher.phone,
            "roles": ["Class Teacher"],
            "subjects": [],
        }

    for sub in subj_res.scalars().all():
        tname = sub.teacher.full_name if sub.teacher else None
        subjects.append({
            "id": sub.id,
            "name": sub.name,
            "code": sub.code,
            "credits": sub.credits,
            "teacher_id": sub.teacher_id,
            "teacher_name": tname,
            "teacher_email": sub.teacher.email if sub.teacher else None,
            "color_key": sub.color_key,
            "syllabus_description": sub.syllabus_description,
            "class_id": sub.class_id,
        })
        if sub.teacher:
            t_entry = teacher_map.setdefault(sub.teacher.id, {
                "user_id": sub.teacher.id,
                "full_name": sub.teacher.full_name,
                "email": sub.teacher.email,
                "phone": sub.teacher.phone,
                "roles": ["Subject Teacher"],
                "subjects": [],
            })
            if "Subject Teacher" not in t_entry["roles"]:
                t_entry["roles"].append("Subject Teacher")
            if sub.name not in t_entry["subjects"]:
                t_entry["subjects"].append(sub.name)

    # Timetable slots
    tt_res = await db.execute(
        select(TimetableSlot)
        .options(selectinload(TimetableSlot.subject), selectinload(TimetableSlot.teacher), selectinload(TimetableSlot.room))
        .where(TimetableSlot.class_id == class_id, TimetableSlot.organization_id == user.organization_id)
        .order_by(TimetableSlot.day_of_week, TimetableSlot.period_number)
    )
    timetable = []
    for slot in tt_res.scalars().all():
        timetable.append({
            "id": slot.id,
            "class_id": slot.class_id,
            "shift_id": slot.shift_id,
            "subject_id": slot.subject_id,
            "teacher_id": slot.teacher_id,
            "slot_type": slot.slot_type or "regular",
            "day_of_week": slot.day_of_week,
            "period_number": slot.period_number,
            "start_time": slot.start_time,
            "end_time": slot.end_time,
            "subject_name": slot.subject.name if slot.subject else ("Leisure / Free Period" if (slot.slot_type or "regular") == "leisure" else None),
            "subject_color_key": slot.subject.color_key if slot.subject else None,
            "supports_update": True,
            "room_id": slot.room_id,
            "teacher_name": slot.teacher.full_name if slot.teacher else None,
            "room_number": slot.room.room_number if slot.room else None,
        })
        if slot.teacher:
            t_entry = teacher_map.setdefault(slot.teacher.id, {
                "user_id": slot.teacher.id,
                "full_name": slot.teacher.full_name,
                "email": slot.teacher.email,
                "phone": slot.teacher.phone,
                "roles": ["Timetable Lecturer"],
                "subjects": [],
            })
            if slot.subject and slot.subject.name not in t_entry["subjects"]:
                t_entry["subjects"].append(slot.subject.name)

    # Attendance summary
    att_res = await db.execute(
        select(StudentAttendance)
        .where(StudentAttendance.class_id == class_id, StudentAttendance.organization_id == user.organization_id)
        .order_by(StudentAttendance.date.desc())
    )
    att_rows = att_res.scalars().all()
    att_counts = {"present": 0, "absent": 0, "late": 0, "excused": 0}
    recent_dates_map = {}
    for a in att_rows:
        st = (a.status or "present").lower()
        att_counts[st] = att_counts.get(st, 0) + 1
        dkey = a.date.isoformat()
        day_bucket = recent_dates_map.setdefault(dkey, {"date": dkey, "present": 0, "absent": 0, "late": 0, "total": 0})
        day_bucket["total"] += 1
        if st in day_bucket:
            day_bucket[st] += 1
    total_att = len(att_rows)
    att_rate = round(((att_counts["present"] + att_counts["late"]) / total_att) * 100, 1) if total_att else 0.0

    # Fees summary
    fees_summary = {"total_invoiced": 0.0, "total_paid": 0.0, "pending_amount": 0.0, "invoice_count": 0, "unpaid_count": 0}
    if student_ids:
        inv_res = await db.execute(
            select(FeeInvoice).where(FeeInvoice.student_id.in_(student_ids), FeeInvoice.organization_id == user.organization_id)
        )
        for inv in inv_res.scalars().all():
            fees_summary["invoice_count"] += 1
            fees_summary["total_invoiced"] += float(inv.total_amount or 0.0)
            fees_summary["total_paid"] += float(inv.paid_amount or 0.0)
            if (inv.status or "").lower() != "paid":
                fees_summary["unpaid_count"] += 1
        fees_summary["pending_amount"] = round(max(0.0, fees_summary["total_invoiced"] - fees_summary["total_paid"]), 2)
        fees_summary["total_invoiced"] = round(fees_summary["total_invoiced"], 2)
        fees_summary["total_paid"] = round(fees_summary["total_paid"], 2)

    # Exams & Toppers
    sched_res = await db.execute(
        select(ExamSchedule)
        .options(selectinload(ExamSchedule.exam), selectinload(ExamSchedule.subject))
        .where(ExamSchedule.class_id == class_id)
        .order_by(ExamSchedule.exam_date.desc())
    )
    schedules = sched_res.scalars().all()
    sched_ids = [sc.id for sc in schedules]
    grades_by_sched = {}
    student_agg = {}
    if sched_ids:
        g_res = await db.execute(
            select(StudentGrade)
            .options(selectinload(StudentGrade.student).selectinload(StudentProfile.user))
            .where(StudentGrade.exam_schedule_id.in_(sched_ids))
        )
        sched_map = {sc.id: sc for sc in schedules}
        for g in g_res.scalars().all():
            sc = sched_map.get(g.exam_schedule_id)
            max_m = float(sc.max_marks) if sc and sc.max_marks else 100.0
            sname = (g.student.user.full_name if g.student and g.student.user else student_name_map.get(g.student_id, f"Student #{g.student_id}"))
            grades_by_sched.setdefault(g.exam_schedule_id, []).append({
                "student_id": g.student_id,
                "student_name": sname,
                "marks_obtained": float(g.marks_obtained),
                "max_marks": max_m,
                "grade_letter": g.grade_letter,
            })
            agg = student_agg.setdefault(g.student_id, {
                "student_id": g.student_id,
                "student_name": sname,
                "obtained": 0.0,
                "max": 0.0,
                "exams_count": 0,
            })
            agg["obtained"] += float(g.marks_obtained)
            agg["max"] += max_m
            agg["exams_count"] += 1

    exams_out = []
    exam_groups = {}
    for sc in schedules:
        ex = sc.exam
        if not ex:
            continue
        grp = exam_groups.setdefault(ex.id, {
            "exam_id": ex.id,
            "exam_name": ex.name,
            "exam_type": ex.exam_type,
            "start_date": ex.start_date.isoformat() if ex.start_date else None,
            "is_published": bool(ex.is_published),
            "subjects": [],
            "_student_totals": {},
        })
        sc_grades = sorted(grades_by_sched.get(sc.id, []), key=lambda x: x["marks_obtained"], reverse=True)
        grp["subjects"].append({
            "schedule_id": sc.id,
            "subject_name": sc.subject.name if sc.subject else "Subject",
            "exam_date": sc.exam_date.isoformat() if sc.exam_date else None,
            "max_marks": float(sc.max_marks),
            "graded_count": len(sc_grades),
            "highest": sc_grades[0] if sc_grades else None,
        })
        for g in sc_grades:
            st_tot = grp["_student_totals"].setdefault(g["student_id"], {"student_id": g["student_id"], "student_name": g["student_name"], "obtained": 0.0, "max": 0.0})
            st_tot["obtained"] += g["marks_obtained"]
            st_tot["max"] += g["max_marks"]

    for grp in exam_groups.values():
        totals = list(grp.pop("_student_totals").values())
        for t in totals:
            t["percentage"] = round((t["obtained"] / t["max"]) * 100, 1) if t["max"] else 0.0
        totals.sort(key=lambda x: x["percentage"], reverse=True)
        grp["highest_scorer"] = totals[0] if totals else None
        grp["top_students"] = totals[:5]
        exams_out.append(grp)

    overall_toppers = []
    for agg in student_agg.values():
        pct = round((agg["obtained"] / agg["max"]) * 100, 1) if agg["max"] else 0.0
        overall_toppers.append({**agg, "obtained": round(agg["obtained"], 1), "max": round(agg["max"], 1), "percentage": pct})
    overall_toppers.sort(key=lambda x: x["percentage"], reverse=True)

    # Assignments
    assign_res = await db.execute(
        select(Assignment)
        .options(selectinload(Assignment.subject))
        .where(Assignment.class_id == class_id, Assignment.organization_id == user.organization_id)
        .order_by(Assignment.due_date.desc())
        .limit(10)
    )
    assignments = [
        {
            "id": a.id,
            "title": a.title,
            "subject_name": a.subject.name if a.subject else None,
            "due_date": a.due_date.isoformat() if a.due_date else None,
            "max_marks": a.max_marks,
        }
        for a in assign_res.scalars().all()
    ]

    return {
        "class_info": {
            "id": c.id,
        "academic_year_id": c.academic_year_id,
            "name": c.name,
            "section": c.section,
            "capacity": c.capacity,
        "programme_id": c.programme_id,
        "semester_number": c.semester_number,
        "wing": c.wing or "school",
            "shift_id": c.shift_id,
            "shift_name": c.shift.name if c.shift else None,
            "campus_name": c.campus.name if c.campus else None,
            "academic_year": c.academic_year.name if c.academic_year else None,
            "room_number": c.room.room_number if c.room else None,
            "class_teacher": {
                "id": c.class_teacher.id,
                "full_name": c.class_teacher.full_name,
                "email": c.class_teacher.email,
                "phone": c.class_teacher.phone,
            } if c.class_teacher else None,
        },
        "students": students,
        "subjects": subjects,
        "teachers": list(teacher_map.values()),
        "timetable": timetable,
        "attendance": {
            "total_records": total_att,
            "present": att_counts["present"],
            "absent": att_counts["absent"],
            "late": att_counts["late"],
            "excused": att_counts["excused"],
            "rate_percent": att_rate,
            "recent_dates": list(recent_dates_map.values())[:10],
        },
        "fees": fees_summary,
        "exams": exams_out,
        "overall_toppers": overall_toppers[:10],
        "assignments": assignments,
    }
