from datetime import datetime, date, timezone
from sqlalchemy import (
    Column, Integer, String, Float, Boolean, DateTime, Date, Text,
    ForeignKey, JSON, UniqueConstraint, Index
)
from sqlalchemy.orm import relationship
from app.core.db import Base


def utcnow():
    return datetime.now(timezone.utc)


class Plan(Base):
    __tablename__ = "plans"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), nullable=False)
    slug = Column(String(60), unique=True, nullable=False, index=True)
    description = Column(Text, default="")
    monthly_price = Column(Float, default=0.0)
    annual_price = Column(Float, default=0.0)
    currency = Column(String(10), default="INR")
    features = Column(JSON, default=list)
    limits = Column(JSON, default=dict)  # {"max_students": 500, "max_campuses": 2, "max_storage_gb": 20}
    is_popular = Column(Boolean, default=False)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Organization(Base):
    """Educational Institution / School / College / University."""
    __tablename__ = "organizations"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(150), nullable=False)
    slug = Column(String(64), unique=True, nullable=False, index=True)
    custom_domain = Column(String(255), unique=True, nullable=True, index=True)
    dns_verified = Column(Boolean, default=False)
    dns_verification_token = Column(String(64), nullable=True)
    dns_verified_at = Column(DateTime(timezone=True), nullable=True)
    institution_type = Column(String(50), default="k12_school")  # k12_school, college, university, institute
    board_affiliation = Column(String(100), nullable=True)  # CBSE, ICSE, Cambridge, IB, State Board, University
    email = Column(String(150), nullable=True)
    phone = Column(String(40), nullable=True)
    address = Column(Text, nullable=True)
    logo_url = Column(String(500), nullable=True)
    website = Column(String(200), nullable=True)
    timezone = Column(String(64), default="Asia/Kolkata")
    currency = Column(String(10), default="INR")

    plan_id = Column(Integer, ForeignKey("plans.id"), nullable=True)
    subscription_status = Column(String(30), default="trial")  # trial, active, expired, cancelled
    trial_ends_at = Column(DateTime(timezone=True), nullable=True)
    subscription_ends_at = Column(DateTime(timezone=True), nullable=True)

    theme_config = Column(JSON, default=lambda: {"primaryColor": "#4f46e5", "mode": "light"})
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    plan = relationship("Plan")
    campuses = relationship("Campus", back_populates="organization", cascade="all, delete-orphan")


class SubscriptionPayment(Base):
    __tablename__ = "subscription_payments"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    plan_id = Column(Integer, ForeignKey("plans.id"), nullable=False)
    amount = Column(Float, nullable=False)
    currency = Column(String(10), default="INR")
    billing_cycle = Column(String(20), default="monthly")
    razorpay_order_id = Column(String(120), nullable=True)
    razorpay_payment_id = Column(String(120), unique=True, nullable=True)
    status = Column(String(30), default="pending")  # pending, captured, failed
    paid_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    plan = relationship("Plan")


class Campus(Base):
    """Campuses or Branches of an Educational Institution."""
    __tablename__ = "campuses"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(150), nullable=False)
    code = Column(String(30), nullable=True)
    address = Column(Text, nullable=True)
    phone = Column(String(40), nullable=True)
    is_main = Column(Boolean, default=False)
    is_active = Column(Boolean, default=True)
    # Which wing this campus runs: school (classes, sections, academic year) or
    # college (programmes, semesters, sections optional). An institution can run both.
    wing = Column(String(20), default="school")
    created_at = Column(DateTime(timezone=True), default=utcnow)

    organization = relationship("Organization", back_populates="campuses")


class AcademicYear(Base):
    """Academic Year / Session (e.g. 2026-2027)."""
    __tablename__ = "academic_years"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(50), nullable=False)  # e.g. "2026-2027"
    start_date = Column(Date, nullable=False)
    end_date = Column(Date, nullable=False)
    is_current = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Role(Base):
    __tablename__ = "roles"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(80), nullable=False)
    key = Column(String(50), nullable=False)
    description = Column(String(255), default="")
    permissions = Column(JSON, default=list)
    is_system = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    __table_args__ = (
        UniqueConstraint("organization_id", "key", name="uq_eduflow_roles_org_key"),
    )


