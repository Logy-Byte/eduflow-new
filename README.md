# EduFlow — Complete Platform & Agent Reference

> **Purpose of this README:** Single-source technical and functional reference designed so AI agents and engineers can inspect every feature, database model, RBAC role/permission, backend API endpoint, workflow, communication channel, and Flutter screen in one file.

---

## 1. Platform Architecture Overview

EduFlow is a multi-tenant **School, College, University & Coaching Management OS** built with:
- **Backend:** Python 3.11 + FastAPI + Async SQLAlchemy + **PostgreSQL** (`asyncpg`) + Alembic migrations
- **Frontend:** Unified **All-In-One Flutter** client (`frontend_flutter/`) targeting Web, Android APK, iOS, and Desktop
- **Integrated Microservices (on `logybyte_internal` Docker network):**
  - **Mailflow** (`http://mailflow-backend:8000`) — Categorized Email, SMS (MSG91), Voice Calls (Sarvam AI / Plivo), and WhatsApp (Meta Cloud API)
  - **cPanelFlow** (`http://cpanelflow-backend:8000`) — Automated cPanel UAPI/API2/WHM domain alias, subdomain, DNS, and AutoSSL provisioning

### Multi-Tenancy & Custom Domain Routing
- **Portal Domain:** `eduflow.logybyte.in` (Institution sign-up, "Find Your School", owner invite acceptance)
- **Tenant Subdomains:** `<slug>.eduflow.logybyte.in`
- **Verified Custom Domains:** `<portal.school.edu>` (`CNAME -> <slug>.eduflow.logybyte.in` + `TXT _eduflow-verify.<domain>`)
- **Strict Tenant Isolation:** Every operational table stores `organization_id`. Tokens embed `org_id` and password fingerprint `pv` (changing a password immediately invalidates older sessions). Cross-tenant requests fail closed with `403` or `404`.
- **On-Demand TLS & CORS:** `GET /api/auth/domain-allowed` gates Caddy SSL issuance; `custom_domain_cors_middleware` in [main.py](backend/main.py) dynamically grants CORS to active verified custom domains.

---

## 2. Complete Feature Catalog (What Everything Does)

