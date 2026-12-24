from datetime import datetime, date
from typing import List, Optional, Dict, Any, Literal
from pydantic import BaseModel, EmailStr, Field


# ---------------- Auth & Organization ----------------
class RegisterSchoolRequest(BaseModel):
    school_name: str = Field(..., min_length=2, max_length=150)
    desired_subdomain: Optional[str] = None
    custom_domain: Optional[str] = Field(default=None, max_length=255)
    admin_name: str = Field(..., min_length=2, max_length=100)
    admin_email: EmailStr
    admin_password: str = Field(..., min_length=6)
    institution_type: Optional[str] = "k12_school"  # k12_school, college, university
    phone: Optional[str] = None
    board_affiliation: Optional[str] = Field(default=None, max_length=100)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str
    # Sent on the second step, when the account has two-factor sign-in turned on.
    mfa_code: Optional[str] = None


class ChangePasswordRequest(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)


class ForgotPasswordRequest(BaseModel):
    email: EmailStr = Field(max_length=150)


class ResetPasswordRequest(BaseModel):
    token: str = Field(min_length=10, max_length=2000)
    new_password: str = Field(min_length=8, max_length=128)


class SwitchCampusRequest(BaseModel):
    campus_id: int


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    refresh_token: Optional[str] = None
    user: Dict[str, Any]
    organization: Dict[str, Any]
    campuses: List[Dict[str, Any]] = []


class OrganizationOut(BaseModel):
    id: int
    name: str
    slug: str
    custom_domain: Optional[str] = None
    dns_verified: bool = False
    dns_verification_token: Optional[str] = None
    dns_verified_at: Optional[datetime] = None
    institution_type: str
    board_affiliation: Optional[str]
    email: Optional[str]
    phone: Optional[str]
    address: Optional[str]
    logo_url: Optional[str]
    website: Optional[str]
    timezone: str
    currency: str
    subscription_status: str
    created_at: datetime

    class Config:
        from_attributes = True


class DomainUpdateRequest(BaseModel):
    custom_domain: Optional[str] = Field(default=None, max_length=255)


class OrganizationUpdate(BaseModel):
    name: Optional[str] = None
    institution_type: Optional[str] = None
    board_affiliation: Optional[str] = None
    email: Optional[str] = None
    phone: Optional[str] = None
    address: Optional[str] = None
    logo_url: Optional[str] = None
    website: Optional[str] = None
    timezone: Optional[str] = None
    currency: Optional[str] = None


# ---------------- Campuses, Academic Years & Shifts ----------------
class ShiftCreate(BaseModel):
    name: str  # Morning Shift, Evening Super-30 Batch
    code: Optional[str] = None
    shift_type: Optional[str] = "regular"  # morning, afternoon, evening, weekend, crash_batch
    start_time: str  # "08:00"
    end_time: str  # "13:30"
    campus_id: Optional[int] = None
    description: Optional[str] = None


class ShiftUpdate(BaseModel):
    name: Optional[str] = None
    code: Optional[str] = None
    shift_type: Optional[str] = None
    start_time: Optional[str] = None
    end_time: Optional[str] = None
    description: Optional[str] = None
    is_active: Optional[bool] = None


class ShiftOut(BaseModel):
    id: int
    name: str
    code: Optional[str]
    shift_type: str
    start_time: str
    end_time: str
    campus_id: Optional[int]
    description: Optional[str]
    is_active: bool

    class Config:
        from_attributes = True


class CampusCreate(BaseModel):
    name: str
    code: Optional[str] = None
    address: Optional[str] = None
    phone: Optional[str] = None
    is_main: bool = False


class CampusOut(BaseModel):
    id: int
    name: str
    code: Optional[str]
    address: Optional[str]
    phone: Optional[str]
    is_main: bool
    is_active: bool

    class Config:
        from_attributes = True


class AcademicYearCreate(BaseModel):
    name: str  # e.g. "2026-2027"
    start_date: date
    end_date: date
    is_current: bool = False


class AcademicYearOut(BaseModel):
    id: int
    name: str
    start_date: date
    end_date: date
    is_current: bool

    class Config:
        from_attributes = True


# ---------------- Classes & Rooms ----------------
class ClassRoomCreate(BaseModel):
    room_number: str
    building: Optional[str] = "Main Wing"
    capacity: int = 40
    room_type: Optional[str] = "classroom"


class ClassRoomOut(BaseModel):
    id: int
    room_number: str
    building: Optional[str]
    capacity: int
    room_type: str

    class Config:
        from_attributes = True


class SchoolClassCreate(BaseModel):
    name: str  # Grade 10, or BSc Computer Science - Sem 1
    section: str = "A"
    programme_id: Optional[int] = None
    semester_number: Optional[int] = None
    wing: str = "school"
    campus_id: Optional[int] = None
    shift_id: Optional[int] = None
    academic_year_id: Optional[int] = None
    room_id: Optional[int] = None
    class_teacher_id: Optional[int] = None
    capacity: int = 45