class Department(Base):
    """Academic Department (e.g., Mathematics, Computer Science, Humanities)."""
    __tablename__ = "departments"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    name = Column(String(100), nullable=False)
    code = Column(String(20), nullable=True)
    description = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Shift(Base):
    """Academic / Batch Shift (Morning, Regular/Afternoon, Evening, Weekend)."""
    __tablename__ = "shifts"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    name = Column(String(80), nullable=False)  # Morning Shift, Evening Super-30 Batch
    code = Column(String(30), nullable=True)  # MORN, EVE, WKD
    shift_type = Column(String(40), default="regular")  # morning, afternoon, evening, weekend, crash_batch
    start_time = Column(String(10), nullable=False)  # "08:00"
    end_time = Column(String(10), nullable=False)  # "13:30"
    description = Column(Text, nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    organization = relationship("Organization")
    campus = relationship("Campus")


class ClassRoom(Base):
    """Rooms, Lecture Halls, Laboratories."""
    __tablename__ = "class_rooms"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    room_number = Column(String(40), nullable=False)
    building = Column(String(80), default="Main Wing")
    capacity = Column(Integer, default=40)
    room_type = Column(String(40), default="classroom")  # classroom, lab, library, auditorium
    created_at = Column(DateTime(timezone=True), default=utcnow)


class SchoolClass(Base):
    """Class & Section (e.g. Grade 10 - Section A)."""
    __tablename__ = "school_classes"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    academic_year_id = Column(Integer, ForeignKey("academic_years.id"), nullable=True)
    name = Column(String(80), nullable=False)  # Grade 10
    section = Column(String(20), default="A")  # A, B, C
    room_id = Column(Integer, ForeignKey("class_rooms.id"), nullable=True)
    shift_id = Column(Integer, ForeignKey("shifts.id"), nullable=True)
    class_teacher_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    capacity = Column(Integer, default=45)
    # College wing only: the programme this class belongs to and its semester.
    # Both stay null for a school class, which is what keeps the school path identical.
    programme_id = Column(Integer, ForeignKey("programmes.id"), nullable=True)
    semester_number = Column(Integer, nullable=True)
    wing = Column(String(20), default="school")
    created_at = Column(DateTime(timezone=True), default=utcnow)

    shift = relationship("Shift")
    campus = relationship("Campus", foreign_keys=[campus_id])
    academic_year = relationship("AcademicYear", foreign_keys=[academic_year_id])
    room = relationship("ClassRoom", foreign_keys=[room_id])
    class_teacher = relationship("User", foreign_keys=[class_teacher_id])


class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    role_id = Column(Integer, ForeignKey("roles.id"), nullable=False)
    email = Column(String(150), nullable=False, index=True)
    hashed_password = Column(String(255), nullable=False)
    full_name = Column(String(120), nullable=False)
    phone = Column(String(40), nullable=True)
    avatar_url = Column(String(500), nullable=True)
    user_type = Column(String(30), default="staff")  # owner, principal, teacher, student, parent, staff
    is_platform_admin = Column(Boolean, default=False)
    is_active = Column(Boolean, default=True)
    # Two-factor sign-in: the shared secret an authenticator app holds, and one-time
    # recovery codes kept as hashes. Enforced only once the first code is confirmed.
    mfa_secret = Column(String(64), nullable=True)
    mfa_enabled = Column(Boolean, default=False)
    mfa_recovery_codes = Column(JSON, default=list)
    mfa_enabled_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    organization = relationship("Organization")
    role = relationship("Role")
    campus = relationship("Campus")

    __table_args__ = (
        UniqueConstraint("organization_id", "email", name="uq_eduflow_users_org_email"),
    )


class StudentProfile(Base):
    """Detailed profile of an enrolled student."""
    __tablename__ = "student_profiles"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, unique=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    shift_id = Column(Integer, ForeignKey("shifts.id"), nullable=True)
    roll_number = Column(String(30), nullable=True)
    admission_number = Column(String(40), nullable=True, index=True)
    admission_date = Column(Date, default=date.today)
    dob = Column(Date, nullable=True)
    gender = Column(String(20), default="other")  # male, female, other
    blood_group = Column(String(10), nullable=True)
    emergency_contact = Column(String(40), nullable=True)
    parent_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    parent_name = Column(String(120), nullable=True)
    parent_phone = Column(String(40), nullable=True)
    parent_email = Column(String(150), nullable=True)
    address = Column(Text, nullable=True)
    medical_notes = Column(Text, nullable=True)
    status = Column(String(30), default="active")  # active, graduated, suspended, withdrawn
    # One class leader per section; the endpoint enforces it.
    is_class_leader = Column(Boolean, default=False)

    user = relationship("User", foreign_keys=[user_id])
    school_class = relationship("SchoolClass", foreign_keys=[class_id])
    shift = relationship("Shift", foreign_keys=[shift_id])


class BackupRun(Base):
    """A database backup that was taken, and whether its restore was proved.

    Platform-level, not per school: the dump is of the whole database. `restore_checked`
    is the field that matters, because a copy nobody restored is a copy nobody knows works.
    """
    __tablename__ = "backup_runs"

    id = Column(Integer, primary_key=True, index=True)
    kind = Column(String(20), default="manual")  # scheduled, manual
    status = Column(String(20), default="ok")  # ok, failed
    started_at = Column(DateTime(timezone=True), default=utcnow)
    finished_at = Column(DateTime(timezone=True), nullable=True)
    size_bytes = Column(Integer, nullable=True)
    sha256 = Column(String(64), nullable=True)
    location = Column(String(300), nullable=True)
    restore_checked = Column(Boolean, default=False)
    note = Column(String(500), nullable=True)
    recorded_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Guardian(Base):
    """A parent or guardian as their own record, shared by every child they cover."""
    __tablename__ = "guardians"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    full_name = Column(String(120), nullable=False)
    relation = Column(String(20), default="guardian")  # father, mother, guardian, other
    phone = Column(String(40), nullable=False)
    email = Column(String(150), nullable=True)
    occupation = Column(String(120), nullable=True)
    address = Column(String(400), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StudentGuardian(Base):
    """Which adult is responsible for which child, and who the school calls first."""
    __tablename__ = "student_guardians"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    guardian_id = Column(Integer, ForeignKey("guardians.id"), nullable=False, index=True)
    is_primary = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    __table_args__ = (
        UniqueConstraint("student_id", "guardian_id", name="uq_eduflow_student_guardian"),
    )


class TeacherProfile(Base):
    """Detailed profile of a faculty member."""
    __tablename__ = "teacher_profiles"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, unique=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    department_id = Column(Integer, ForeignKey("departments.id"), nullable=True)
    shift_id = Column(Integer, ForeignKey("shifts.id"), nullable=True)
    employee_code = Column(String(40), nullable=True, index=True)
    qualification = Column(String(150), nullable=True)  # M.Sc, Ph.D, B.Ed
    specialization = Column(String(120), nullable=True)
    joining_date = Column(Date, default=date.today)
    designation = Column(String(80), default="Senior Faculty")
    employment_type = Column(String(40), default="permanent")  # permanent, visiting_lecturer, adjunct, tutor
    max_weekly_hours = Column(Float, default=24.0)
    hourly_rate = Column(Float, default=0.0)

    user = relationship("User")
    department = relationship("Department")
    shift = relationship("Shift")


class Subject(Base):
    """Academic Course / Subject."""
    __tablename__ = "subjects"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    name = Column(String(100), nullable=False)  # Mathematics, Physics
    code = Column(String(30), nullable=True)  # MATH101
    credits = Column(Float, default=1.0)
    teacher_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    syllabus_description = Column(Text, nullable=True)
    color_key = Column(String(16), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    teacher = relationship("User", foreign_keys=[teacher_id])
    school_class = relationship("SchoolClass", foreign_keys=[class_id])


class TimetableSlot(Base):
    """Weekly Period Timetable Slot."""
    __tablename__ = "timetable_slots"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=True)
    shift_id = Column(Integer, ForeignKey("shifts.id"), nullable=True)
    teacher_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    room_id = Column(Integer, ForeignKey("class_rooms.id"), nullable=True)
    day_of_week = Column(Integer, nullable=False)  # 0=Monday, 1=Tuesday, ... 5=Saturday
    period_number = Column(Integer, nullable=False)  # 1 to 8
    start_time = Column(String(10), nullable=False)  # "09:00"
    end_time = Column(String(10), nullable=False)  # "09:45"
    slot_type = Column(String(20), default="regular")  # regular, leisure
    created_at = Column(DateTime(timezone=True), default=utcnow)

    subject = relationship("Subject")
    teacher = relationship("User")
    room = relationship("ClassRoom")
    shift = relationship("Shift")


class Substitution(Base):
    """Cover for an absent teacher: who takes which period, and whether the class was told."""
    __tablename__ = "teacher_substitutions"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    cover_date = Column(Date, nullable=False, index=True)
    timetable_slot_id = Column(Integer, ForeignKey("timetable_slots.id"), nullable=True)
    absent_teacher_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    substitute_teacher_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=True)
    period_number = Column(Integer, nullable=True)
    start_time = Column(String(10), nullable=True)
    end_time = Column(String(10), nullable=True)
    reason = Column(String(200), nullable=True)
    status = Column(String(20), default="arranged")  # arranged, covered, cancelled
    notified = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StudentAttendance(Base):
    """Daily or Period Attendance."""
    __tablename__ = "student_attendances"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=False)
    date = Column(Date, nullable=False, default=date.today)
    status = Column(String(20), default="present")  # present, absent, late, excused
    remarks = Column(String(255), nullable=True)
    # Only set when the institution marks attendance per period.
    period = Column(Integer, nullable=True)
    marked_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    student = relationship("StudentProfile")

    __table_args__ = (
        # One row per student per day in daily mode, and per period in period mode.
        UniqueConstraint(
            "student_id", "date", "period", name="uq_eduflow_student_attendance_day_period"
        ),
    )


class StaffAttendance(Base):
    """Faculty & Support Staff Attendance."""
    __tablename__ = "staff_attendances"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    date = Column(Date, nullable=False, default=date.today)
    staff_category = Column(String(30), default="teaching")  # teaching, support
    shift_name = Column(String(80), nullable=True)
    check_in = Column(DateTime(timezone=True), nullable=True)
    check_out = Column(DateTime(timezone=True), nullable=True)
    status = Column(String(20), default="present")  # present, absent, half_day, late, leave, on_duty
    total_hours = Column(Float, default=0.0)
    remarks = Column(String(255), nullable=True)
    marked_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    user = relationship("User", foreign_keys=[user_id])

    __table_args__ = (
        UniqueConstraint("user_id", "date", name="uq_eduflow_staff_attendance_date"),
    )


class Assignment(Base):
    """LMS Coursework & Homework."""
    __tablename__ = "assignments"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=False)
    teacher_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    title = Column(String(180), nullable=False)
    description = Column(Text, nullable=True)
    due_date = Column(DateTime(timezone=True), nullable=False)
    max_marks = Column(Float, default=100.0)
    attachment_url = Column(String(500), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    subject = relationship("Subject")
    teacher = relationship("User")
    school_class = relationship("SchoolClass")


class AssignmentSubmission(Base):
    """Student Homework Submission."""
    __tablename__ = "assignment_submissions"

    id = Column(Integer, primary_key=True, index=True)
    assignment_id = Column(Integer, ForeignKey("assignments.id"), nullable=False)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False)
    submitted_at = Column(DateTime(timezone=True), default=utcnow)
    content = Column(Text, nullable=True)
    file_url = Column(String(500), nullable=True)
    marks_awarded = Column(Float, nullable=True)
    feedback = Column(Text, nullable=True)
    status = Column(String(20), default="submitted")  # submitted, graded, late

    assignment = relationship("Assignment")
    student = relationship("StudentProfile")


class Exam(Base):
    """Examination (Midterm, Board Exams, Unit Tests)."""
    __tablename__ = "exams"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    academic_year_id = Column(Integer, ForeignKey("academic_years.id"), nullable=True)
    name = Column(String(120), nullable=False)  # Midterm Examinations 2026
    exam_type = Column(String(40), default="term")  # term, unit, final, quiz
    start_date = Column(Date, nullable=False)
    end_date = Column(Date, nullable=False)
    is_published = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class ExamSchedule(Base):
    """Exam Subject Date & Timing."""
    __tablename__ = "exam_schedules"

    id = Column(Integer, primary_key=True, index=True)
    exam_id = Column(Integer, ForeignKey("exams.id"), nullable=False)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=False)
    exam_date = Column(Date, nullable=False)
    start_time = Column(String(10), nullable=False)  # "10:00"
    end_time = Column(String(10), nullable=False)  # "13:00"
    max_marks = Column(Float, default=100.0)
    passing_marks = Column(Float, default=35.0)

    exam = relationship("Exam")
    subject = relationship("Subject")
    school_class = relationship("SchoolClass")


