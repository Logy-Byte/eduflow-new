"""Compliance and board reporting: UDISE+ capture and the returns a school must file.

The UDISE+ Data Capture Format for 2025-26 (Ministry of Education) is the
specification this follows. Section 1A (school profile), Section 2 (physical
facilities) and the enrolment and staff roll-ups that Sections 3 and 4 ask for
are held here; everything the school already keeps in EduFlow is filled from the
school's own records rather than typed twice.

Nothing here claims to be an official submission file. UDISE+ itself is filled
in the ministry's portal; what this produces is the school's data laid out in
the DCF's question order so a person can copy it in without hunting for figures.
"""
from datetime import date
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, record_activity, require_permission
from app.core.db import get_db
from app.models import (
    Organization,
    SchoolClass,
    StudentProfile,
    TeacherProfile,
    UdiseProfile,
    User,
)

router = APIRouter(prefix="/compliance", tags=["Compliance and board reporting"])

LOCATION_TYPES = ("rural", "urban")
MANAGEMENT_GROUPS = ("state_government", "govt_aided", "private_unaided", "central_government", "others")
BOARDS = ("CBSE", "CISCE", "State Board", "Cambridge", "IB", "Other")
BUILDING_STATUS = (
    "private_owned",
    "rented",
    "government_owned",
    "government_rent_free",
    "no_building",
    "other_department_building",
)
YES_NO_PARTLY = ("yes", "no", "not_functional")
BOUNDARY_WALLS = (
    "pucca",
    "pucca_broken",
    "barbed_wire",
    "hedges",
    "none",
    "others",
    "partial",
    "under_construction",
)
# DCF 1.16: the school category codes, kept exactly as the ministry numbers them.
SCHOOL_CATEGORIES = {
    1: "Primary only (1-5)",
    2: "Upper Primary with grades 1-8",
    3: "Higher Secondary with grades 1-12",
    4: "Upper Primary only (6-8)",
    5: "Higher Secondary with grades 6-12",
    6: "Secondary with grades 1-10",
    7: "Secondary with grades 6-10",
    8: "Secondary only (9-10)",
    10: "Higher Secondary with grades 9-12",
    11: "Hr. Sec. / Jr. College only (11-12)",
}