| # | Feature Area | What It Does | Key Backend Module(s) |
| :--- | :--- | :--- | :--- |
| 1 | **Multi-Tenant Auth & Invites** | School registration (14-day trial, empty clean start, welcome email), subdomain/custom-domain login, campus switching, password change with session revocation (`pv`), and single-use hashed owner invite links (`#token` fragment). | [auth.py](backend/app/api/auth.py), [invites.py](backend/app/api/invites.py), [deps.py](backend/app/api/deps.py) |
| 2 | **Platform Governance & cPanel** | Super-admin portal (`/api/platform/*`) gated by `is_platform_admin` + `PLATFORM_ADMIN_EMAILS` allow-list to list, create, invite, suspend, and reactivate schools, plus proxy cPanelFlow operations (`/api/platform/cpanel/*`). | [platform_admin.py](backend/app/api/platform_admin.py), [cpanel.py](backend/app/api/cpanel.py) |
| 3 | **Custom Domain & DNS Automation** | Normalizes custom domains, generates `eduflow-verify=...` TXT records, checks `CNAME` + `TXT` via Google/Cloudflare DoH, and queues **cPanelFlow** to park aliases and start AutoSSL (and unpark on removal). | [dns.py](backend/app/core/dns.py), [organization.py](backend/app/api/organization.py), [cpanel_service.py](backend/backend/app/core/cpanel/cpanel_service.py) |
| 4 | **Institutional Structure** | Multi-campus branches (`CAMP-01`, etc.), academic years (`2026-2027` with delete guards when current/in-use), morning/evening/weekend shifts, rooms/labs, classes & sections, and curriculum subjects. | [campuses.py](backend/app/api/campuses.py), [academic_years.py](backend/app/api/academic_years.py), [shifts.py](backend/app/api/shifts.py), [classes.py](backend/app/api/classes.py), [subjects.py](backend/app/api/subjects.py) |
| 5 | **Student Directory & Admissions** | Student enrollment with roll/admission numbers, DOB, blood group, parent linking (`parent_user_id`), and strict privacy filtering (students/parents see only their own records). | [students.py](backend/app/api/students.py) |
| 6 | **Faculty & Support Staff Directory** | Teaching faculty profiles (qualification, specialization, employment type, max weekly hours, hourly rate) plus non-teaching **Support Staff** onboarding (clerks, drivers, security, lab assistants, accountants, librarians). | [teachers.py](backend/app/api/teachers.py), [staff_attendance.py](backend/app/api/staff_attendance.py) |
| 7 | **Timetable Scheduling & Workload** | Period-wise Monday–Saturday scheduling with automatic **3-way conflict detection** (teacher clash, room collision, class/batch clash) and weekly faculty workload utilization analytics. | [timetable.py](backend/app/api/timetable.py) |
| 8 | **Student Attendance** | Daily batch marking (`present`, `absent`, `late`, `excused`), class-wise queries (privacy-scoped to own student for students/parents), date-range student history & percentage, and optional instant **SMS/Email absence alerts** to parents (`?notify_absent=true`). | [attendance.py](backend/app/api/attendance.py) |
| 9 | **Teaching & Support Staff Attendance** | Dedicated staff attendance supporting **both teaching & non-teaching support staff**: self or admin check-in/check-out with automatic `total_hours` calculation, batch marking (`present`, `absent`, `half_day`, `late`, `leave`, `on_duty`), and daily teaching vs. support summary. | [staff_attendance.py](backend/app/api/staff_attendance.py) |
| 10 | **Staff Salary Maintenance & Payroll** | Per-staff salary structures (basic, HRA, custom allowances JSON, custom deductions JSON, hourly rate, bank last4/IFSC, payment mode), monthly `YYYY-MM` payroll run (auto-calculating present days & unpaid absence deductions from `StaffAttendance` + `LeaveRequest`), approval, disbursement, and `salary_credited` notifications. | [payroll.py](backend/app/api/payroll.py) |
| 11 | **Staff & Student Leave Workflow** | Configurable leave policies (annual quotas, paid/unpaid, 1-step or 2-step approval depth), leave balances, leave applications by students/parents/teachers/support staff, and multi-step workflow (`submitted` $\to$ `forwarded` $\to$ `approved`/`rejected`/`cancelled`). Final approval **automatically marks `StudentAttendance` (`excused`) or `StaffAttendance` (`leave`)** and sends categorized Email/SMS alerts. | [leaves.py](backend/app/api/leaves.py) |
| 12 | **LMS Homework & Grading** | Homework publishing per class/subject with due dates & max marks, student work submissions, and teacher grading with marks & feedback. | [assignments.py](backend/app/api/assignments.py) |
| 13 | **Examinations, Results & Report Cards** | Term/unit/final exams, subject datesheets with clock/marks validation, batch grade entry, **exam publishing**, computed **ranked result sheets** (totals, %, grade letter, pass/fail), and structured **student report cards** (students/parents see only published own results). | [exams.py](backend/app/api/exams.py) |
| 14 | **Institutional Reports & Analytics** | Dedicated cross-module analytics for Attendance (students + teaching/support staff), Fees (collection rate, pending, method breakdown), Academics (subject pass rates & averages), and Payroll (teaching vs. support spend). | [reports.py](backend/app/api/reports.py), [dashboard.py](backend/app/api/dashboard.py) |
| 15 | **Certificates & Credentials Issuing** | Issue official **Bonafide, Transfer (TC), Character, Study, ID Card, Achievement, Experience Letter, and Salary Certificates** with unique serials (`CERT-YYYYMMDD-XXXXXX`), cryptographic verification codes, revocation support, Email/SMS notification, and a **public QR verification endpoint** (`/api/certificates/verify/{code}`). | [certificates.py](backend/app/api/certificates.py) |
| 16 | **Fees, Invoicing & Receipts** | Fee categories, per-class fee structures, student invoices with overpayment & zero/negative guards, payment collection (UPI/Cash/Card/NetBanking/Razorpay), automatic status transitions (`unpaid` $\to$ `partial` $\to$ `paid`), and `fee_reminder` / `payment_recorded` emails. | [fees.py](backend/app/api/fees.py) |
| 17 | **Library Catalog & Circulation** | Book inventory with ISBN, rack location, available/total copy tracking, issue/return circulation with double-return guards and fine tracking. | [library.py](backend/app/api/library.py) |
| 18 | **Notice Board & Real-Time Chat** | Audience-targeted (`all`, `teachers`, `students`, `parents`) & prioritized (`normal`, `high`, `urgent`) circulars; school-wide channels (excluding DMs) and isolated 1-on-1 direct messaging. | [notices.py](backend/app/api/notices.py), [chat.py](backend/app/api/chat.py) |
| 19 | **Communications Hub (Email Categories, SMS, Calls, WhatsApp)** | Multi-channel dispatch via **Mailflow**: **11 Email Categories** (`admissions`, `academic`, `attendance`, `fees`, `examinations`, `events_sports`, `leaves_workflow`, `certificates`, `payroll`, `security`, `general`), bulk audience/class targeting, **SMS** (`MSG91` / webhook), **Automated Voice Calls** (`Sarvam AI` / `Plivo` / webhook with consent), **WhatsApp** (`Meta`), and full `CommunicationLog` audit history. | [communications.py](backend/app/api/communications.py), [comms_service.py](backend/app/core/notifications/comms_service.py), [email_service.py](backend/app/core/notifications/email_service.py) |
| 20 | **RBAC & SaaS Plans** | Custom & built-in roles across 60+ granular permission keys, plus Starter/Academy/Enterprise SaaS plans catalog. | [users.py](backend/app/api/users.py), [plans.py](backend/app/api/plans.py), [permissions.py](backend/app/core/permissions.py) |