class StudentGrade(Base):
    """Exam Marks & Report Cards."""
    __tablename__ = "student_grades"

    id = Column(Integer, primary_key=True, index=True)
    exam_schedule_id = Column(Integer, ForeignKey("exam_schedules.id"), nullable=False)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False)
    marks_obtained = Column(Float, nullable=False)
    grade_letter = Column(String(5), default="A")  # A+, A, B, C, F
    remarks = Column(String(200), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    exam_schedule = relationship("ExamSchedule")
    student = relationship("StudentProfile")


class FeeCategory(Base):
    """Fee Categories (Tuition, Lab, Transport, Library)."""
    __tablename__ = "fee_categories"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(100), nullable=False)
    description = Column(String(255), nullable=True)


class FeeStructure(Base):
    """Class Fee Schedule."""
    __tablename__ = "fee_structures"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=False)
    fee_category_id = Column(Integer, ForeignKey("fee_categories.id"), nullable=False)
    amount = Column(Float, nullable=False)
    frequency = Column(String(30), default="term")  # monthly, term, annual

    fee_category = relationship("FeeCategory")
    school_class = relationship("SchoolClass")


class FeeInvoice(Base):
    """Student Fee Challan / Invoice."""
    __tablename__ = "fee_invoices"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False)
    invoice_number = Column(String(60), nullable=False, index=True)
    title = Column(String(150), default="Term Fee Invoice")
    total_amount = Column(Float, nullable=False)
    paid_amount = Column(Float, default=0.0)
    due_date = Column(Date, nullable=False)
    status = Column(String(30), default="unpaid")  # unpaid, partial, paid, overdue
    tax_rate = Column(Float, default=0.0)          # GST percent, 0 when the fee is exempt
    tax_amount = Column(Float, default=0.0)
    gstin = Column(String(20), nullable=True)      # the institution's GSTIN at the time of billing
    place_of_supply = Column(String(80), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    student = relationship("StudentProfile")


class FeePayment(Base):
    """Fee Payment Transaction Record."""
    __tablename__ = "fee_payments"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    # Nullable: when an invoice is deleted its voided payments stay as the record,
    # with the student and invoice number copied onto the row first.
    invoice_id = Column(Integer, ForeignKey("fee_invoices.id"), nullable=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=True)
    invoice_number = Column(String(60), nullable=True)
    amount = Column(Float, nullable=False)
    payment_method = Column(String(40), default="upi")  # cash, upi, card, netbanking, cheque, razorpay
    transaction_reference = Column(String(120), nullable=True)
    receipt_number = Column(String(60), nullable=False)
    paid_at = Column(DateTime(timezone=True), default=utcnow)
    # A voided payment stays on record: who undid it, when, and why.
    voided_at = Column(DateTime(timezone=True), nullable=True)
    voided_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    void_reason = Column(String(300), nullable=True)

    invoice = relationship("FeeInvoice")


class AdmissionEnquiry(Base):
    """A walk-in, phone or web enquiry before anyone applies. Kept with an owner and
    the next date to call, so a lead does not sit in someone's notebook."""
    __tablename__ = "admission_enquiries"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_name = Column(String(120), nullable=False)
    guardian_name = Column(String(120), nullable=True)
    phone = Column(String(40), nullable=True)
    email = Column(String(150), nullable=True)
    source = Column(String(40), default="walk_in")  # walk_in, phone, web, referral, event
    interested_class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    status = Column(String(30), default="new")  # new, contacted, visit, applied, admitted, lost
    owner_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    next_follow_up = Column(Date, nullable=True)
    notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class AdmissionApplication(Base):
    """An application to join. It carries the decision, the score and the seat, and
    stays on record whether or not the child is admitted."""
    __tablename__ = "admission_applications"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    application_number = Column(String(40), nullable=False, index=True)
    student_name = Column(String(120), nullable=False)
    date_of_birth = Column(Date, nullable=True)
    guardian_name = Column(String(120), nullable=True)
    phone = Column(String(40), nullable=True)
    email = Column(String(150), nullable=True)
    class_applied_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    academic_year = Column(String(20), nullable=True)
    quota = Column(String(30), default="general")  # general, management, sports, staff, rte
    status = Column(String(30), default="submitted")  # submitted, test, interview, offered, admitted, rejected
    score = Column(Float, nullable=True)
    decision_note = Column(String(300), nullable=True)
    seat_status = Column(String(20), default="none")  # none, allotted, waitlisted, declined
    enquiry_id = Column(Integer, ForeignKey("admission_enquiries.id"), nullable=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

class House(Base):
    """A house within the institution (sporting or pastoral), with the teacher in charge."""
    __tablename__ = "houses"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    name = Column(String(80), nullable=False)
    colour = Column(String(30), nullable=True)
    in_charge_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class HouseMembership(Base):
    __tablename__ = "house_memberships"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    house_id = Column(Integer, ForeignKey("houses.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Club(Base):
    """A club or society, with the teacher in charge."""
    __tablename__ = "clubs"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    name = Column(String(120), nullable=False)
    description = Column(String(300), nullable=True)
    in_charge_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class ClubMembership(Base):
    __tablename__ = "club_memberships"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    club_id = Column(Integer, ForeignKey("clubs.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    role = Column(String(30), default="member")  # member, captain, secretary
    created_at = Column(DateTime(timezone=True), default=utcnow)


class TransportRoute(Base):
    """A school bus route: where it starts, where it ends, and the stops between."""
    __tablename__ = "transport_routes"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    name = Column(String(120), nullable=False)
    code = Column(String(30), nullable=True)
    start_point = Column(String(150), nullable=True)
    end_point = Column(String(150), nullable=True)
    # The transport fee head: what a rider on this route pays each month.
    monthly_fee = Column(Float, default=0)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class TransportStop(Base):
    __tablename__ = "transport_stops"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    route_id = Column(Integer, ForeignKey("transport_routes.id"), nullable=False, index=True)
    name = Column(String(120), nullable=False)
    sequence = Column(Integer, default=1)
    pickup_time = Column(String(10), nullable=True)   # HH:MM
    drop_time = Column(String(10), nullable=True)
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    monthly_fee = Column(Float, nullable=True)   # overrides the route fee for this stop


class TransportVehicle(Base):
    __tablename__ = "transport_vehicles"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    route_id = Column(Integer, ForeignKey("transport_routes.id"), nullable=True)
    registration = Column(String(30), nullable=False)
    capacity = Column(Integer, default=40)
    driver_name = Column(String(120), nullable=True)
    driver_phone = Column(String(40), nullable=True)
    attendant_name = Column(String(120), nullable=True)
    is_active = Column(Boolean, default=True)


class TransportAssignment(Base):
    """A student's place on a route: which stop, which bus, and in which direction."""
    __tablename__ = "transport_assignments"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    route_id = Column(Integer, ForeignKey("transport_routes.id"), nullable=False)
    stop_id = Column(Integer, ForeignKey("transport_stops.id"), nullable=True)
    vehicle_id = Column(Integer, ForeignKey("transport_vehicles.id"), nullable=True)
    direction = Column(String(20), default="both")  # pickup, drop, both
    created_at = Column(DateTime(timezone=True), default=utcnow)


class TransportDevice(Base):
    """A bus tracker or gate reader: the token it posts with, and when it was last heard from.

    Only the hash of the token is stored. The raw token is shown once, when it is made.
    """
    __tablename__ = "transport_devices"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    vehicle_id = Column(Integer, ForeignKey("transport_vehicles.id"), nullable=True, index=True)
    label = Column(String(120), nullable=False)
    kind = Column(String(30), default="tracker")  # tracker, gate_reader
    token_hash = Column(String(80), nullable=False, index=True)
    token_hint = Column(String(12), nullable=True)  # last 4 characters, so a school can tell tokens apart
    last_seen_at = Column(DateTime(timezone=True), nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class TransportPosition(Base):
    """One fix from a bus: where it was, when, and whether a tracker or a person sent it."""
    __tablename__ = "transport_positions"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    vehicle_id = Column(Integer, ForeignKey("transport_vehicles.id"), nullable=False, index=True)
    device_id = Column(Integer, ForeignKey("transport_devices.id"), nullable=True)
    latitude = Column(Float, nullable=False)
    longitude = Column(Float, nullable=False)
    speed_kph = Column(Float, nullable=True)
    heading_deg = Column(Float, nullable=True)
    accuracy_m = Column(Float, nullable=True)
    recorded_at = Column(DateTime(timezone=True), nullable=False, index=True)
    source = Column(String(20), default="tracker")  # tracker, staff
    marked_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class TransportBoarding(Base):
    """A rider's place on one trip: boarded, dropped, absent, or not seen at all.

    A gate reader can write these later with its token; until then staff mark them by hand.
    """
    __tablename__ = "transport_boardings"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    route_id = Column(Integer, ForeignKey("transport_routes.id"), nullable=False, index=True)
    vehicle_id = Column(Integer, ForeignKey("transport_vehicles.id"), nullable=True)
    stop_id = Column(Integer, ForeignKey("transport_stops.id"), nullable=True)
    trip_date = Column(Date, nullable=False, index=True)
    direction = Column(String(10), default="pickup")  # pickup, drop
    status = Column(String(20), default="boarded")  # boarded, dropped, absent
    source = Column(String(20), default="staff")  # staff, reader
    device_id = Column(Integer, ForeignKey("transport_devices.id"), nullable=True)
    marked_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    marked_at = Column(DateTime(timezone=True), default=utcnow)

    __table_args__ = (
        UniqueConstraint(
            "student_id", "trip_date", "direction", name="uq_transport_boarding_trip"
        ),
    )


class HostelBlock(Base):
    """A hostel block, with its warden and who it houses."""
    __tablename__ = "hostel_blocks"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    name = Column(String(120), nullable=False)
    warden_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    gender = Column(String(20), nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class HostelRoom(Base):
    __tablename__ = "hostel_rooms"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    block_id = Column(Integer, ForeignKey("hostel_blocks.id"), nullable=False, index=True)
    room_number = Column(String(20), nullable=False)
    floor = Column(String(20), nullable=True)
    capacity = Column(Integer, default=2)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class HostelBed(Base):
    __tablename__ = "hostel_beds"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    room_id = Column(Integer, ForeignKey("hostel_rooms.id"), nullable=False, index=True)
    bed_number = Column(String(20), nullable=False)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=True)
    status = Column(String(20), default="free")


class HostelOutPass(Base):
    __tablename__ = "hostel_out_passes"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    from_date = Column(Date, nullable=False)
    to_date = Column(Date, nullable=False)
    reason = Column(String(300), nullable=True)
    status = Column(String(20), default="requested")
    approved_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class MessPlan(Base):
    __tablename__ = "mess_plans"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(120), nullable=False)
    monthly_amount = Column(Float, default=0.0)
    meals = Column(String(200), nullable=True)
    is_active = Column(Boolean, default=True)


class MessSubscription(Base):
    __tablename__ = "mess_subscriptions"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    plan_id = Column(Integer, ForeignKey("mess_plans.id"), nullable=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class MessReader(Base):
    """A mess counter reader: the token it posts with, and when it was last heard from.

    Only the hash of the token is stored; the raw token is shown once, when it is made.
    """
    __tablename__ = "mess_readers"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    plan_id = Column(Integer, ForeignKey("mess_plans.id"), nullable=False, index=True)
    label = Column(String(120), nullable=False)
    token_hash = Column(String(80), nullable=False, index=True)
    token_hint = Column(String(12), nullable=True)
    last_seen_at = Column(DateTime(timezone=True), nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class MessMealAttendance(Base):
    """Who ate which meal on which day, on which mess plan.

    Staff mark it by hand today; a counter reader can post the same rows later with its
    token. One row per student, day and meal, so a correction replaces the status.
    """
    __tablename__ = "mess_meal_attendance"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    plan_id = Column(Integer, ForeignKey("mess_plans.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    meal_date = Column(Date, nullable=False, index=True)
    meal = Column(String(30), nullable=False)  # breakfast, lunch, dinner or a plan's own label
    status = Column(String(20), default="served")  # served, absent
    source = Column(String(20), default="staff")  # staff, reader
    reader_id = Column(Integer, ForeignKey("mess_readers.id"), nullable=True)
    marked_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    marked_at = Column(DateTime(timezone=True), default=utcnow)

    __table_args__ = (
        UniqueConstraint("student_id", "meal_date", "meal", name="uq_mess_meal_attendance"),
    )


class DisciplineIncident(Base):
    """A behaviour or discipline record against a student, with what was done about it."""
    __tablename__ = "discipline_incidents"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    incident_date = Column(Date, default=date.today)
    category = Column(String(60), nullable=True)  # lateness, uniform, behaviour, bullying, damage
    severity = Column(String(20), default="minor")  # minor, moderate, serious
    description = Column(String(600), nullable=True)
    action_taken = Column(String(300), nullable=True)
    reported_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    status = Column(String(20), default="open")  # open, closed
    created_at = Column(DateTime(timezone=True), default=utcnow)


class VisitorPass(Base):
    """A visitor at the gate: who came, why, who they came to see, and when they left."""
    __tablename__ = "visitor_passes"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    visitor_name = Column(String(120), nullable=False)
    phone = Column(String(40), nullable=True)
    purpose = Column(String(200), nullable=True)
    host_name = Column(String(120), nullable=True)
    badge_number = Column(String(30), nullable=True)
    check_in = Column(DateTime(timezone=True), default=utcnow)
    check_out = Column(DateTime(timezone=True), nullable=True)
    status = Column(String(20), default="in")  # in, out
    created_at = Column(DateTime(timezone=True), default=utcnow)


class PTMSlot(Base):
    """A parent-teacher meeting slot: one teacher, one student, one time."""
    __tablename__ = "ptm_slots"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    teacher_user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False)
    meeting_date = Column(Date, nullable=False)
    start_time = Column(String(10), nullable=False)  # HH:MM
    end_time = Column(String(10), nullable=False)
    status = Column(String(20), default="requested")  # requested, confirmed, completed, cancelled
    notes = Column(String(300), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Survey(Base):
    """A feedback survey for parents, students or staff."""
    __tablename__ = "surveys"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    title = Column(String(150), nullable=False)
    audience = Column(String(20), default="parents")  # parents, students, staff
    questions = Column(JSON, default=list)  # ["How was the term?", ...]
    is_open = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class SurveyResponse(Base):
    __tablename__ = "survey_responses"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    survey_id = Column(Integer, ForeignKey("surveys.id"), nullable=False, index=True)
    respondent_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    answers = Column(JSON, default=dict)  # {"0": "Very good", "1": "4"}
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Programme(Base):
    """A college programme (course of study) with its semesters. School wings never use this."""
    __tablename__ = "programmes"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    name = Column(String(150), nullable=False)
    code = Column(String(30), nullable=True)
    degree_type = Column(String(40), nullable=True)
    duration_semesters = Column(Integer, default=6)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StudentTermResult(Base):
    """The pass/fail/debarred outcome for one student for one term or year. A student
    held back here is not promoted, and the promotion run says why."""
    __tablename__ = "student_term_results"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    academic_year = Column(String(30), nullable=True)
    term_label = Column(String(40), nullable=True)
    result = Column(String(20), nullable=False, default="pass")
    reason = Column(String(300), nullable=True)
    recorded_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class FeeInstallment(Base):
    """One scheduled instalment of an invoice. The invoice stays the source of truth
    for what is owed; instalments say when each part falls due."""
    __tablename__ = "fee_installments"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    invoice_id = Column(Integer, ForeignKey("fee_invoices.id"), nullable=False, index=True)
    seq = Column(Integer, nullable=False, default=1)
    due_date = Column(Date, nullable=False)
    amount = Column(Float, nullable=False)
    status = Column(String(20), default="pending")  # pending, paid
    paid_at = Column(DateTime(timezone=True), nullable=True)

    invoice = relationship("FeeInvoice")


class FeeConcession(Base):
    """A scholarship, discount or waiver. Approved concessions reduce the invoice
    they are attached to, and stay on record with who approved them."""
    __tablename__ = "fee_concessions"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    invoice_id = Column(Integer, ForeignKey("fee_invoices.id"), nullable=True)
    kind = Column(String(20), nullable=False, default="amount")  # amount, percent
    value = Column(Float, nullable=False)
    reason = Column(String(250), nullable=True)
    status = Column(String(20), default="approved")  # pending, approved, rejected
    approved_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    applied_amount = Column(Float, default=0.0)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class FeeRefund(Base):
    """Money given back against a recorded payment. The payment stays; the refund
    says how much came back and why."""
    __tablename__ = "fee_refunds"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    payment_id = Column(Integer, ForeignKey("fee_payments.id"), nullable=False, index=True)
    invoice_id = Column(Integer, ForeignKey("fee_invoices.id"), nullable=False)
    amount = Column(Float, nullable=False)
    reason = Column(String(250), nullable=True)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class LateFeeRule(Base):
    """One rule per institution: what an overdue invoice is charged, and after how long."""
    __tablename__ = "late_fee_rules"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, unique=True)
    grace_days = Column(Integer, default=7)
    kind = Column(String(20), default="amount")  # amount, percent
    value = Column(Float, default=0.0)
    max_amount = Column(Float, nullable=True)
    is_active = Column(Boolean, default=True)


class BookReservation(Base):
    """A reader waiting for a book. Ready when a copy is free and nobody is ahead."""
    __tablename__ = "book_reservations"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    book_id = Column(Integer, ForeignKey("library_books.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    status = Column(String(20), default="waiting")  # waiting, ready, cancelled, fulfilled
    created_at = Column(DateTime(timezone=True), default=utcnow)


class LibraryBook(Base):
    """Library Books Catalogue."""
    __tablename__ = "library_books"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    title = Column(String(200), nullable=False)
    author = Column(String(120), nullable=False)
    isbn = Column(String(40), nullable=True, index=True)
    category = Column(String(80), default="General")
    total_copies = Column(Integer, default=5)
    available_copies = Column(Integer, default=5)
    rack_number = Column(String(40), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class BookIssue(Base):
    """Book Issue & Return Circulation."""
    __tablename__ = "book_issues"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    book_id = Column(Integer, ForeignKey("library_books.id"), nullable=False)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)  # student or teacher
    issue_date = Column(Date, default=date.today)
    due_date = Column(Date, nullable=False)
    return_date = Column(Date, nullable=True)
    fine_amount = Column(Float, default=0.0)
    renewals = Column(Integer, default=0)
    status = Column(String(30), default="issued")  # issued, returned, overdue

    book = relationship("LibraryBook")
    user = relationship("User")


class Notice(Base):
    """School Bulletin & Announcements."""
    __tablename__ = "notices"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    title = Column(String(200), nullable=False)
    content = Column(Text, nullable=False)
    target_audience = Column(String(30), default="all")  # all, teachers, students, parents
    priority = Column(String(20), default="normal")  # normal, high, urgent
    attachment_url = Column(String(500), nullable=True)
    published_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    publisher = relationship("User", foreign_keys=[published_by])


class ChatMessage(Base):
    """Direct & Campus Chat Messaging."""
    __tablename__ = "chat_messages"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    sender_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    recipient_id = Column(Integer, ForeignKey("users.id"), nullable=True)  # Null if channel
    channel = Column(String(60), default="general")  # general, teachers, grade10
    message = Column(Text, nullable=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    sender = relationship("User", foreign_keys=[sender_id])


class ActivityLog(Base):
    """Audit Trail."""
    __tablename__ = "activity_logs"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    action = Column(String(100), nullable=False)
    entity_type = Column(String(60), nullable=True)
    entity_id = Column(Integer, nullable=True)
    details = Column(JSON, default=dict)
    ip_address = Column(String(60), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)



class SchoolInvite(Base):
    """Single-use invite for a school owner to set their own password. Only a hash of the token is stored."""
    __tablename__ = "school_invites"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    token_hash = Column(String(64), unique=True, nullable=False, index=True)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    used_at = Column(DateTime(timezone=True), nullable=True)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StaffSalaryStructure(Base):
    """Salary structure and payout bank details for teaching & support staff."""
    __tablename__ = "staff_salary_structures"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    staff_category = Column(String(30), default="teaching")  # teaching, support
    designation = Column(String(100), nullable=True)
    basic_salary = Column(Float, default=0.0)
    hra = Column(Float, default=0.0)
    allowances = Column(JSON, default=dict)  # {"transport": 1500, "medical": 1000}
    deductions = Column(JSON, default=dict)  # {"pf": 1800, "tds": 500}
    hourly_rate = Column(Float, default=0.0)
    bank_name = Column(String(100), nullable=True)
    bank_account_last4 = Column(String(10), nullable=True)
    ifsc_code = Column(String(20), nullable=True)
    payment_mode = Column(String(30), default="bank_transfer")  # bank_transfer, upi, cash, cheque
    is_active = Column(Boolean, default=True)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    user = relationship("User")

    __table_args__ = (
        UniqueConstraint("organization_id", "user_id", name="uq_eduflow_salary_org_user"),
    )


class SalaryPayslip(Base):
    """Monthly generated payslip and disbursement record for teaching & support staff."""
    __tablename__ = "salary_payslips"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    month = Column(String(7), nullable=False, index=True)  # "YYYY-MM"
    staff_category = Column(String(30), default="teaching")
    working_days = Column(Integer, default=26)
    present_days = Column(Float, default=26.0)
    paid_leave_days = Column(Float, default=0.0)
    unpaid_leave_days = Column(Float, default=0.0)
    basic_amount = Column(Float, default=0.0)
    allowances_total = Column(Float, default=0.0)
    gross_salary = Column(Float, default=0.0)
    deductions_total = Column(Float, default=0.0)
    leave_deduction = Column(Float, default=0.0)
    net_salary = Column(Float, default=0.0)
    breakdown = Column(JSON, default=dict)
    status = Column(String(20), default="draft")  # draft, approved, paid
    payment_reference = Column(String(120), nullable=True)
    paid_at = Column(DateTime(timezone=True), nullable=True)
    approved_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    remarks = Column(String(255), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    user = relationship("User", foreign_keys=[user_id])

    __table_args__ = (
        UniqueConstraint("organization_id", "user_id", "month", name="uq_eduflow_payslip_org_user_month"),
    )


class LeavePolicy(Base):
    """Leave types, annual quotas, and approval workflow depth per institution."""
    __tablename__ = "leave_policies"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(80), nullable=False)  # Casual Leave, Sick Leave, Medical Leave, Study Leave
    code = Column(String(20), nullable=False)  # CL, SL, ML
    applies_to = Column(String(20), default="all")  # staff, student, all
    annual_quota = Column(Integer, default=12)
    requires_approval_levels = Column(Integer, default=1)  # 1=single step, 2=two-step escalation
    is_paid = Column(Boolean, default=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    __table_args__ = (
        UniqueConstraint("organization_id", "code", name="uq_eduflow_leave_policy_org_code"),
    )


class LeaveRequest(Base):
    """Leave requests & multi-step approval workflow for students, teachers, and support staff."""
    __tablename__ = "leave_requests"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    applicant_user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=True, index=True)
    applicant_type = Column(String(30), default="teacher")  # student, teacher, support_staff
    leave_type = Column(String(40), nullable=False)  # CL, SL, ML, etc.
    start_date = Column(Date, nullable=False)
    end_date = Column(Date, nullable=False)
    total_days = Column(Float, default=1.0)
    reason = Column(Text, nullable=False)
    attachment_url = Column(String(500), nullable=True)
    current_step = Column(Integer, default=1)
    required_steps = Column(Integer, default=1)
    status = Column(String(20), default="pending", index=True)  # pending, in_review, approved, rejected, cancelled
    final_decision_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    final_decision_at = Column(DateTime(timezone=True), nullable=True)
    decision_remarks = Column(String(300), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    applicant = relationship("User", foreign_keys=[applicant_user_id])
    student = relationship("StudentProfile", foreign_keys=[student_id])
    logs = relationship("LeaveApprovalLog", back_populates="leave_request", cascade="all, delete-orphan")


class LeaveApprovalLog(Base):
    """Step-by-step audit trail for student & staff leave approval workflows."""
    __tablename__ = "leave_approval_logs"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    leave_request_id = Column(Integer, ForeignKey("leave_requests.id"), nullable=False, index=True)
    step_number = Column(Integer, default=1)
    approver_role = Column(String(40), nullable=True)
    approver_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    action = Column(String(30), nullable=False)  # submitted, forwarded, approved, rejected, cancelled
    remarks = Column(String(300), nullable=True)
    acted_at = Column(DateTime(timezone=True), default=utcnow)

    leave_request = relationship("LeaveRequest", back_populates="logs")
    approver = relationship("User", foreign_keys=[approver_id])


class IssuedCertificate(Base):
    """Official certificates issued to students or staff with QR/serial verification."""
    __tablename__ = "issued_certificates"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    recipient_user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=True, index=True)
    certificate_type = Column(String(50), nullable=False)  # bonafide, transfer_certificate, character, study, id_card, achievement, experience_letter, salary_certificate
    certificate_number = Column(String(80), nullable=False, unique=True, index=True)
    verification_code = Column(String(64), nullable=False, unique=True, index=True)
    title = Column(String(200), nullable=False)
    purpose = Column(String(300), nullable=True)
    issued_date = Column(Date, default=date.today)
    valid_until = Column(Date, nullable=True)
    metadata_json = Column(JSON, default=dict)
    status = Column(String(20), default="issued")  # issued, revoked
    revoked_reason = Column(String(255), nullable=True)
    issued_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)

    recipient = relationship("User", foreign_keys=[recipient_user_id])
    student = relationship("StudentProfile", foreign_keys=[student_id])


class CommunicationLog(Base):
    """Auditable log for categorized Email, SMS, Voice Call, and WhatsApp dispatches."""
    __tablename__ = "communication_logs"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    channel = Column(String(20), nullable=False, index=True)  # email, sms, call, whatsapp
    category = Column(String(40), nullable=False, index=True)  # fees, attendance, exams, leaves, certificates, payroll, events, general
    recipient_name = Column(String(150), nullable=True)
    recipient_target = Column(String(255), nullable=False)  # email address or E.164/local phone
    subject_or_template = Column(String(200), nullable=True)
    message_preview = Column(Text, nullable=True)
    provider_message_id = Column(String(120), nullable=True)
    status = Column(String(30), default="queued")  # queued, sent, simulated, failed, skipped
    error_detail = Column(String(300), nullable=True)
    sent_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class CommunicationCampaign(Base):
    """Scheduled or recurring broadcast/calling campaign with calling hours & retry rules."""
    __tablename__ = "communication_campaigns"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(160), nullable=False)
    channel = Column(String(20), nullable=False, default="call")  # call, sms, whatsapp, email
    category = Column(String(40), nullable=False, default="general")
    audience = Column(String(40), nullable=False, default="parents")
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    call_mode = Column(String(30), default="one_way_tts")  # one_way_tts, one_way_audio, interactive_ai
    audio_url = Column(String(500), nullable=True)
    message_text = Column(Text, nullable=True)
    calling_hours_start = Column(String(10), default="09:00")
    calling_hours_end = Column(String(10), default="19:00")
    max_retries = Column(Integer, default=2)
    retry_interval_minutes = Column(Integer, default=30)
    status = Column(String(20), default="active")  # active, paused, cancelled, completed
    # Scheduling: when it should go out, whether it repeats, and what it has already done.
    send_at = Column(DateTime(timezone=True), nullable=True)
    repeat = Column(String(20), default="none")     # none, daily, weekly, monthly
    ends_on = Column(DateTime(timezone=True), nullable=True)
    last_run_at = Column(DateTime(timezone=True), nullable=True)
    run_count = Column(Integer, default=0)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class CommunicationOptOut(Base):
    """Do-Not-Call / Do-Not-Disturb opt-out registry per institution."""
    __tablename__ = "communication_opt_outs"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    target = Column(String(255), nullable=False, index=True)  # phone or email
    channel = Column(String(20), default="all")  # all, call, sms, whatsapp, email
    reason = Column(String(255), nullable=True)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StudentPromotion(Base):
    """Immutable audit record of a student moving class.

    Written by the promotion, transfer and academic-year roll-over flows. Rows
    are never updated or deleted, so a student's class history survives later
    edits and later promotions.
    """
    __tablename__ = "student_promotions"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    from_class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    to_class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    from_academic_year_id = Column(Integer, ForeignKey("academic_years.id"), nullable=True)
    to_academic_year_id = Column(Integer, ForeignKey("academic_years.id"), nullable=True)
    exam_id = Column(Integer, ForeignKey("exams.id"), nullable=True)
    # class_promotion, single_promotion, transfer, rollover
    promotion_type = Column(String(30), nullable=False, default="single_promotion")
    reason = Column(String(255), nullable=True)
    remarks = Column(Text, nullable=True)
    roll_number_before = Column(String(30), nullable=True)
    roll_number_after = Column(String(30), nullable=True)
    batch_id = Column(String(64), nullable=True, index=True)
    promoted_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    promoted_at = Column(DateTime(timezone=True), default=utcnow)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class SchoolEvent(Base):
    """Holidays, custom holidays, sports events and cultural activities."""
    __tablename__ = "school_events"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    campus_id = Column(Integer, ForeignKey("campuses.id"), nullable=True)
    academic_year_id = Column(Integer, ForeignKey("academic_years.id"), nullable=True)
    title = Column(String(150), nullable=False)
    description = Column(Text, nullable=True)
    # holiday, custom_holiday, sports, cultural, exam, meeting, other
    event_type = Column(String(30), nullable=False, default="other")
    start_date = Column(Date, nullable=False, index=True)
    end_date = Column(Date, nullable=True)
    start_time = Column(String(10), nullable=True)
    end_time = Column(String(10), nullable=True)
    all_day = Column(Boolean, default=True)
    audience = Column(String(20), default="all")  # all, staff, students, parents
    location = Column(String(200), nullable=True)
    is_published = Column(Boolean, default=True)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)
    updated_at = Column(DateTime(timezone=True), default=utcnow)


class InstitutionSettings(Base):
    """Per-institution switches.

    Every column defaults to how EduFlow behaves today, so an institution that
    never opens this screen keeps exactly the behaviour it already had.
    """
    __tablename__ = "institution_settings"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, unique=True, index=True)
    # Which wings this institution runs. School only by default, so today's
    # institutions keep exactly the behaviour they have.
    school_wing_enabled = Column(Boolean, default=True, nullable=False)
    college_wing_enabled = Column(Boolean, default=False, nullable=False)
    # year: classes and an academic year (school). semester: programmes and semesters (college).
    term_model = Column(String(20), default="year", nullable=False)
    # daily: one mark per student per day (today's behaviour). period: a mark per timetable period.
    attendance_mode = Column(String(20), default="daily", nullable=False)
    # percentage: marks out of the exam total (today). letter: letter grades. gpa: grade points.
    grading_scheme = Column(String(20), default="percentage", nullable=False)
    # monthly: invoices raised month by month (today). quarterly, term, annual.
    fee_cycle = Column(String(20), default="monthly", nullable=False)
    # two_term: today's default. three_term, annual.
    academic_year_structure = Column(String(20), default="two_term", nullable=False)
    # after_publish: marks are visible once results are published (today). always, hidden.
    marks_visibility = Column(String(20), default="after_publish", nullable=False)
    # One switch per major action for the notification matrix: {"fee_invoice_raised": true, ...}
    notification_toggles = Column(JSON, default=dict)
    # Who hears about what, on which channels, at what severity: {event: {roles, channels, severity}}
    notification_policy = Column(JSON, default=dict)
    # Online fee payment. Off unless the school turns it on and adds its own keys.
    payments_enabled = Column(Boolean, default=False, nullable=False)
    razorpay_key_id = Column(String(120), nullable=True)
    razorpay_key_secret = Column(String(255), nullable=True)
    razorpay_webhook_secret = Column(String(255), nullable=True)
    # Role editing is on for every school; a school can still turn it off for itself.
    custom_roles_enabled = Column(Boolean, default=True, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    updated_by = Column(Integer, ForeignKey("users.id"), nullable=True)


class UdiseProfile(Base):
    """A school's UDISE+ profile and physical facilities, one row per institution.

    Follows the UDISE+ Data Capture Format 2025-26. Only the fields EduFlow can
    hold and export are here; the per-student and per-teacher DCF tables are not.
    """
    __tablename__ = "udise_profiles"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, unique=True, index=True)

    udise_code = Column(String(20), nullable=True)
    state = Column(String(120), nullable=True)
    district = Column(String(120), nullable=True)
    block = Column(String(120), nullable=True)
    location_type = Column(String(10), nullable=True)  # rural, urban
    rural_block = Column(String(120), nullable=True)
    village = Column(String(120), nullable=True)
    gram_panchayat = Column(String(120), nullable=True)
    urban_local_body = Column(String(120), nullable=True)
    ward_name = Column(String(120), nullable=True)
    address = Column(String(400), nullable=True)
    pin_code = Column(String(10), nullable=True)
    crc_name = Column(String(120), nullable=True)
    assembly_constituency = Column(String(120), nullable=True)
    parliamentary_constituency = Column(String(120), nullable=True)
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)

    std_code = Column(String(10), nullable=True)
    landline = Column(String(20), nullable=True)
    mobile = Column(String(20), nullable=True)
    email = Column(String(150), nullable=True)
    website = Column(String(200), nullable=True)

    hos_type = Column(String(60), nullable=True)
    hos_name = Column(String(120), nullable=True)
    hos_mobile = Column(String(20), nullable=True)
    hos_email = Column(String(150), nullable=True)

    management_group = Column(String(40), nullable=True)
    management_code = Column(Integer, nullable=True)
    school_category = Column(Integer, nullable=True)  # DCF 1.16 code
    is_pm_shri = Column(Boolean, nullable=True)
    year_established = Column(Integer, nullable=True)
    board = Column(String(40), nullable=True)
    affiliation_number = Column(String(60), nullable=True)
    medium_of_instruction = Column(String(60), nullable=True)
    shift_school = Column(Boolean, nullable=True)
    residential = Column(String(60), nullable=True)

    # Section 2: physical facilities.
    building_status = Column(String(40), nullable=True)
    building_blocks = Column(Integer, nullable=True)
    classrooms_total = Column(Integer, nullable=True)
    classrooms_good = Column(Integer, nullable=True)
    classrooms_minor_repair = Column(Integer, nullable=True)
    classrooms_major_repair = Column(Integer, nullable=True)
    classrooms_dilapidated = Column(Integer, nullable=True)
    classrooms_under_construction = Column(Integer, nullable=True)
    boundary_wall = Column(String(40), nullable=True)
    electricity = Column(String(20), nullable=True)  # yes, no, not_functional
    solar_panel = Column(String(20), nullable=True)
    toilets_boys = Column(Integer, nullable=True)
    toilets_boys_functional = Column(Integer, nullable=True)
    toilets_girls = Column(Integer, nullable=True)
    toilets_girls_functional = Column(Integer, nullable=True)
    toilets_cwsn = Column(Integer, nullable=True)
    drinking_water = Column(String(20), nullable=True)
    library = Column(Boolean, nullable=True)
    ict_lab = Column(Boolean, nullable=True)
    computers_total = Column(Integer, nullable=True)
    internet = Column(Boolean, nullable=True)
    playground = Column(Boolean, nullable=True)
    ramp = Column(Boolean, nullable=True)
    furniture_for_all = Column(Boolean, nullable=True)
    notes = Column(String(1000), nullable=True)

    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    updated_by = Column(Integer, ForeignKey("users.id"), nullable=True)


class DocumentRequirement(Base):
    """One line of an institution's admission document checklist."""
    __tablename__ = "document_requirements"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(120), nullable=False)
    description = Column(Text, nullable=True)
    is_required = Column(Boolean, default=True)
    # Days after admission by which the document is expected.
    due_days = Column(Integer, nullable=True)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StudentDocument(Base):
    """One student's copy of a checklist item: pending, received, verified or rejected."""
    __tablename__ = "student_documents"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    requirement_id = Column(Integer, ForeignKey("document_requirements.id"), nullable=True)
    name = Column(String(120), nullable=False)
    # pending | received | verified | rejected
    status = Column(String(20), nullable=False, default="pending")
    file_name = Column(String(255), nullable=True)
    file_url = Column(String(500), nullable=True)
    due_date = Column(Date, nullable=True)
    rejection_reason = Column(Text, nullable=True)
    uploaded_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    uploaded_at = Column(DateTime(timezone=True), nullable=True)
    verified_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    verified_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)
class Vacancy(Base):
    """A post the school is recruiting for."""
    __tablename__ = "vacancies"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    title = Column(String(120), nullable=False)
    department_id = Column(Integer, ForeignKey("departments.id"), nullable=True)
    subjects = Column(String(200), nullable=True)
    qualification = Column(String(150), nullable=True)
    positions = Column(Integer, default=1)
    description = Column(String(1000), nullable=True)
    opens_on = Column(Date, nullable=True)
    closes_on = Column(Date, nullable=True)
    status = Column(String(20), default="open")  # open, closed, on_hold
    created_at = Column(DateTime(timezone=True), default=utcnow)


class Applicant(Base):
    """Someone who applied for a vacancy, and where they got to."""
    __tablename__ = "applicants"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    vacancy_id = Column(Integer, ForeignKey("vacancies.id"), nullable=False, index=True)
    full_name = Column(String(120), nullable=False)
    phone = Column(String(40), nullable=False)
    email = Column(String(150), nullable=True)
    qualification = Column(String(150), nullable=True)
    experience_years = Column(Float, nullable=True)
    # applied | shortlisted | interviewed | offered | hired | rejected
    status = Column(String(20), default="applied")
    notes = Column(String(600), nullable=True)
    hired_user_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StaffDocument(Base):
    """One document held on file for a member of staff: a contract, a certificate, a check.

    `expires_on` is what makes the reminder possible: a police verification or a
    medical certificate that lapses is a compliance failure, not a filing detail.
    """
    __tablename__ = "staff_documents"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    kind = Column(String(30), nullable=False, default="contract")
    title = Column(String(150), nullable=False)
    issued_on = Column(Date, nullable=True)
    expires_on = Column(Date, nullable=True)
    notes = Column(String(600), nullable=True)
    file_name = Column(String(255), nullable=True)
    file_url = Column(String(500), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class EventSchoolInvite(Base):
    """One school inviting another to an event, or recording an outside school.

    Isolation is per invite: the partner sees only this row and the host event's
    details, never the host school's other events.
    """
    __tablename__ = "event_school_invites"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    event_id = Column(Integer, ForeignKey("school_events.id"), nullable=False, index=True)
    partner_organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=True, index=True)
    # Free text for a school that does not use EduFlow.
    partner_name = Column(String(150), nullable=True)
    # invited | accepted | declined. An outside school is recorded as accepted.
    status = Column(String(20), nullable=False, default="invited")
    participants_count = Column(Integer, nullable=True)
    notes = Column(Text, nullable=True)
    invited_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    invited_at = Column(DateTime(timezone=True), default=utcnow)
    responded_at = Column(DateTime(timezone=True), nullable=True)


class PaymentOrder(Base):
    """One attempt to pay one invoice online.

    The invoice stays unpaid until the provider confirms the payment.
    """
    __tablename__ = "payment_orders"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    invoice_id = Column(Integer, ForeignKey("fee_invoices.id"), nullable=False, index=True)
    provider = Column(String(30), nullable=False, default="razorpay")
    provider_order_id = Column(String(120), nullable=True, index=True)
    provider_payment_id = Column(String(120), nullable=True)
    amount = Column(Float, nullable=False)
    currency = Column(String(10), nullable=False, default="INR")
    # created | paid | failed | cancelled
    status = Column(String(20), nullable=False, default="created")
    receipt = Column(String(60), nullable=True)
    failure_reason = Column(Text, nullable=True)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)
    paid_at = Column(DateTime(timezone=True), nullable=True)


class SavedReport(Base):
    """A report filter set a school keeps: the same rows come back in one click."""
    __tablename__ = "saved_reports"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(120), nullable=False)
    report_type = Column(String(40), nullable=False)  # students, invoices, payments, attendance
    filters = Column(JSON, default=dict)              # class_id, status, start, end, method, voided
    is_shared = Column(Boolean, default=False)        # visible to the whole institution
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class ApiKey(Base):
    """A key a school's own integration uses instead of a person's login.

    Only the hash is stored; the key itself is shown once when it is created. A key
    acts as the person who created it, so its reach is their permissions.
    """
    __tablename__ = "api_keys"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(120), nullable=False)
    prefix = Column(String(24), nullable=False)      # the first few characters, for recognition
    key_hash = Column(String(64), nullable=False, index=True)
    created_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)
    last_used_at = Column(DateTime(timezone=True), nullable=True)
    revoked_at = Column(DateTime(timezone=True), nullable=True)


class Webhook(Base):
    """An endpoint the school wants told when something happens."""
    __tablename__ = "webhooks"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    url = Column(String(500), nullable=False)
    events = Column(JSON, default=list)
    secret = Column(String(80), nullable=True)       # signs each request
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)
    last_fired_at = Column(DateTime(timezone=True), nullable=True)
    last_status = Column(Integer, nullable=True)
    last_error = Column(String(300), nullable=True)