class UdiseProfileIn(BaseModel):
    """The DCF fields a school fills once a year. All optional so a school can
    save what it has and come back; the export says what is still blank."""

    udise_code: Optional[str] = Field(default=None, max_length=20)
    state: Optional[str] = Field(default=None, max_length=120)
    district: Optional[str] = Field(default=None, max_length=120)
    block: Optional[str] = Field(default=None, max_length=120)
    location_type: Optional[str] = None
    rural_block: Optional[str] = Field(default=None, max_length=120)
    village: Optional[str] = Field(default=None, max_length=120)
    gram_panchayat: Optional[str] = Field(default=None, max_length=120)
    urban_local_body: Optional[str] = Field(default=None, max_length=120)
    ward_name: Optional[str] = Field(default=None, max_length=120)
    address: Optional[str] = Field(default=None, max_length=400)
    pin_code: Optional[str] = Field(default=None, max_length=10)
    crc_name: Optional[str] = Field(default=None, max_length=120)
    assembly_constituency: Optional[str] = Field(default=None, max_length=120)
    parliamentary_constituency: Optional[str] = Field(default=None, max_length=120)
    latitude: Optional[float] = Field(default=None, ge=-90, le=90)
    longitude: Optional[float] = Field(default=None, ge=-180, le=180)
    std_code: Optional[str] = Field(default=None, max_length=10)
    landline: Optional[str] = Field(default=None, max_length=20)
    mobile: Optional[str] = Field(default=None, max_length=20)
    email: Optional[str] = Field(default=None, max_length=150)
    website: Optional[str] = Field(default=None, max_length=200)
    hos_type: Optional[str] = Field(default=None, max_length=60)
    hos_name: Optional[str] = Field(default=None, max_length=120)
    hos_mobile: Optional[str] = Field(default=None, max_length=20)
    hos_email: Optional[str] = Field(default=None, max_length=150)
    management_group: Optional[str] = None
    management_code: Optional[int] = Field(default=None, ge=1, le=199)
    school_category: Optional[int] = None
    is_pm_shri: Optional[bool] = None
    year_established: Optional[int] = Field(default=None, ge=1800, le=2100)
    board: Optional[str] = None
    affiliation_number: Optional[str] = Field(default=None, max_length=60)
    medium_of_instruction: Optional[str] = Field(default=None, max_length=60)
    shift_school: Optional[bool] = None
    residential: Optional[str] = Field(default=None, max_length=60)
    # Section 2, physical facilities.
    building_status: Optional[str] = None
    building_blocks: Optional[int] = Field(default=None, ge=0)
    classrooms_total: Optional[int] = Field(default=None, ge=0)
    classrooms_good: Optional[int] = Field(default=None, ge=0)
    classrooms_minor_repair: Optional[int] = Field(default=None, ge=0)
    classrooms_major_repair: Optional[int] = Field(default=None, ge=0)
    classrooms_dilapidated: Optional[int] = Field(default=None, ge=0)
    classrooms_under_construction: Optional[int] = Field(default=None, ge=0)
    boundary_wall: Optional[str] = None
    electricity: Optional[str] = None
    solar_panel: Optional[str] = None
    toilets_boys: Optional[int] = Field(default=None, ge=0)
    toilets_boys_functional: Optional[int] = Field(default=None, ge=0)
    toilets_girls: Optional[int] = Field(default=None, ge=0)
    toilets_girls_functional: Optional[int] = Field(default=None, ge=0)
    toilets_cwsn: Optional[int] = Field(default=None, ge=0)
    drinking_water: Optional[str] = None
    library: Optional[bool] = None
    ict_lab: Optional[bool] = None
    computers_total: Optional[int] = Field(default=None, ge=0)
    internet: Optional[bool] = None
    playground: Optional[bool] = None
    ramp: Optional[bool] = None
    furniture_for_all: Optional[bool] = None
    notes: Optional[str] = Field(default=None, max_length=1000)


def _check_choice(value, allowed, label):
    if value is not None and value not in allowed:
        raise HTTPException(status_code=422, detail=f"{label} must be one of {', '.join(allowed)}")


def _validate(data: UdiseProfileIn) -> None:
    _check_choice(data.location_type, LOCATION_TYPES, "location_type")
    _check_choice(data.management_group, MANAGEMENT_GROUPS, "management_group")
    _check_choice(data.board, BOARDS, "board")
    _check_choice(data.building_status, BUILDING_STATUS, "building_status")
    _check_choice(data.boundary_wall, BOUNDARY_WALLS, "boundary_wall")
    _check_choice(data.electricity, YES_NO_PARTLY, "electricity")
    _check_choice(data.solar_panel, YES_NO_PARTLY, "solar_panel")
    _check_choice(data.drinking_water, YES_NO_PARTLY, "drinking_water")
    if data.school_category is not None and data.school_category not in SCHOOL_CATEGORIES:
        raise HTTPException(
            status_code=422,
            detail="school_category must be one of " + ", ".join(str(c) for c in SCHOOL_CATEGORIES),
        )
    if data.pin_code and not (data.pin_code.isdigit() and len(data.pin_code) == 6):
        raise HTTPException(status_code=422, detail="pin_code must be 6 digits")
    if data.toilets_boys_functional and data.toilets_boys is not None:
        if data.toilets_boys_functional > data.toilets_boys:
            raise HTTPException(
                status_code=422, detail="Functional boys toilets cannot exceed the total")
    if data.toilets_girls_functional and data.toilets_girls is not None:
        if data.toilets_girls_functional > data.toilets_girls:
            raise HTTPException(
                status_code=422, detail="Functional girls toilets cannot exceed the total")
    if data.classrooms_total is not None:
        parts = sum(
            v or 0
            for v in (
                data.classrooms_good,
                data.classrooms_minor_repair,
                data.classrooms_major_repair,
            )
        )
        if parts and parts != data.classrooms_total:
            raise HTTPException(
                status_code=422,
                detail=(
                    "classrooms by condition must add up to classrooms_total "
                    f"({parts} given, {data.classrooms_total} expected)"
                ),
            )