---

## 3. Built-In Roles & Permission Groups

### Default Roles (`DEFAULT_ROLES` in `app/core/permissions.py`)
- **`owner`** (School Trustee / Owner): Full unrestricted access (`ALL_PERMISSIONS`).
- **`principal`** (Principal / Director): Academics, staff management, timetable, leaves (student & staff), payroll approval, exams, certificates, communications, reports.
- **`teacher`** (Teacher / Faculty): Student/class view, attendance marking, student leave step-1 approval, LMS assignments, exam grading, notices, own payroll/leaves, communications send.
- **`support_staff`** (Support / Non-Teaching Staff): Self attendance punch, leave apply/view, own salary payslips view, notices, chat.
- **`student`** (Student): Own timetable, attendance, leave requests, assignments submit, published results, own certificates, own fees, library, notices, chat.
- **`parent`** (Parent / Guardian): Linked child's timetable, attendance, leave application/tracking, published results, certificates, fee invoices, notices, chat.
- **`accountant`** (Accountant / Bursar): Fees management/collection, staff salary structures & payroll disbursement, financial & payroll reports, communications.
- **`librarian`** (Librarian): Library catalog & issue/return, own attendance/leaves/payslips, notices, chat.

### Permission Modules
`dashboard.view`, `students.*`, `teachers.*`, `classes.*`, `shifts.*`, `subjects.*`, `timetable.*`, `attendance.*`, `leaves.*` (`view`, `apply`, `approve_student`, `approve_staff`, `manage`), `payroll.*` (`view`, `manage`, `approve`), `assignments.*`, `exams.*`, `certificates.*` (`view`, `issue`, `manage`), `fees.*`, `library.*`, `notices.*`, `communications.*` (`view`, `send`, `manage`), `chat.use`, `reports.view`, `campuses.*`, `settings.*`.

---

## 4. Database Schema Map (PostgreSQL Only)