class InventoryItem(Base):
    """Something the school owns: lab kit, computers, furniture, sports gear, books."""
    __tablename__ = "inventory_items"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(150), nullable=False)
    category = Column(String(60), default="general", index=True)
    quantity = Column(Float, default=0)          # what the school has, out or on the shelf
    unit = Column(String(20), default="unit")
    location = Column(String(120), nullable=True)
    purchase_date = Column(String(20), nullable=True)
    unit_cost = Column(Float, default=0)
    supplier = Column(String(150), nullable=True)
    reorder_level = Column(Float, default=0)     # at or below this, the item is flagged to buy
    status = Column(String(20), default="in_store")  # in_store, in_use, damaged, disposed
    notes = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class InventoryIssue(Base):
    """Stock handed out and not yet back. An open issue is what is off the shelf."""
    __tablename__ = "inventory_issues"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    item_id = Column(Integer, ForeignKey("inventory_items.id"), nullable=False, index=True)
    quantity = Column(Float, nullable=False)
    issued_to_type = Column(String(20), default="staff")  # student, staff, department, class
    issued_to_id = Column(Integer, nullable=True)
    issued_to_name = Column(String(150), nullable=True)
    notes = Column(Text, nullable=True)
    issued_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    issued_at = Column(DateTime(timezone=True), default=utcnow)
    returned_at = Column(DateTime(timezone=True), nullable=True)