def _profile_out(row: Optional[UdiseProfile], org: Organization) -> dict:
    """What the school has saved, with the identity fields the school already
    holds filled in where UDISE asks for the same thing."""
    data = {
        "udise_code": None,
        "state": None,
        "district": None,
        "block": None,
        "location_type": None,
        "address": org.address,
        "email": org.email,
        "website": org.website,
        "board": org.board_affiliation,
        "school_name": org.name,
    }
    if row is not None:
        for column in UdiseProfile.__table__.columns:
            name = column.name
            if name in ("id", "organization_id", "updated_at", "updated_by"):
                continue
            value = getattr(row, name)
            if value is not None:
                data[name] = value
    data["school_name"] = org.name
    data["updated_at"] = row.updated_at if row is not None else None
    return data


async def _enrolment(db: AsyncSession, org_id: int) -> dict:
    """Section 4 roll-up from the students the school actually has."""
    rows = (
        await db.execute(
            select(
                SchoolClass.name,
                SchoolClass.section,
                User.full_name,
                StudentProfile.gender,
                StudentProfile.status,
            )
            .join(User, User.id == StudentProfile.user_id)
            .outerjoin(SchoolClass, SchoolClass.id == StudentProfile.class_id)
            .where(StudentProfile.organization_id == org_id)
        )
    ).all()
    by_class: dict = {}
    gender = {"male": 0, "female": 0, "other": 0}
    active = 0
    for class_name, section, _name, student_gender, status in rows:
        if (status or "active") != "active":
            continue
        active += 1
        label = f"{class_name} - {section}" if class_name else "Unassigned"
        entry = by_class.setdefault(label, {"class_name": label, "male": 0, "female": 0, "other": 0})
        key = student_gender if student_gender in gender else "other"
        entry[key] += 1
        gender[key] += 1
    classes = []
    for label in sorted(by_class):
        entry = by_class[label]
        entry["total"] = entry["male"] + entry["female"] + entry["other"]
        classes.append(entry)
    return {
        "classes": classes,
        "totals": {**gender, "total": active},
        "by_gender": gender,
    }


async def _staff(db: AsyncSession, org_id: int) -> dict:
    """Section 3 roll-up from the staff records the school already keeps."""
    rows = (
        await db.execute(
            select(
                TeacherProfile.designation,
                TeacherProfile.employment_type,
                TeacherProfile.qualification,
            ).where(TeacherProfile.organization_id == org_id)
        )
    ).all()
    by_designation: dict = {}
    by_employment: dict = {}
    with_bed = 0
    for designation, employment, qualification in rows:
        by_designation[designation or "Unspecified"] = by_designation.get(designation or "Unspecified", 0) + 1
        by_employment[employment or "unspecified"] = by_employment.get(employment or "unspecified", 0) + 1
        if qualification and "b.ed" in qualification.lower().replace(" ", ""):
            with_bed += 1
    return {
        "total": len(rows),
        "by_designation": by_designation,
        "by_employment_type": by_employment,
        "with_bed": with_bed,
    }