Defined in [models.py](backend/app/models/models.py) and synchronized in [migrate.py](backend/migrate.py):
- **Core Tenancy & Auth:** `plans`, `organizations`, `subscription_payments`, `campuses`, `academic_years`, `roles`, `users`, `school_invites`, `activity_logs`
- **Academics:** `departments`, `shifts`, `class_rooms`, `school_classes`, `student_profiles`, `teacher_profiles`, `subjects`, `timetable_slots`
- **Attendance & Leave Workflow:** `student_attendances`, `staff_attendances` (teaching + support), `leave_policies`, `leave_requests`, `leave_approval_logs`
- **Payroll:** `staff_salary_structures`, `salary_payslips`
- **LMS & Exams:** `assignments`, `assignment_submissions`, `exams`, `exam_schedules`, `student_grades`
- **Finance & Library:** `fee_categories`, `fee_structures`, `fee_invoices`, `fee_payments`, `library_books`, `book_issues`
- **Certificates, Notices, Chat & Comms:** `issued_certificates`, `notices`, `chat_messages`, `communication_logs`

---

## 5. Backend API Reference (`/api/...`)

| Router File | Base Prefix | Primary Endpoints |
| :--- | :--- | :--- |
| [auth.py](backend/app/api/auth.py) | `/api/auth` | `POST /register-school`, `POST /login`, `GET /find-school`, `GET /check-subdomain`, `GET /domain-allowed`, `POST /switch-campus`, `POST /change-password`, `GET /me` |
| [invites.py](backend/app/api/invites.py) | `/api/invite` | `GET /`, `POST /check`, `POST /accept` |
| [organization.py](backend/app/api/organization.py) | `/api/organization` | `GET/PUT /`, `GET/PUT /dns`, `POST /dns/verify` |
| [platform_admin.py](backend/app/api/platform_admin.py) | `/api/platform` | `GET/POST /organizations`, `GET /organizations/{id}`, `POST /{id}/suspend`, `POST /{id}/reactivate`, `POST /{id}/invite` |
| [cpanel.py](backend/app/api/cpanel.py) | `/api/platform/cpanel` | `GET /domains`, `POST /subdomains`, `POST /custom-domains/provision`, `POST /ssl/autossl-check`, `POST /raw/uapi`, `POST /raw/whm` |
| [campuses.py](backend/app/api/campuses.py) | `/api/campuses` | Campus CRUD |
| [academic_years.py](backend/app/api/academic_years.py) | `/api/academic-years` | Academic year CRUD & current-year switching |
| [shifts.py](backend/app/api/shifts.py) | `/api/shifts` | Shift CRUD |
| [classes.py](backend/app/api/classes.py) | `/api/classes` | Classes, sections & classrooms CRUD |
| [subjects.py](backend/app/api/subjects.py) | `/api/subjects` | Subject catalog CRUD |
| [students.py](backend/app/api/students.py) | `/api/students` | Student admissions, directory (privacy-scoped), edit |
| [teachers.py](backend/app/api/teachers.py) | `/api/teachers` | Faculty directory & management |
| [timetable.py](backend/app/api/timetable.py) | `/api/timetable` | `GET/POST /`, `DELETE /{slot_id}`, `GET /workload` |
| [attendance.py](backend/app/api/attendance.py) | `/api/attendance` | `GET /class`, `POST /batch` (`?notify_absent=true`), `GET /student/{id}/history`, `GET /summary` |
| [staff_attendance.py](backend/app/api/staff_attendance.py) | `/api/staff-attendance` | `GET /directory`, `POST /support-staff`, `GET /`, `POST /check-in`, `POST /check-out`, `POST /batch`, `GET /summary` |
| [payroll.py](backend/app/api/payroll.py) | `/api/payroll` | `GET /structures`, `PUT /structures/{user_id}`, `POST /generate`, `GET /payslips`, `POST /payslips/{id}/approve`, `POST /payslips/{id}/pay` |
| [leaves.py](backend/app/api/leaves.py) | `/api/leaves` | `GET/POST /policies`, `GET /balances`, `GET/POST /requests`, `POST /requests/{id}/action` (`approve`/`forward`/`reject`/`cancel`) |
| [assignments.py](backend/app/api/assignments.py) | `/api/assignments` | Assignments CRUD, student submissions, grading |
| [exams.py](backend/app/api/exams.py) | `/api/exams` | Exams CRUD, schedules CRUD, batch grades, `POST /{id}/publish`, `GET /{id}/results`, `GET /{id}/report-card/{student_id}` |
| [reports.py](backend/app/api/reports.py) | `/api/reports` | `GET /attendance`, `GET /fees`, `GET /academics`, `GET /payroll` |
| [certificates.py](backend/app/api/certificates.py) | `/api/certificates` | `GET /`, `POST /issue`, `POST /{id}/revoke`, `GET /verify/{verification_code}` (public) |
| [fees.py](backend/app/api/fees.py) | `/api/fees` | Categories, structures, invoices, payments, fee summary |
| [library.py](backend/app/api/library.py) | `/api/library` | Books CRUD, issue & return circulation |
| [notices.py](backend/app/api/notices.py) | `/api/notices` | Notices CRUD & targeting |
| [chat.py](backend/app/api/chat.py) | `/api/chat` | Channel & direct messaging |
| [communications.py](backend/app/api/communications.py) | `/api/communications` | `GET /categories`, `POST /email/send`, `POST /sms/send`, `POST /calls/trigger`, `POST /whatsapp/send`, `GET /logs` |
| [dashboard.py](backend/app/api/dashboard.py) | `/api/dashboard` | `GET /overview` (role-aware KPIs) |
| [users.py](backend/app/api/users.py) | `/api/users` | Users list, roles & permissions catalog |
| [plans.py](backend/app/api/plans.py) | `/api/plans` | Plan catalog & `501` checkout guard |

