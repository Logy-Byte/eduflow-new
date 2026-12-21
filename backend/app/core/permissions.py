"""
Central permission catalog for EduFlow (School, College & University Management SaaS).

Every API guard, navigation tab, and role is governed by these permission keys.
Tenants can create custom roles or adjust built-in roles; the Owner role always has full access.
"""
from typing import Dict, List

PERMISSION_GROUPS: List[Dict] = [
    {"module": "dashboard", "label": "Dashboard", "permissions": [
        {"key": "dashboard.view", "label": "View school dashboard KPIs & statistics"},
    ]},
    {"module": "students", "label": "Students & Admissions", "permissions": [
        {"key": "students.view", "label": "View student directory & profiles"},
        {"key": "students.manage", "label": "Admit, update & graduate students"},
        {"key": "students.delete", "label": "Archive / remove student records"},
    ]},
    {"module": "teachers", "label": "Faculty & Support Staff", "permissions": [
        {"key": "teachers.view", "label": "View faculty & staff directory"},
        {"key": "teachers.manage", "label": "Add, edit & assign faculty & support staff"},
    ]},
    {"module": "classes", "label": "Classes & Sections", "permissions": [
        {"key": "classes.view", "label": "View classes, sections & rooms"},
        {"key": "classes.manage", "label": "Create & organize classes & batches"},
    ]},
    {"module": "shifts", "label": "Shifts & Timing Management", "permissions": [
        {"key": "shifts.view", "label": "View academic & batch shifts"},
        {"key": "shifts.manage", "label": "Configure shifts, batch hours & faculty workload limits"},
    ]},
    {"module": "subjects", "label": "Subjects & Curriculum", "permissions": [
        {"key": "subjects.view", "label": "View subject catalog & syllabus"},
        {"key": "subjects.manage", "label": "Add / edit subjects & credit hours"},
    ]},
    {"module": "timetable", "label": "Timetable & Schedules", "permissions": [
        {"key": "timetable.view", "label": "View class & teacher timetables"},
        {"key": "timetable.manage", "label": "Build & modify weekly schedules"},
    ]},
    {"module": "attendance", "label": "Attendance Hub (Students, Teaching & Support Staff)", "permissions": [
        {"key": "attendance.view", "label": "View student, faculty & support staff attendance logs"},
        {"key": "attendance.mark", "label": "Mark daily / period / staff attendance"},
        {"key": "attendance.manage", "label": "Edit attendance records & view institutional summaries"},
    ]},
    {"module": "leaves", "label": "Leave & Approval Workflows", "permissions": [
        {"key": "leaves.view", "label": "View own or institutional leave requests"},
        {"key": "leaves.apply", "label": "Submit leave applications"},
        {"key": "leaves.approve_student", "label": "Review & approve/forward student leave workflows"},
        {"key": "leaves.approve_staff", "label": "Review & approve faculty/support staff leaves"},
        {"key": "leaves.manage", "label": "Configure leave policies & override any leave workflow"},
    ]},
    {"module": "payroll", "label": "Staff Salary & Payroll Maintenance", "permissions": [
        {"key": "payroll.view", "label": "View own or staff salary structures & payslips"},
        {"key": "payroll.manage", "label": "Configure salary structures & generate monthly payroll"},
        {"key": "payroll.approve", "label": "Approve & disburse staff salary payments"},
    ]},
    {"module": "assignments", "label": "Homework & LMS", "permissions": [
        {"key": "assignments.view", "label": "View assignments & coursework"},
        {"key": "assignments.create", "label": "Publish homework & study materials"},
        {"key": "assignments.submit", "label": "Submit completed homework (student)"},
        {"key": "assignments.grade", "label": "Review submissions & assign grades"},
    ]},
    {"module": "exams", "label": "Examinations, Results & Report Cards", "permissions": [
        {"key": "exams.view", "label": "View exam schedules, published results & report cards"},
        {"key": "exams.manage", "label": "Create exams, datesheets, publish results & grading scales"},
        {"key": "exams.grade", "label": "Enter marks & generate report cards"},
    ]},
    {"module": "certificates", "label": "Certificates & Credentials Issuing", "permissions": [
        {"key": "certificates.view", "label": "View own or issued institutional certificates"},
        {"key": "certificates.issue", "label": "Issue Transfer, Bonafide, Character & ID certificates"},
        {"key": "certificates.manage", "label": "Revoke certificates & manage certificate templates"},
    ]},
    {"module": "fees", "label": "Fees & Invoicing", "permissions": [
        {"key": "fees.view", "label": "View fee structures, invoices & payment history"},
        {"key": "fees.manage", "label": "Configure fee categories & generate dues"},
        {"key": "fees.collect", "label": "Record fee payments & print receipts"},
    ]},
    {"module": "library", "label": "Library Management", "permissions": [
        {"key": "library.view", "label": "Search library catalog & book availability"},
        {"key": "library.manage", "label": "Add / catalog books & manage racks"},
        {"key": "library.issue", "label": "Issue / return books & assess fines"},
    ]},
    {"module": "notices", "label": "Notice Board & Circulars", "permissions": [
        {"key": "notices.view", "label": "Read circulars & campus announcements"},
        {"key": "notices.manage", "label": "Publish & broadcast school notices"},
    ]},
    {"module": "communications", "label": "Multi-Channel Communications (Email, SMS & Calls)", "permissions": [
        {"key": "communications.view", "label": "View email, SMS & voice call delivery logs"},
        {"key": "communications.send", "label": "Dispatch categorized emails, SMS & voice call alerts"},
        {"key": "communications.manage", "label": "Configure communication categories & templates"},
    ]},
    {"module": "chat", "label": "Communication & Chat", "permissions": [
        {"key": "chat.use", "label": "Participate in teacher, student & parent messaging"},
        {"key": "chat.manage", "label": "Remove any message in the school's messaging"},
    ]},
    {"module": "reports", "label": "Reports & Analytics", "permissions": [
        {"key": "reports.view", "label": "Generate academic, attendance, payroll & fee reports"},
    ]},
    {"module": "campuses", "label": "Campus / Branch Operations", "permissions": [
        {"key": "campuses.view", "label": "View campus list"},
        {"key": "campuses.manage", "label": "Add & configure school campuses"},
    ]},
    {"module": "settings", "label": "Institution Settings", "permissions": [
        {"key": "settings.view", "label": "View institution configuration"},
        {"key": "settings.manage", "label": "Manage school profile, terms, DNS & roles"},
    ]},
    {"module": "promotions", "label": "Student Promotion & Year Roll-over", "permissions": [
        {"key": "promotions.view", "label": "View promotion history & preview class promotions"},
        {"key": "promotions.manage", "label": "Promote classes or students & roll academic years over"},
    ]},
    {"module": "events", "label": "Holidays & Events Calendar", "permissions": [
        {"key": "events.view", "label": "View holidays, sports events & cultural activities"},
        {"key": "events.manage", "label": "Create, edit & delete holidays and events"},
    ]},
]

