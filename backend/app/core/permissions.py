"""
Central permission catalog for EduFlow (School, College & University Management SaaS).

Every API guard, navigation tab, and role is governed by these permission keys.
Tenants can create custom roles or adjust built-in roles; the Owner role always has full access.
"""
from typing import Dict, List, Optional

PERMISSION_GROUPS: List[Dict] = [
    {"module": "dashboard", "label": "Dashboard", "permissions": [
        {"key": "dashboard.view", "label": "View school dashboard KPIs & statistics"},
    ]},
    {"module": "students", "label": "Students & Admissions", "permissions": [
        {"key": "students.view", "label": "View student directory & profiles"},
        {"key": "students.manage", "label": "Admit, update & graduate students"},
        {"key": "students.delete", "label": "Archive / remove student records"},
    ]},
    {"module": "teachers", "label": "Faculty & Staff", "permissions": [
        {"key": "teachers.view", "label": "View faculty directory"},
        {"key": "teachers.manage", "label": "Add, edit & assign faculty"},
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
    {"module": "attendance", "label": "Attendance Hub", "permissions": [
        {"key": "attendance.view", "label": "View student & staff attendance logs"},
        {"key": "attendance.mark", "label": "Mark daily / period attendance"},
        {"key": "attendance.manage", "label": "Edit attendance records & view reports"},
    ]},
    {"module": "assignments", "label": "Homework & LMS", "permissions": [
        {"key": "assignments.view", "label": "View assignments & coursework"},
        {"key": "assignments.create", "label": "Publish homework & study materials"},
        {"key": "assignments.submit", "label": "Submit completed homework (student)"},
        {"key": "assignments.grade", "label": "Review submissions & assign grades"},
    ]},
    {"module": "exams", "label": "Examinations & Grading", "permissions": [
        {"key": "exams.view", "label": "View exam schedules & grade sheets"},
        {"key": "exams.manage", "label": "Create exams, datesheets & grading scales"},
        {"key": "exams.grade", "label": "Enter marks & generate report cards"},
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
    {"module": "chat", "label": "Communication & Chat", "permissions": [
        {"key": "chat.use", "label": "Participate in teacher, student & parent messaging"},
    ]},
    {"module": "reports", "label": "Reports & Analytics", "permissions": [
        {"key": "reports.view", "label": "Generate academic, fee & attendance reports"},
    ]},
    {"module": "campuses", "label": "Campus / Branch Operations", "permissions": [
        {"key": "campuses.view", "label": "View campus list"},
        {"key": "campuses.manage", "label": "Add & configure school campuses"},
    ]},
    {"module": "settings", "label": "Institution Settings", "permissions": [
        {"key": "settings.view", "label": "View institution configuration"},
        {"key": "settings.manage", "label": "Manage school profile, terms & roles"},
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
        "description": "Academic leadership, faculty oversight, timetables, examinations, and institutional reports",
        "permissions": [
            "dashboard.view",
            "students.view", "students.manage",
            "teachers.view", "teachers.manage",
            "classes.view", "classes.manage",
            "shifts.view", "shifts.manage",
            "subjects.view", "subjects.manage",
            "timetable.view", "timetable.manage",
            "attendance.view", "attendance.manage",
            "assignments.view", "assignments.grade",
            "exams.view", "exams.manage", "exams.grade",
            "fees.view",
            "library.view", "library.issue",
            "notices.view", "notices.manage",
            "chat.use",
            "reports.view",
            "campuses.view",
            "settings.view",
        ],
        "is_system": True,
    },
    "teacher": {
        "name": "Teacher / Faculty",
        "description": "Manages class attendance, subjects, timetables, coursework assignments, and exam marks",
        "permissions": [
            "dashboard.view",
            "students.view",
            "teachers.view",
            "classes.view",
            "subjects.view",
            "timetable.view",
            "attendance.view", "attendance.mark",
            "assignments.view", "assignments.create", "assignments.grade",
            "exams.view", "exams.grade",
            "library.view",
            "notices.view", "notices.manage",
            "chat.use",
        ],
        "is_system": True,
    },
    "student": {
        "name": "Student",
        "description": "Access to own courses, timetable, attendance percentage, homework submissions, and exam report cards",
        "permissions": [
            "dashboard.view",
            "classes.view",
            "subjects.view",
            "timetable.view",
            "attendance.view",
            "assignments.view", "assignments.submit",
            "exams.view",
            "fees.view",
            "library.view",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
    "parent": {
        "name": "Parent / Guardian",
        "description": "Monitors student academic attendance, exam grades, homework status, and pays school fee invoices",
        "permissions": [
            "dashboard.view",
            "timetable.view",
            "attendance.view",
            "assignments.view",
            "exams.view",
            "fees.view",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
    "accountant": {
        "name": "Accountant / Bursar",
        "description": "Oversees fee structures, generates fee invoices, records collections, and reconciles fee receipts",
        "permissions": [
            "dashboard.view",
            "students.view",
            "classes.view",
            "fees.view", "fees.manage", "fees.collect",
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
            "library.view", "library.manage", "library.issue",
            "notices.view",
            "chat.use",
        ],
        "is_system": True,
    },
}