---

## 6. Multi-Channel Communications (Mailflow Integration)

- **Categorized Emails:** Supported categories in [comms_service.py](backend/app/core/notifications/comms_service.py) are `admissions`, `academic`, `attendance`, `fees`, `examinations`, `events_sports`, `leaves_workflow`, `certificates`, `payroll`, `security`, `general`. Template UUIDs live in [email_templates.json](backend/app/core/notifications/email_templates.json).
- **SMS (`POST /api/communications/sms/send`):** Uses Mailflow `POST /messages/send` (`channel="sms"`, e.g. MSG91) or `SMS_WEBHOOK_URL` fallback.
- **Voice Calls (`POST /api/communications/calls/trigger`):** Uses Mailflow `POST /messages/send` (`channel="call"`, Sarvam AI / Plivo with consent logging) or `CALL_WEBHOOK_URL` fallback.
- **WhatsApp (`POST /api/communications/whatsapp/send`):** Uses Mailflow `POST /messages/send` (`channel="whatsapp"`, Meta Cloud API).

---

## 7. Key Workflows for Agents

1. **Student Leave Approval Workflow:**
   - Student or linked Parent submits `POST /api/leaves/requests` (`total_days > 3` or 2-step policy sets `required_steps=2`).
   - Step 1 (Class Teacher with `leaves.approve_student`) calls `POST /api/leaves/requests/{id}/action` with `{"action": "forward"}` or `{"action": "approve"}` (auto-forwards if `required_steps == 2` and caller lacks `leaves.manage`).
   - Step 2 (Principal / Admin with `leaves.manage`) approves $\to$ `StudentAttendance` rows for `[start_date..end_date]` are automatically set to `excused` and applicant receives Email + SMS updates.
2. **Staff Attendance $\to$ Monthly Payroll Workflow:**
   - Teaching and Support Staff punch via `/api/staff-attendance/check-in` + `/check-out` or batch mark `/api/staff-attendance/batch`, and approved leaves create `leave` rows.
   - Accountant sets salary components via `PUT /api/payroll/structures/{user_id}` and runs `POST /api/payroll/generate` for `YYYY-MM`, which computes `present_days`, `unpaid_leave_days`, `leave_deduction`, and `net_salary`, followed by `/approve` and `/pay`.
3. **Custom Domain Onboarding Workflow:**
   - School sets `PUT /api/organization/dns` $\to$ adds `CNAME` & `_eduflow-verify` `TXT` $\to$ calls `POST /api/organization/dns/verify` $\to$ backend verifies via DoH and queues `cpanel_service.provision_custom_domain()` in **cPanelFlow** to park the alias and trigger AutoSSL.

---