class SchoolClassOut(BaseModel):
    id: int
    name: str
    section: str
    programme_id: Optional[int] = None
    semester_number: Optional[int] = None
    wing: Optional[str] = "school"
    campus_id: Optional[int]
    academic_year_id: Optional[int] = None
    shift_id: Optional[int] = None
    shift_name: Optional[str] = None
    room_id: Optional[int]
    class_teacher_id: Optional[int]
    capacity: int

    class Config:
        from_attributes = True


# ---------------- Students & Teachers ----------------
class StudentCreate(BaseModel):
    full_name: str
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    class_id: Optional[int] = None
    shift_id: Optional[int] = None
    roll_number: Optional[str] = None
    admission_number: Optional[str] = None
    dob: Optional[date] = None
    gender: Optional[str] = "other"
    blood_group: Optional[str] = None
    phone: Optional[str] = None
    parent_name: Optional[str] = None
    parent_phone: Optional[str] = None
    parent_email: Optional[EmailStr] = None
    parent_password: Optional[str] = Field(default=None, min_length=6, max_length=128)
    address: Optional[str] = None


class StudentEnroll(BaseModel):
    class_id: int
    shift_id: Optional[int] = None
    roll_number: Optional[str] = None
    admission_number: Optional[str] = None


class StudentUpdate(BaseModel):
    full_name: Optional[str] = None
    dob: Optional[date] = None
    gender: Optional[str] = None
    blood_group: Optional[str] = None
    address: Optional[str] = None
    class_id: Optional[int] = None
    shift_id: Optional[int] = None
    roll_number: Optional[str] = None
    phone: Optional[str] = None
    parent_name: Optional[str] = None
    parent_phone: Optional[str] = None
    parent_email: Optional[EmailStr] = None
    parent_password: Optional[str] = Field(default=None, min_length=6, max_length=128)
    status: Optional[str] = None


class StudentOut(BaseModel):
    id: int
    user_id: int
    full_name: str
    email: str
    class_id: Optional[int]
    class_name: Optional[str] = None
    shift_id: Optional[int] = None
    shift_name: Optional[str] = None
    roll_number: Optional[str]
    admission_number: Optional[str]
    dob: Optional[date]
    gender: Optional[str]
    blood_group: Optional[str]
    address: Optional[str] = None
    phone: Optional[str]
    parent_name: Optional[str]
    parent_phone: Optional[str]
    parent_email: Optional[str] = None
    parent_user_id: Optional[int] = None
    is_class_leader: Optional[bool] = False
    status: str

    class Config:
        from_attributes = True


class TeacherCreate(BaseModel):
    full_name: str
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    phone: Optional[str] = None
    department_id: Optional[int] = None
    shift_id: Optional[int] = None
    employee_code: Optional[str] = None
    qualification: Optional[str] = None
    specialization: Optional[str] = None
    designation: Optional[str] = "Senior Faculty"
    employment_type: Optional[str] = "permanent"  # permanent, visiting_lecturer, adjunct, tutor
    max_weekly_hours: Optional[float] = Field(default=24.0, ge=0, le=168)
    hourly_rate: Optional[float] = Field(default=0.0, ge=0)


class TeacherUpdate(BaseModel):
    full_name: Optional[str] = Field(default=None, min_length=1, max_length=255)
    phone: Optional[str] = None
    department_id: Optional[int] = None
    shift_id: Optional[int] = None
    employee_code: Optional[str] = None
    qualification: Optional[str] = None
    specialization: Optional[str] = None
    designation: Optional[str] = None
    employment_type: Optional[str] = None
    max_weekly_hours: Optional[float] = Field(default=None, ge=0, le=168)
    hourly_rate: Optional[float] = Field(default=None, ge=0)


class TeacherOut(BaseModel):
    id: int
    user_id: int
    full_name: str
    email: str
    phone: Optional[str]
    department_id: Optional[int]
    department_name: Optional[str] = None
    shift_id: Optional[int] = None
    shift_name: Optional[str] = None
    employee_code: Optional[str]
    qualification: Optional[str]
    specialization: Optional[str]
    designation: Optional[str]
    employment_type: Optional[str] = "permanent"
    max_weekly_hours: Optional[float] = 24.0
    hourly_rate: Optional[float] = 0.0

    class Config:
        from_attributes = True


# ---------------- Subjects & Timetable ----------------
SubjectColorKey = Literal["blue", "teal", "green", "amber", "rose", "violet", "slate"]