@router.get("/udise/profile")
async def get_profile(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    row = (
        await db.execute(
            select(UdiseProfile).where(UdiseProfile.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    org = (
        await db.execute(select(Organization).where(Organization.id == user.organization_id))
    ).scalar_one()
    return _profile_out(row, org)


@router.put("/udise/profile")
async def save_profile(
    data: UdiseProfileIn,
    user: User = Depends(require_permission("settings.manage")),
    db: AsyncSession = Depends(get_db),
):
    """Saves the school's UDISE+ profile. Only what is sent is changed, so a
    screen can save one section at a time without wiping the rest."""
    _validate(data)
    row = (
        await db.execute(
            select(UdiseProfile).where(UdiseProfile.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if row is None:
        row = UdiseProfile(organization_id=user.organization_id)
        db.add(row)
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(row, field, value)
    row.updated_by = user.id
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, user.id, "compliance.udise_profile_saved",
        entity_type="udise_profile", entity_id=row.id,
        details={"udise_code": row.udise_code},
    )
    await db.commit()
    org = (
        await db.execute(select(Organization).where(Organization.id == user.organization_id))
    ).scalar_one()
    return _profile_out(row, org)


@router.get("/udise/rollup")
async def udise_rollup(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    """The numbers UDISE+ asks for that EduFlow can count for itself."""
    enrolment = await _enrolment(db, user.organization_id)
    staff = await _staff(db, user.organization_id)
    return {"enrolment": enrolment, "staff": staff, "as_on": date.today()}


@router.get("/udise/coverage")
async def udise_coverage(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    """What this module fills in, and what a person must still enter in the
    ministry's portal. Stated plainly so nobody mistakes this for a submission."""
    return {
        "specification": (
            "UDISE+ Data Capture Format 2025-26, Department of School Education and Literacy, "
            "Ministry of Education, Government of India"
        ),
        "implemented": [
            {"section": "1A", "questions": "1.1-1.16, 1.10-1.11", "note": "School identity, location, contact, head of school, management, category"},
            {"section": "2", "questions": "2.1-2.7 (core)", "note": "Building, classrooms, boundary wall, electricity, toilets, water, library, ICT, computers, internet, playground, ramp"},
            {"section": "3", "questions": "roll-up only", "note": "Staff counts by designation and employment type, computed from staff records. The per-teacher DCF table is not captured here."},
            {"section": "4", "questions": "roll-up only", "note": "Enrolment by class and gender, computed from student records. Per-student fields (social category, disability, previous school) are not captured here."},
        ],
        "not_implemented": [
            "1B School safety indicators",
            "1C Receipts and expenditure",
            "1D Vocational education (NSQF)",
            "2.8 onwards: digital initiatives, kitchen, solar details beyond availability",
            "3 per-teacher DCF table",
            "4 per-student DCF table, including social category and disability",
            "5 Enrolment in other type of schools",
        ],
        "how_to_submit": (
            "UDISE+ is submitted in the ministry's portal by the school. This module prepares the "
            "figures in the DCF's own question order so they can be copied in, and exports them as CSV."
        ),
    }


def _csv(rows, headers, filename: str):
    import csv
    import io

    from fastapi.responses import StreamingResponse

    buffer = io.StringIO()
    writer = csv.writer(buffer)
    writer.writerow(headers)
    writer.writerows(rows)
    buffer.seek(0)
    return StreamingResponse(
        iter([buffer.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": f'attachment; filename="{filename}"'},
    )


def _yes_no(value) -> str:
    if value is None:
        return ""
    return "Yes" if value else "No"


@router.get("/udise/export")
async def udise_export(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    """The school's UDISE+ figures, in the DCF's question order, as CSV."""
    row = (
        await db.execute(
            select(UdiseProfile).where(UdiseProfile.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    org = (
        await db.execute(select(Organization).where(Organization.id == user.organization_id))
    ).scalar_one()
    profile = _profile_out(row, org)
    enrolment = await _enrolment(db, user.organization_id)
    staff = await _staff(db, user.organization_id)

    def value(key, blank=""):
        raw = profile.get(key)
        return blank if raw is None else raw

    lines = [
        ("1A", "UDISE code", "UDISE code", value("udise_code")),
        ("1A", "1.1", "School name", org.name),
        ("1A", "", "State", value("state")),
        ("1A", "1.2", "District", value("district")),
        ("1A", "1.3", "UDISE+ block", value("block")),
        ("1A", "1.4", "School location type", value("location_type")),
        ("1A", "1.4(a)", "Revenue / CD block", value("rural_block")),
        ("1A", "1.4(b)", "Village", value("village")),
        ("1A", "1.4(c)", "Gram panchayat", value("gram_panchayat")),
        ("1A", "1.4(d)", "Urban local body", value("urban_local_body")),
        ("1A", "1.4(e)", "Ward", value("ward_name")),
        ("1A", "1.5", "School address", value("address")),
        ("1A", "1.6", "PIN code", value("pin_code")),
        ("1A", "1.7", "Cluster resource centre", value("crc_name")),
        ("1A", "1.8(a)", "Assembly constituency", value("assembly_constituency")),
        ("1A", "1.8(b)", "Parliamentary constituency", value("parliamentary_constituency")),
        ("1A", "1.9(a)", "Latitude", value("latitude")),
        ("1A", "1.9(b)", "Longitude", value("longitude")),
        ("1A", "1.10(a)", "STD code", value("std_code")),
        ("1A", "1.10(b)", "Landline", value("landline")),
        ("1A", "1.10(c)", "Mobile", value("mobile")),
        ("1A", "1.10(d)", "Email", value("email")),
        ("1A", "1.10(e)", "Website", value("website")),
        ("1A", "1.11(a)", "Head of school type", value("hos_type")),
        ("1A", "1.11(b)", "Head of school name", value("hos_name")),
        ("1A", "1.11(c)", "Head of school mobile", value("hos_mobile")),
        ("1A", "1.11(d)", "Head of school email", value("hos_email")),
        ("1A", "1.12(a)", "Management group", value("management_group")),
        ("1A", "1.12(b)", "Management code", value("management_code")),
        ("1A", "1.15", "PM-SHRI school", _yes_no(profile.get("is_pm_shri"))),
        ("1A", "1.16", "School category",
         SCHOOL_CATEGORIES.get(profile.get("school_category"), "") if profile.get("school_category") else ""),
        ("1A", "", "Year of establishment", value("year_established")),
        ("1A", "", "Board", value("board")),
        ("1A", "", "Affiliation number", value("affiliation_number")),
        ("1A", "", "Medium of instruction", value("medium_of_instruction")),
        ("1A", "", "Shift school", _yes_no(profile.get("shift_school"))),
        ("2", "2.1", "Status of school building", value("building_status")),
        ("2", "2.2(i)", "Building blocks in use", value("building_blocks")),
        ("2", "2.3(a)(i)", "Classrooms for instructional purposes", value("classrooms_total")),
        ("2", "2.3(b)", "Classrooms in good condition", value("classrooms_good")),
        ("2", "2.3(b)", "Classrooms needing minor repair", value("classrooms_minor_repair")),
        ("2", "2.3(b)", "Classrooms needing major repair", value("classrooms_major_repair")),
        ("2", "2.3(a)(iii)", "Classrooms in dilapidated condition", value("classrooms_dilapidated")),
        ("2", "2.3(a)(ii)", "Classrooms under construction", value("classrooms_under_construction")),
        ("2", "2.4", "Type of boundary wall", value("boundary_wall")),
        ("2", "2.5(a)", "Electricity connection", value("electricity")),
        ("2", "2.5(b)", "Solar panel", value("solar_panel")),
        ("2", "2.7(a)(i)", "Boys toilet seats", value("toilets_boys")),
        ("2", "2.7(a)(i)", "Boys toilet seats functional", value("toilets_boys_functional")),
        ("2", "2.7(a)(i)", "Girls toilet seats", value("toilets_girls")),
        ("2", "2.7(a)(i)", "Girls toilet seats functional", value("toilets_girls_functional")),
        ("2", "2.7(a)(ii)", "CWSN friendly toilet seats", value("toilets_cwsn")),
        ("2", "", "Drinking water", value("drinking_water")),
        ("2", "", "Library available", _yes_no(profile.get("library"))),
        ("2", "", "ICT lab available", _yes_no(profile.get("ict_lab"))),
        ("2", "", "Computers for students", value("computers_total")),
        ("2", "", "Internet available", _yes_no(profile.get("internet"))),
        ("2", "", "Playground available", _yes_no(profile.get("playground"))),
        ("2", "", "Ramp available", _yes_no(profile.get("ramp"))),
        ("2", "", "Furniture for all students", _yes_no(profile.get("furniture_for_all"))),
        ("3", "roll-up", "Teaching staff total", staff["total"]),
        ("3", "roll-up", "Teaching staff with B.Ed", staff["with_bed"]),
        ("4", "roll-up", "Enrolment total", enrolment["totals"]["total"]),
        ("4", "roll-up", "Boys", enrolment["by_gender"]["male"]),
        ("4", "roll-up", "Girls", enrolment["by_gender"]["female"]),
        ("4", "roll-up", "Other gender", enrolment["by_gender"]["other"]),
    ]
    for entry in enrolment["classes"]:
        lines.append(("4", "by class", f"Enrolment {entry['class_name']}",
                      f"{entry['total']} (boys {entry['male']}, girls {entry['female']}, other {entry['other']})"))
    for designation, count in sorted(staff["by_designation"].items()):
        lines.append(("3", "by designation", f"Teachers: {designation}", count))

    today = date.today().isoformat()
    return _csv(
        lines,
        ["Section", "DCF question", "Field", "Value"],
        f"udise-export-{org.slug}-{today}.csv",
    )


@router.get("/board/return")
async def board_return(
    part: str = "school",
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The board's annual return, in the four parts a school hands over.

    This is EduFlow's own layout, not a format published by CBSE or a state
    board: those are filed in the board's portal or on its own forms, and no
    machine-readable specification is published for them. The point of this
    export is that the figures a return asks for come out in one place.
    """
    org = (
        await db.execute(select(Organization).where(Organization.id == user.organization_id))
    ).scalar_one()
    row = (
        await db.execute(
            select(UdiseProfile).where(UdiseProfile.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    profile = _profile_out(row, org)
    today = date.today().isoformat()

    if part == "school":
        rows = [
            ("School name", org.name),
            ("Board", org.board_affiliation or ""),
            ("Affiliation number", profile.get("affiliation_number") or ""),
            ("UDISE code", profile.get("udise_code") or ""),
            ("Address", org.address or ""),
            ("District", profile.get("district") or ""),
            ("State", profile.get("state") or ""),
            ("PIN code", profile.get("pin_code") or ""),
            ("Email", org.email or ""),
            ("Phone", org.phone or ""),
            ("Head of school", profile.get("hos_name") or ""),
            ("Head of school mobile", profile.get("hos_mobile") or ""),
            ("Year of establishment", profile.get("year_established") or ""),
            ("Medium of instruction", profile.get("medium_of_instruction") or ""),
            ("Classes offered", ", ".join(c["class_name"] for c in (await _enrolment(db, user.organization_id))["classes"])),
        ]
        return _csv(rows, ["Field", "Value"], f"board-return-school-{org.slug}-{today}.csv")

    if part == "staff":
        rows = (
            await db.execute(
                select(
                    User.full_name,
                    TeacherProfile.employee_code,
                    TeacherProfile.designation,
                    TeacherProfile.qualification,
                    TeacherProfile.specialization,
                    TeacherProfile.employment_type,
                    TeacherProfile.joining_date,
                )
                .join(User, User.id == TeacherProfile.user_id)
                .where(TeacherProfile.organization_id == user.organization_id)
                .order_by(User.full_name)
            )
        ).all()
        return _csv(
            rows,
            ["Name", "Employee code", "Designation", "Qualification",
             "Subject", "Employment type", "Joining date"],
            f"board-return-staff-{org.slug}-{today}.csv",
        )

    if part == "enrolment":
        enrolment = await _enrolment(db, user.organization_id)
        rows = [
            (entry["class_name"], entry["male"], entry["female"], entry["other"], entry["total"])
            for entry in enrolment["classes"]
        ]
        rows.append((
            "Total",
            enrolment["by_gender"]["male"],
            enrolment["by_gender"]["female"],
            enrolment["by_gender"]["other"],
            enrolment["totals"]["total"],
        ))
        return _csv(
            rows,
            ["Class", "Boys", "Girls", "Other", "Total"],
            f"board-return-enrolment-{org.slug}-{today}.csv",
        )

    raise HTTPException(status_code=422, detail="part must be school, staff or enrolment")
