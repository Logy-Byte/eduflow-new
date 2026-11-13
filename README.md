# EduFlow — Next-Gen School, College & University Management SaaS

A clean, modern, high-scale standalone multi-tenant SaaS platform decoupled from the monolith `saas_ui` and `backend_python`, engineered with **Python FastAPI** and a single **All-In-One Flutter** cross-platform codebase serving Web, Mobile (Android/iOS), and Desktop.

---

## Why All-In-One Flutter Over React Native?

When building a high-scale educational OS that serves both desktop administrative web users (principals, accountants, registrars) and mobile users (teachers, students, parents), **Flutter is the definitive superior choice**:

| Feature / Criteria | Flutter (Single All-in-One Codebase) | React Native |
| :--- | :--- | :--- |
| **Unified Web & Mobile** | **Native first-class compilation** to Web, Android (APK), iOS, and Desktop from one `lib/` codebase. | Requires React Native Web shims, dual bundlers (Metro + Webpack/Vite), and frequent CSS fragmentation. |
| **Complex Desktop UI** | Hardware-accelerated Skia/Impeller engine handles complex multi-pane drawers, sticky timetable grids, and exam marksheets seamlessly. | Desktop/Web styling frequently breaks on deep nested flex layouts and modal dialogs. |
| **Performance** | Constant 60/120 fps compiled native code with zero JavaScript bridge bottlenecks. | JS bridge overhead when handling large student datasets and real-time streams. |
| **Type Safety & Reliability** | Strongly typed Dart with centralized `api_service.dart` and `auth_provider.dart`. | TypeScript + JS runtime fragmentation across web and native modules. |
| **Developer Maintenance** | **Zero code duplication**: Update a screen once, and it reflects on Web, Android APK, and iOS instantly. | Separate web (`react`) and mobile (`react-native`) codebases required. |

---

## Multi-Tenant Institutional Architecture

```
eduflow.logybyte.in                 Portal landing: "Find your School / Institute" + "Register Institution"
<slug>.eduflow.logybyte.in          Isolated tenant school (e.g. greenwood.eduflow.logybyte.in)
frontend_flutter/                   All-in-one Flutter client: Web (browser) + Android (APK) + iOS + Desktop
```

- **One Backend, One Database, Total Tenant Isolation**: Every database table carries `organization_id`. Tenant identity is extracted from request headers (`X-Tenant-Host`, `Host`, `X-Tenant-Slug`) and cryptographically validated via JWT tokens. Tokens from one institution are strictly rejected on another institution's domain.
- **Find Your School**: Users can search by work/school email or institution slug to locate their campus portal.
- **Seamless Registration & 14-Day Trial**: Registration creates the institution, generates unique subdomain slug, provisions default campuses, creates standard academic sessions (2026-2027), built-in RBAC roles, and hands off the owner with a single-use token.
- **Multi-Campus Operations**: Multiple campuses (Main Campus, City Wing) per institution with independent class rooms, faculties, and students, all accessible via the top campus switcher.

---

## Institutional Modules Included

1. **Multi-Tenancy & Workspace Governance**:
   - Institutional sign-up with 14-day trial
   - Subdomain routing (`<slug>.eduflow.logybyte.in` / `<slug>.localhost:8020`)
   - Campus switcher header
   - Single-use, time-limited handoff tokens
   - Cross-tenant data isolation enforcement

2. **Academics & Structure**:
   - **Academic Years & Sessions**: Session management (e.g. 2026-2027), start/end dates, current session flag.
   - **Campuses & Branches**: Multi-campus physical facilities management.
   - **Departments**: Academic departments (Science, Mathematics, Computer Science, Humanities, Commerce).
   - **Classes & Sections**: Grades and batches (Grade 9A, Grade 10B, Grade 12 Science) with classroom allocation and class teacher assignment.
   - **Subjects & Curriculum**: Course catalogue with credit hours, syllabus details, and faculty assignments.

3. **Student Directory & Admissions**:
   - Full student enrollment with roll number, admission number, DOB, gender, blood group, address, and medical notes.
   - Parent / Guardian linking with emergency contact details.
   - Class-based filtering and instant search.

4. **Faculty & Staff Directory**:
   - Teacher profiles with employee codes, qualifications, specializations, and departmental assignments.

5. **Timetable & Weekly Schedules**:
   - Period-wise scheduling (Periods 1-8) with start/end time slots, room assignments, and conflict avoidance.
   - Day-of-week tabbed switcher (Monday through Saturday).

6. **Attendance Hub**:
   - Daily & period student attendance recording with one-click toggles (Present, Absent, Late, Excused).
   - Batch class attendance submission.
   - Live attendance rate (%) analytics.

7. **LMS Homework & Coursework**:
   - Teachers create and publish homework assignments with instructions, due dates, and maximum marks.
   - Student submission portal with attachments and submission timestamps.
   - Teacher grading suite with marks allocation and constructive feedback.

8. **Examinations & Report Cards**:
   - Term exams, unit tests, and board preparatory exam management.
   - Subject-wise examination schedules and datesheets.
   - Marks entry and student report card generation.

9. **Fees, Billing & Collections**:
   - Fee categories (Tuition, Lab, Transport, Library, Sports).
   - Automated fee invoice / challan generation.
   - Payment collection counter (UPI, Cash, Cards, Net Banking, Razorpay).
   - Printable receipt generation with collection % dashboard gauge.