class SubjectCreate(BaseModel):
    name: str
    code: Optional[str] = None
    class_id: Optional[int] = None
    credits: float = 1.0
    teacher_id: Optional[int] = None
    syllabus_description: Optional[str] = None
    color_key: Optional[SubjectColorKey] = None


class SubjectOut(BaseModel):
    id: int
    name: str
    code: Optional[str]
    class_id: Optional[int]
    class_name: Optional[str] = None
    credits: float
    teacher_id: Optional[int]
    teacher_name: Optional[str] = None
    syllabus_description: Optional[str]
    color_key: Optional[SubjectColorKey] = None

    class Config:
        from_attributes = True


class TimetableSlotCreate(BaseModel):
    class_id: int
    subject_id: Optional[int] = None
    shift_id: Optional[int] = None
    teacher_id: Optional[int] = None
    room_id: Optional[int] = None
    day_of_week: int  # 0=Monday ... 5=Saturday
    period_number: int  # 1 to 8
    start_time: str  # "09:00"
    end_time: str  # "09:45"
    slot_type: str = "regular"  # regular, leisure


class TimetableSlotOut(BaseModel):
    id: int
    class_id: int
    class_name: Optional[str] = None
    subject_id: Optional[int] = None
    subject_name: Optional[str] = None
    subject_color_key: Optional[SubjectColorKey] = None
    supports_update: bool = False
    shift_id: Optional[int] = None
    shift_name: Optional[str] = None
    teacher_id: Optional[int] = None
    teacher_name: Optional[str] = None
    room_id: Optional[int] = None
    room_number: Optional[str] = None
    day_of_week: int
    period_number: int
    start_time: str
    end_time: str
    slot_type: str = "regular"

    class Config:
        from_attributes = True


# ---------------- Attendance ----------------
class StudentAttendanceItem(BaseModel):
    student_id: int
    status: str = "present"  # present, absent, late, excused
    remarks: Optional[str] = None


class BatchAttendanceRequest(BaseModel):
    class_id: int
    date: date
    attendances: List[StudentAttendanceItem]
    # Only used by institutions that mark attendance per period.
    period: Optional[int] = None


class StudentAttendanceOut(BaseModel):
    id: int
    student_id: int
    period: Optional[int] = None
    student_name: Optional[str] = None
    roll_number: Optional[str] = None
    class_id: int
    date: date
    status: str
    remarks: Optional[str]

    class Config:
        from_attributes = True


# ---------------- LMS Coursework & Assignments ----------------
class AssignmentCreate(BaseModel):
    class_id: int
    subject_id: int
    title: str
    description: Optional[str] = None
    due_date: datetime
    max_marks: float = 100.0
    attachment_url: Optional[str] = None


class AssignmentOut(BaseModel):
    id: int
    class_id: int
    class_name: Optional[str] = None
    subject_id: int
    subject_name: Optional[str] = None
    teacher_id: int
    teacher_name: Optional[str] = None
    title: str
    description: Optional[str]
    due_date: datetime
    max_marks: float
    created_at: datetime
    submissions_count: Optional[int] = 0

    class Config:
        from_attributes = True


class SubmissionCreate(BaseModel):
    content: Optional[str] = None
    file_url: Optional[str] = None


class GradeSubmissionRequest(BaseModel):
    marks_awarded: float
    feedback: Optional[str] = None


class SubmissionOut(BaseModel):
    id: int
    assignment_id: int
    student_id: int
    student_name: Optional[str] = None
    roll_number: Optional[str] = None
    submitted_at: datetime
    content: Optional[str]
    file_url: Optional[str]
    marks_awarded: Optional[float]
    feedback: Optional[str]
    status: str

    class Config:
        from_attributes = True


# ---------------- Examinations ----------------
class ExamCreate(BaseModel):
    name: str
    exam_type: Optional[str] = "term"
    start_date: date
    end_date: date
    academic_year_id: Optional[int] = None


class ExamScheduleCreate(BaseModel):
    exam_id: int
    class_id: int
    subject_id: int
    exam_date: date
    start_time: str
    end_time: str
    max_marks: float = 100.0
    passing_marks: float = 35.0


class ExamUpdate(BaseModel):
    name: Optional[str] = Field(None, min_length=1, max_length=120)
    exam_type: Optional[str] = None
    start_date: Optional[date] = None
    end_date: Optional[date] = None
    academic_year_id: Optional[int] = None


class ExamScheduleUpdate(BaseModel):
    class_id: Optional[int] = None
    subject_id: Optional[int] = None
    exam_date: Optional[date] = None
    start_time: Optional[str] = None
    end_time: Optional[str] = None
    max_marks: Optional[float] = None
    passing_marks: Optional[float] = None


class ExamOut(BaseModel):
    id: int
    name: str
    exam_type: str
    start_date: date
    end_date: date
    is_published: bool

    class Config:
        from_attributes = True