class AttendanceCorrection(Base):
    """A request to fix a wrong attendance mark, with who asked, who decided and why."""
    __tablename__ = "attendance_corrections"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    attendance_id = Column(Integer, ForeignKey("student_attendances.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False)
    class_id = Column(Integer, ForeignKey("school_classes.id"), nullable=True)
    att_date = Column(Date, nullable=True)
    old_status = Column(String(20), nullable=False)
    new_status = Column(String(20), nullable=False)
    reason = Column(String(300), nullable=False)
    status = Column(String(20), default="pending")   # pending, approved, rejected
    requested_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    requested_at = Column(DateTime(timezone=True), default=utcnow)
    reviewed_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    reviewed_at = Column(DateTime(timezone=True), nullable=True)
    review_note = Column(String(300), nullable=True)


class FeeReminderLog(Base):
    """Every reminder sent about an overdue invoice, so nobody is chased twice in a day."""
    __tablename__ = "fee_reminder_logs"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    invoice_id = Column(Integer, ForeignKey("fee_invoices.id"), nullable=True, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=True)
    channel = Column(String(20), default="email")   # email, sms, whatsapp, call, in_person
    note = Column(String(300), nullable=True)
    sent_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    sent_at = Column(DateTime(timezone=True), default=utcnow)


class GradeScale(Base):
    """A grade scale a school sets itself: bands of percentage, a letter and points each."""
    __tablename__ = "grade_scales"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(80), nullable=False)
    board = Column(String(60), nullable=True)
    pass_percent = Column(Float, default=35)
    bands = Column(JSON, default=list)     # [{min_percent, max_percent, grade, points}]
    is_default = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class RevaluationRequest(Base):
    """A request to look at a mark again, with the old value kept and the decision on record."""
    __tablename__ = "revaluation_requests"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    exam_id = Column(Integer, ForeignKey("exams.id"), nullable=False, index=True)
    exam_schedule_id = Column(Integer, ForeignKey("exam_schedules.id"), nullable=False)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    old_marks = Column(Float, nullable=True)
    new_marks = Column(Float, nullable=True)
    reason = Column(String(300), nullable=False)
    status = Column(String(20), default="pending")   # pending, approved, rejected
    requested_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    requested_at = Column(DateTime(timezone=True), default=utcnow)
    reviewed_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    reviewed_at = Column(DateTime(timezone=True), nullable=True)
    review_note = Column(String(300), nullable=True)


class StudentHealthRecord(Base):
    """Immunisation, allergies, clinic visits and counselling notes, kept per student.

    A confidential record is only shown to staff who manage student records.
    """
    __tablename__ = "student_health_records"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    kind = Column(String(30), nullable=False)   # immunisation, allergy, condition, clinic_visit, counselling, note
    recorded_on = Column(Date, nullable=True)
    title = Column(String(150), nullable=False)
    details = Column(Text, nullable=True)
    follow_up_on = Column(Date, nullable=True)
    is_confidential = Column(Boolean, default=False)
    recorded_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class StudentAward(Base):
    """Something a student won: a prize, a medal, a place at a competition."""
    __tablename__ = "student_awards"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    student_id = Column(Integer, ForeignKey("student_profiles.id"), nullable=False, index=True)
    title = Column(String(150), nullable=False)
    category = Column(String(30), default="other")  # academic, sports, cultural, service, other
    level = Column(String(30), default="school")    # school .. international
    awarded_on = Column(Date, nullable=True)
    description = Column(String(500), nullable=True)
    awarded_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class SportsMatch(Base):
    """A fixture the school played, with the result and who was in the squad."""
    __tablename__ = "sports_matches"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    sport = Column(String(60), nullable=False)
    team = Column(String(80), nullable=True)
    opponent = Column(String(120), nullable=False)
    played_on = Column(Date, nullable=True)
    venue = Column(String(120), nullable=True)
    result = Column(String(20), default="won")   # won, lost, drawn, cancelled
    score_for = Column(Integer, nullable=True)
    score_against = Column(Integer, nullable=True)
    squad = Column(JSON, default=list)           # student profile ids
    notes = Column(String(500), nullable=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class ChatRead(Base):
    """A read receipt: this person opened this message at this time."""
    __tablename__ = "chat_reads"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    message_id = Column(Integer, ForeignKey("chat_messages.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    read_at = Column(DateTime(timezone=True), default=utcnow)


class BellSchedule(Base):
    """When each period rings, per shift, with the school default."""
    __tablename__ = "bell_schedules"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(80), nullable=False)
    shift_id = Column(Integer, ForeignKey("shifts.id"), nullable=True)
    periods = Column(JSON, default=list)   # [{seq, label, start, end}]
    is_default = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class RotationCycle(Base):
    """A week rotation (Week A and Week B, or a longer cycle) with the date it starts."""
    __tablename__ = "rotation_cycles"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    name = Column(String(80), nullable=False)
    weeks = Column(JSON, default=list)     # ["A", "B"] or ["Week 1", "Week 2"]
    starts_on = Column(Date, nullable=False)
    is_default = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow)


class DeviceToken(Base):
    """A phone that wants this person's push notifications."""
    __tablename__ = "device_tokens"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False, index=True)
    token = Column(String(4096), nullable=False, unique=True)
    platform = Column(String(20), default="android")   # android, ios, web
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow)
    last_seen_at = Column(DateTime(timezone=True), default=utcnow)


class UploadedFile(Base):
    """A file a school uploaded: a student photo, an assignment, a scanned document."""
    __tablename__ = "uploaded_files"

    id = Column(Integer, primary_key=True, index=True)
    organization_id = Column(Integer, ForeignKey("organizations.id"), nullable=False, index=True)
    uploaded_by = Column(Integer, ForeignKey("users.id"), nullable=True)
    purpose = Column(String(30), nullable=False)     # student_photo, assignment, document
    filename = Column(String(160), nullable=False)
    content_type = Column(String(120), nullable=False)
    size = Column(Integer, default=0)
    storage_key = Column(String(500), nullable=False)  # local:<key> or s3:<bucket>/<key>
    backend = Column(String(20), default="local")
    created_at = Column(DateTime(timezone=True), default=utcnow)