10. **Library Catalog & Circulation**:
    - Book catalog with ISBN, author, category, rack location, total copies, and real-time available stock.
    - Book issue and return tracker with fine assessment.

11. **Campus Notice Board & Circulars**:
    - Targeted circular publishing (All Campus, Students Only, Faculty Only, Parents Only).
    - Priority classification (Normal, High, Urgent).

12. **Real-Time Campus Chat**:
    - General school-wide announcement channels and direct teacher-student/parent communication.

13. **Settings & Granular RBAC**:
    - School branding, logo, board affiliation, and timezone.
    - Role-based access control matrix with 25+ permission keys.

---

## Directory Structure

```
eduflow/
├── backend/                  # Python FastAPI Backend
│   ├── alembic/              # Database migration versions & env
│   ├── app/
│   │   ├── api/              # Modular REST route handlers
│   │   │   ├── auth.py           # Register, login, campus switcher, school finder
│   │   │   ├── organization.py   # Institution profile & branding
│   │   │   ├── campuses.py       # Multi-campus management
│   │   │   ├── academic_years.py # Academic sessions (2026-2027)
│   │   │   ├── classes.py        # Classes, sections & classrooms
│   │   │   ├── students.py       # Student directory & admissions
│   │   │   ├── teachers.py       # Faculty directory & qualifications
│   │   │   ├── subjects.py       # Subject catalogue & syllabus
│   │   │   ├── timetable.py      # Period schedules & weekly grid
│   │   │   ├── attendance.py     # Student & staff attendance tracking
│   │   │   ├── assignments.py    # LMS homework, submissions & grading
│   │   │   ├── exams.py          # Examinations & report cards
│   │   │   ├── fees.py           # Invoicing, collections & receipts
│   │   │   ├── library.py        # Book catalog & circulation
│   │   │   ├── notices.py        # Circulars & notice board
│   │   │   ├── chat.py           # Real-time channels & messaging
│   │   │   ├── dashboard.py      # Institutional overview KPIs
│   │   │   ├── plans.py          # SaaS subscription tiers & checkout
│   │   │   ├── users.py          # User management & RBAC matrix
│   │   │   └── deps.py           # Auth, tenant & permission guards
│   │   ├── core/             # Database connection, settings, security, permissions
│   │   ├── models/           # SQLAlchemy Async models
│   │   ├── schemas/          # Pydantic v2 validation models
│   │   └── seed.py           # Greenwood Academy seed data
│   ├── tests/                # Automated pytest test suite
│   ├── Dockerfile            # Container configuration
│   ├── main.py               # FastAPI entrypoint with CORS & lifespan
│   └── requirements.txt      # Python dependencies
│
├── frontend_flutter/         # All-in-One Cross-Platform App (Web + Mobile + Desktop)
│   ├── lib/
│   │   ├── core/             # ApiService, AppConstants, Material 3 Themes
│   │   ├── state/            # AuthProvider, UserProfile, OrgProfile
│   │   ├── widgets/          # Responsive AppShell (Sidebar >= 900px, Drawer < 900px)
│   │   ├── screens/          # Login, Dashboard, Students, Attendance, LMS, etc.
│   │   └── main.dart         # Entry point & Provider setup
│   ├── web/                  # Web index.html & manifest.json
│   ├── android/              # Android native shell & manifest
│   ├── ios/                  # iOS Runner & Info.plist
│   └── pubspec.yaml          # Flutter dependencies
│
├── deploy/                   # Nginx & Caddy reverse proxy configs
├── docker-compose.yml        # Full-stack Docker deployment
└── README.md                 # Complete documentation
```

---

## Getting Started Locally

### 1. Running the Python Backend

```bash
cd eduflow/backend

# Create & activate virtual environment (or use existing)
python -m venv .venv
source .venv/bin/activate  # On Windows: .venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# Start backend server on port 8020
python main.py
```

The API will be live at `http://localhost:8020`. Swagger documentation: `http://localhost:8020/docs`.

### 2. Running the All-In-One Flutter Frontend (Web, Mobile or Desktop)

```bash
cd eduflow/frontend_flutter

# Get packages
flutter pub get

# Run on Web (Chrome browser)
flutter run -d chrome

# Run on Android Emulator / Physical Device
flutter run -d android

# Build production Web bundle
flutter build web --release

# Build production Android APK
flutter build apk --release
```

---

## 1-Click Demo Accounts

The database automatically seeds a complete demo school (**Greenwood International Academy**):

| Role | Email | Password | Access Scope |
| :--- | :--- | :--- | :--- |
| **Trustee / Owner** | `admin@eduflow.com` | `admin123` | Full unrestricted institutional control |
| **Principal** | `principal@eduflow.com` | `principal123` | Academics, staff, timetable, exams, notices |
| **Teacher** | `teacher@eduflow.com` | `teacher123` | Attendance, subjects, LMS homework, grading |
| **Student** | `student@eduflow.com` | `student123` | Own timetable, attendance %, submissions, report card |
| **Parent** | `parent@eduflow.com` | `parent123` | Child progress, report card, fee payment |
| **Accountant** | `accountant@eduflow.com` | `accountant123` | Fee structures, invoices, payment receipts |
| **Librarian** | `librarian@eduflow.com` | `librarian123` | Library book catalog, issue/return tracker |

---

## Docker Compose Deployment

To deploy the entire EduFlow stack (PostgreSQL + Python FastAPI + Flutter Web) with a single command:

```bash
cd eduflow
docker-compose up -d
```