## 8. Frontend Flutter App (`frontend_flutter/lib/`)

Single codebase compiling to Web, Android APK, iOS, and Desktop:
- **Core & State:** `core/constants.dart`, `core/api_service.dart`, `core/friendly_error.dart`, `state/auth_provider.dart`, `state/hierarchy_provider.dart`
- **Screens:** `login_screen.dart`, `welcome_screen.dart`, `dashboard_screen.dart`, `students_screen.dart`, `teachers_screen.dart`, `classes_screen.dart`, `timetable_screen.dart`, `attendance_screen.dart` (Student Roll Sheet + Absence Parent Alerts + Student Leave Approval Workflow), `assignments_screen.dart`, `exams_screen.dart` (Schedules + Grading + Publish + Ranked Results + Report Cards), `fees_screen.dart`, `library_screen.dart`, `notices_screen.dart`, `chat_screen.dart`, `staff_operations_screen.dart` (Teaching & Support Staff Check-In/Batch + Support Staff Onboarding + Staff Leaves + Salary Maintenance & Monthly Payroll Runs), `student_services_screen.dart` (Admissions/KYC + Reports & Analytics + Official Certificates Issuing & Verification + Sports/Clubs), `platform_governance_screen.dart`, `communications_screen.dart` (Categorized Email, SMS, Voice Calls, WhatsApp & Delivery Logs), `settings_screen.dart`
- **Widgets:** `widgets/app_shell.dart`, `widgets/domain_dns_card.dart`, `widgets/crud_dialogs.dart`, and modular form widgets.

---

## 9. Environment Variables, Running & Testing

### Required Backend `.env` Variables (`backend/.env`)
```env
DATABASE_URL=postgresql+asyncpg://postgres:password@localhost:5432/eduflow
SECRET_KEY=<32+ random characters - app refuses to start with default>
ENVIRONMENT=production
PORT=8020
BASE_DOMAIN=eduflow.logybyte.in
PUBLIC_SCHEME=https
API_HOSTS=["api.eduflow.logybyte.in"]
PANEL_ORIGINS=["https://onboarding.logybyte.in"]
PLATFORM_ADMIN_EMAILS=["admin@logybyte.in"]
PLATFORM_ADMIN_API_KEY=<shared-key-for-adminflow>

# Mailflow (Email, SMS, Voice Calls, WhatsApp)
MAIL_FLOW_SVC=http://mailflow-backend:8000
MAILFLOW_API_KEY=<mailflow-key>
# Optional default channel IDs when not sending via template_key:
# MAILFLOW_SMS_CHANNEL_ID=
# MAILFLOW_CALL_CHANNEL_ID=
# MAILFLOW_WHATSAPP_CHANNEL_ID=

# cPanelFlow (Custom Domain & Subdomain Automation)
CPANELFLOW_SVC=http://cpanelflow-backend:8000
CPANELFLOW_API_KEY=<cpanelflow-key>
CPANELFLOW_ACCOUNT_ID=eduflow
CPANELFLOW_AUTO_SUBDOMAIN=false
```

### Local Commands
```bash
# Backend run
cd eduflow/backend
python migrate.py
uvicorn main:app --host 0.0.0.0 --port 8020

# Backend tests (requires local PostgreSQL server in TEST_DATABASE_URL)
cd eduflow/backend
TEST_DATABASE_URL=postgresql+asyncpg://postgres:password@localhost:5432/postgres SECRET_KEY=test-secret-key-32chars-minimum-length python -m pytest -q tests

# Flutter Web / APK / Tests
cd eduflow/frontend_flutter
flutter pub get
flutter test
flutter build web --release
flutter build apk --release --split-per-abi
```

### Docker Compose Deployment
```bash
cd eduflow
docker compose -p eduflow-prod build
docker compose -p eduflow-prod run --rm -w /app eduflow-backend python migrate.py
docker compose -p eduflow-prod run --rm -w /app eduflow-backend python -c "import asyncio; from app.seed import ensure_default_plans; asyncio.run(ensure_default_plans())"
docker compose -p eduflow-prod up -d --remove-orphans
```