class GradeEntry(BaseModel):
    student_id: int
    marks_obtained: float
    grade_letter: Optional[str] = "A"
    remarks: Optional[str] = None


class BatchGradeRequest(BaseModel):
    exam_schedule_id: int
    grades: List[GradeEntry]


class StudentGradeOut(BaseModel):
    id: int
    exam_schedule_id: int
    subject_name: Optional[str] = None
    student_id: int
    student_name: Optional[str] = None
    marks_obtained: float
    grade_letter: str
    remarks: Optional[str]

    class Config:
        from_attributes = True


# ---------------- Fees & Payments ----------------
class FeeCategoryCreate(BaseModel):
    name: str
    description: Optional[str] = None


class FeeInvoiceCreate(BaseModel):
    student_id: int
    title: str = "Term Fee Invoice"
    total_amount: float
    due_date: date
    tax_rate: float = 0.0
    gstin: Optional[str] = None
    place_of_supply: Optional[str] = None


class FeeInstallmentIn(BaseModel):
    due_date: date
    amount: float = Field(gt=0)


class FeeInstallmentPlan(BaseModel):
    installments: List[FeeInstallmentIn]


class FeeConcessionCreate(BaseModel):
    student_id: int
    invoice_id: Optional[int] = None
    kind: str = "amount"  # amount or percent
    value: float = Field(gt=0)
    reason: Optional[str] = None


class FeeRefundCreate(BaseModel):
    payment_id: int
    amount: float = Field(gt=0)
    reason: Optional[str] = None


class LateFeeRuleIn(BaseModel):
    grace_days: int = Field(default=7, ge=0, le=365)
    kind: str = "amount"  # amount or percent
    value: float = Field(default=0.0, ge=0)
    max_amount: Optional[float] = Field(default=None, ge=0)
    is_active: bool = True


class FeePaymentCreate(BaseModel):
    invoice_id: int
    amount: float
    payment_method: str = "upi"  # cash, upi, card, netbanking, razorpay
    transaction_reference: Optional[str] = None


class FeeInvoiceOut(BaseModel):
    id: int
    student_id: int
    student_name: Optional[str] = None
    roll_number: Optional[str] = None
    invoice_number: str
    title: str
    total_amount: float
    paid_amount: float
    late_fee: Optional[float] = 0.0
    days_overdue: Optional[int] = 0
    tax_rate: Optional[float] = 0.0
    tax_amount: Optional[float] = 0.0
    due_date: date
    status: str
    created_at: datetime

    class Config:
        from_attributes = True


class FeePaymentOut(BaseModel):
    id: int
    invoice_id: int
    amount: float
    payment_method: str
    receipt_number: str
    transaction_reference: Optional[str]
    paid_at: datetime

    class Config:
        from_attributes = True


# ---------------- Library ----------------
class LibraryBookCreate(BaseModel):
    title: str
    author: str
    isbn: Optional[str] = None
    category: Optional[str] = "General"
    total_copies: int = 5
    rack_number: Optional[str] = None


class LibraryBookOut(BaseModel):
    id: int
    title: str
    author: str
    isbn: Optional[str]
    category: str
    total_copies: int
    available_copies: int
    rack_number: Optional[str]

    class Config:
        from_attributes = True


class BookIssueRequest(BaseModel):
    book_id: int
    user_id: int
    due_date: date


class ReturnBookRequest(BaseModel):
    fine_amount: float = 0.0


# ---------------- Notices & Chat ----------------
class NoticeCreate(BaseModel):
    title: str
    content: str
    target_audience: Optional[str] = "all"  # all, teachers, students, parents
    priority: Optional[str] = "normal"  # normal, high, urgent
    attachment_url: Optional[str] = None


class NoticeOut(BaseModel):
    id: int
    title: str
    content: str
    target_audience: str
    priority: str
    attachment_url: Optional[str]
    created_at: datetime
    publisher_name: Optional[str] = None

    class Config:
        from_attributes = True


class ChatMessageCreate(BaseModel):
    recipient_id: Optional[int] = None
    channel: Optional[str] = "general"
    message: str


class ChatMessageOut(BaseModel):
    id: int
    sender_id: int
    sender_name: Optional[str] = None
    recipient_id: Optional[int]
    channel: str
    message: str
    created_at: datetime

    class Config:
        from_attributes = True


# ---------------- Roles ----------------
class RoleCreate(BaseModel):
    name: str
    key: str
    description: Optional[str] = ""
    permissions: List[str] = []


class RoleUpdate(BaseModel):
    name: Optional[str] = None
    description: Optional[str] = None
    permissions: Optional[List[str]] = None


class RoleOut(BaseModel):
    id: int
    name: str
    key: str
    description: Optional[str]
    permissions: List[str]
    is_system: bool

    class Config:
        from_attributes = True