ALL_PERMISSIONS: List[str] = [
    p["key"] for g in PERMISSION_GROUPS for p in g["permissions"]
]

DEFAULT_ROLES: Dict[str, Dict] = {
    "owner": {
        "name": "School Trustee / Owner",
        "description": "Full unconstrained administrative & financial control over the institution",
        "permissions": ALL_PERMISSIONS,
        "is_system": True,
    },
    "principal": {
        "name": "Principal / Director",
        "description": "Academic leadership, faculty oversight, approvals, examinations, certificates, and reports",
        "permissions": [
            "dashboard.view",
            "students.view", "students.manage",
            "teachers.view", "teachers.manage",
            "classes.view", "classes.manage",
            "shifts.view", "shifts.manage",
            "subjects.view", "subjects.manage",
            "timetable.view", "timetable.manage",
            "attendance.view", "attendance.mark", "attendance.manage",
            "leaves.view", "leaves.apply", "leaves.approve_student", "leaves.approve_staff", "leaves.manage",
            "payroll.view", "payroll.manage", "payroll.approve",
            "assignments.view", "assignments.grade",
            "exams.view", "exams.manage", "exams.grade",
            "certificates.view", "certificates.issue", "certificates.manage",
            "fees.view",
            "library.view", "library.issue",
            "notices.view", "notices.manage",
            "communications.view", "communications.send", "communications.manage",
            "chat.use",
            "reports.view",
            "campuses.view",
            "settings.view",
        ],
        "is_system": True,
    },
    "teacher": {
        "name": "Teacher / Faculty",
        "description": "Manages class attendance, student leave approvals, coursework assignments, and exam marks",
        "permissions": [
            "dashboard.view",
            "students.view",
            "teachers.view",
            "classes.view",
            "subjects.view",
            "timetable.view",
            "attendance.view", "attendance.mark",
            "leaves.view", "leaves.apply", "leaves.approve_student",
            "payroll.view",
            "assignments.view", "assignments.create", "assignments.grade",
            "exams.view", "exams.grade",
            "certificates.view",
            "library.view",
            "notices.view", "notices.manage",
            "communications.send",
            "chat.use",
        ],
        "is_system": True,
    },
    "support_staff": {
        "name": "Support / Non-Teaching Staff",
        "description": "Support personnel (clerks, transport, lab, security) with self-attendance, leave, and payslip access",
        "permissions": [
            "dashboard.view",
            "attendance.view", "attendance.mark",
            "leaves.view", "leaves.apply",
            "payroll.view",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
    "student": {
        "name": "Student",
        "description": "Access to own courses, timetable, attendance, leave requests, certificates, homework, and results",
        "permissions": [
            "dashboard.view",
            "classes.view",
            "subjects.view",
            "timetable.view",
            "attendance.view",
            "leaves.view", "leaves.apply",
            "assignments.view", "assignments.submit",
            "exams.view",
            "certificates.view",
            "fees.view",
            "library.view",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
    "parent": {
        "name": "Parent / Guardian",
        "description": "Monitors child attendance, leave requests, exam results, certificates, and pays school fees",
        "permissions": [
            "dashboard.view",
            "timetable.view",
            "attendance.view",
            "leaves.view", "leaves.apply",
            "assignments.view",
            "exams.view",
            "certificates.view",
            "fees.view",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
    "accountant": {
        "name": "Accountant / Bursar",
        "description": "Oversees fee structures, collections, staff salary maintenance, payroll runs, and financial reports",
        "permissions": [
            "dashboard.view",
            "students.view",
            "teachers.view",
            "classes.view",
            "attendance.view",
            "leaves.view",
            "payroll.view", "payroll.manage", "payroll.approve",
            "fees.view", "fees.manage", "fees.collect",
            "certificates.view",
            "communications.view", "communications.send",
            "reports.view",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
    "librarian": {
        "name": "Librarian",
        "description": "Manages library catalog, issues and returns books, assesses fines, and monitors library inventory",
        "permissions": [
            "dashboard.view",
            "students.view",
            "teachers.view",
            "attendance.view",
            "leaves.view", "leaves.apply",
            "payroll.view",
            "library.view", "library.manage", "library.issue",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
}

# Promotion & events access for the built-in roles (Dec 2026).
# The Owner role already holds every permission; these grants keep the other
# built-in roles working as before, with the two new screens where they fit.
_PROMOTION_EVENT_ACCESS = {
    "principal": ["promotions.view", "promotions.manage", "events.view", "events.manage"],
    "teacher": ["events.view", "events.manage"],
    "support_staff": ["events.view"],
    "student": ["events.view"],
    "parent": ["events.view"],
    "accountant": ["events.view"],
    "librarian": ["events.view"],
}

for _role_key, _extra_permissions in _PROMOTION_EVENT_ACCESS.items():
    _role = DEFAULT_ROLES.get(_role_key)
    if not _role:
        continue
    for _permission in _extra_permissions:
        if _permission not in _role["permissions"]:
            _role["permissions"].append(_permission)

