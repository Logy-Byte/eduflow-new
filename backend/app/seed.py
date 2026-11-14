from datetime import datetime, date, timedelta, timezone
from sqlalchemy import select
from app.core.config import settings
from app.core.db import AsyncSessionLocal
from app.core.permissions import ALL_PERMISSIONS, DEFAULT_ROLES
from app.core.security import get_password_hash
from app.models import (
    AcademicYear,
    Assignment,
    AssignmentSubmission,
    BookIssue,
    Campus,
    ChatMessage,
    ClassRoom,
    Department,
    Exam,
    ExamSchedule,
    FeeCategory,
    FeeInvoice,
    FeePayment,
    LibraryBook,
    Notice,
    Organization,
    Plan,
    Role,
    SchoolClass,
    Shift,
    StudentAttendance,
    StudentGrade,
    StudentProfile,
    Subject,
    TeacherProfile,
    TimetableSlot,
    User,
)


async def seed_data():
    if not settings.seed_demo_enabled:
        return

    async with AsyncSessionLocal() as db:
        # 1. Seed Plans
        res_plan = await db.execute(select(Plan).where(Plan.slug == "academy"))
        if not res_plan.scalar_one_or_none():
            plans = [
                Plan(
                    name="EduFlow Starter",
                    slug="starter",
                    description="Essential administration suite for small schools and tutoring academies.",
                    monthly_price=4999.0,
                    annual_price=49990.0,
                    currency="INR",
                    features=["Up to 300 Students", "Single Campus", "Attendance & Timetable", "LMS Homework", "Fee Invoicing"],
                    limits={"max_students": 300, "max_campuses": 1, "max_storage_gb": 10},
                    is_popular=False,
                    is_active=True,
                ),
                Plan(
                    name="EduFlow Academy",
                    slug="academy",
                    description="Complete school operating system with multi-campus, exams, report cards & finance.",
                    monthly_price=12999.0,
                    annual_price=129990.0,
                    currency="INR",
                    features=["Up to 1500 Students", "3 Campuses", "Online Fee Collection", "Automated Report Cards", "Library & Chat", "Parent Portal"],
                    limits={"max_students": 1500, "max_campuses": 3, "max_storage_gb": 50},
                    is_popular=True,
                    is_active=True,
                ),
                Plan(
                    name="EduFlow Enterprise",
                    slug="enterprise",
                    description="High-scale university & school group edition with unlimited campuses and custom workflows.",
                    monthly_price=29999.0,
                    annual_price=299990.0,
                    currency="INR",
                    features=["Unlimited Students", "Unlimited Campuses", "Dedicated Cloud DB", "Custom Grading Scales", "24/7 SLA Priority"],
                    limits={"max_students": 999999, "max_campuses": 50, "max_storage_gb": 500},
                    is_popular=False,
                    is_active=True,
                ),
            ]
            db.add_all(plans)
            await db.flush()

        # 2. Check Demo School
        res_org = await db.execute(select(Organization).where(Organization.slug == "demo"))
        if res_org.scalar_one_or_none():
            return  # Already seeded

        # Fetch Academy Plan
        academy_plan = (await db.execute(select(Plan).where(Plan.slug == "academy"))).scalar_one()

        # Create Greenwood International Academy
        now = datetime.now(timezone.utc)
        school = Organization(
            name="Greenwood International Academy",
            slug="demo",
            institution_type="k12_school",
            board_affiliation="CBSE & Cambridge",
            email="info@greenwood.edu",
            phone="+91 80 2345 6789",
            address="74 Greenwood Boulevard, Tech Park Road, Bengaluru, Karnataka 560100",
            website="https://greenwood.edu",
            timezone="Asia/Kolkata",
            currency="INR",
            plan_id=academy_plan.id,
            subscription_status="active",
            subscription_ends_at=now + timedelta(days=365),
            theme_config={"primaryColor": "#4f46e5", "mode": "light"},
            is_active=True,
        )
        db.add(school)
        await db.flush()

        # Built-in Roles
        roles_map = {}
        for role_key, role_data in DEFAULT_ROLES.items():
            r = Role(
                organization_id=school.id,
                name=role_data["name"],
                key=role_key,
                description=role_data["description"],
                permissions=role_data["permissions"],
                is_system=True,
            )
            db.add(r)
            await db.flush()
            roles_map[role_key] = r

        # Campuses
        campus_main = Campus(
            organization_id=school.id,
            name="Main Heritage Campus",
            code="CAMP-MAIN",
            address="74 Greenwood Blvd, Bengaluru",
            phone="+91 80 2345 6789",
            is_main=True,
            is_active=True,
        )
        campus_city = Campus(
            organization_id=school.id,
            name="City Science & Innovation Wing",
            code="CAMP-SCI",
            address="12 Knowledge Corridor, Whitefield, Bengaluru",
            phone="+91 80 4567 8901",
            is_main=False,
            is_active=True,
        )
        db.add_all([campus_main, campus_city])
        await db.flush()

        # Academic Year
        acad_year = AcademicYear(
            organization_id=school.id,
            name="2026-2027",
            start_date=date(2026, 6, 1),
            end_date=date(2027, 5, 31),
            is_current=True,
        )
        db.add(acad_year)
        await db.flush()

        # Shifts & Batch Timings (Schools, Colleges & Coaching Centers)
        shift_morn = Shift(
            organization_id=school.id,
            campus_id=campus_main.id,
            name="Morning Regular Shift",
            code="MORN",
            shift_type="morning",
            start_time="07:45",
            end_time="13:30",
            description="Primary & High School regular academic curriculum shift",
            is_active=True,
        )
        shift_eve = Shift(
            organization_id=school.id,
            campus_id=campus_city.id,
            name="Evening Entrance Coaching & Test Series",
            code="EVE-JEE",
            shift_type="evening",
            start_time="16:30",
            end_time="20:30",
            description="IIT-JEE, NEET & Olympiad crash and repeater coaching batches",
            is_active=True,
        )
        shift_wkd = Shift(
            organization_id=school.id,
            campus_id=campus_city.id,
            name="Weekend University & Fast-Track Intensive",
            code="WKD-FST",
            shift_type="weekend",
            start_time="09:00",
            end_time="17:00",
            description="Executive degree, coding bootcamp & weekend test prep",
            is_active=True,
        )
        db.add_all([shift_morn, shift_eve, shift_wkd])
        await db.flush()

        # Departments
        dept_sci = Department(
            organization_id=school.id,
            campus_id=campus_main.id,
            name="Science & Mathematics",
            code="SCI-MATH",
            description="Physics, Chemistry, Biology and Higher Mathematics",
        )
        dept_cs = Department(
            organization_id=school.id,
            campus_id=campus_main.id,
            name="Computer Science & AI",
            code="CS-AI",
            description="Coding, Software Engineering and Robotics",
        )
        dept_hum = Department(
            organization_id=school.id,
            campus_id=campus_main.id,
            name="Languages & Humanities",
            code="HUM",
            description="English Literature, History and Social Sciences",
        )
        db.add_all([dept_sci, dept_cs, dept_hum])
        await db.flush()

        # Rooms
        r101 = ClassRoom(
            organization_id=school.id,
            campus_id=campus_main.id,
            room_number="Room 101",
            building="Aryabhata Block",
            capacity=45,
            room_type="classroom",
        )
        lab1 = ClassRoom(
            organization_id=school.id,
            campus_id=campus_main.id,
            room_number="Lab 1",
            building="Science Pavilion",
            capacity=35,
            room_type="lab",
        )
        db.add_all([r101, lab1])
        await db.flush()

        # Demo Users
        owner_user = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["owner"].id,
            email="admin@eduflow.com",
            hashed_password=get_password_hash("admin123"),
            full_name="Dr. Vikramaditya Rao",
            phone="+91 98450 11223",
            user_type="owner",
            is_platform_admin=True,
            is_active=True,
        )
        principal_user = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["principal"].id,
            email="principal@eduflow.com",
            hashed_password=get_password_hash("principal123"),
            full_name="Prof. Sunita Sharma",
            phone="+91 98450 22334",
            user_type="principal",
            is_active=True,
        )
        teacher_math = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["teacher"].id,
            email="teacher@eduflow.com",
            hashed_password=get_password_hash("teacher123"),
            full_name="Dr. Sarah Jenkins",
            phone="+91 98450 33445",
            user_type="teacher",
            is_active=True,
        )
        teacher_cs = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["teacher"].id,
            email="chang@eduflow.com",
            hashed_password=get_password_hash("teacher123"),
            full_name="Prof. Michael Chang",
            phone="+91 98450 44556",
            user_type="teacher",
            is_active=True,
        )
        student_alex = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["student"].id,
            email="student@eduflow.com",
            hashed_password=get_password_hash("student123"),
            full_name="Alex Rivera",
            phone="+91 98450 55667",
            user_type="student",
            is_active=True,
        )
        student_sophia = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["student"].id,
            email="sophia@eduflow.com",
            hashed_password=get_password_hash("student123"),
            full_name="Sophia Miller",
            phone="+91 98450 66778",
            user_type="student",
            is_active=True,
        )
        parent_robert = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["parent"].id,
            email="parent@eduflow.com",
            hashed_password=get_password_hash("parent123"),
            full_name="Robert Rivera",
            phone="+91 98450 77889",
            user_type="parent",
            is_active=True,
        )
        accountant_user = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["accountant"].id,
            email="accountant@eduflow.com",
            hashed_password=get_password_hash("accountant123"),
            full_name="Marcus Vance",
            phone="+91 98450 88990",
            user_type="accountant",
            is_active=True,
        )
        librarian_user = User(
            organization_id=school.id,
            campus_id=campus_main.id,
            role_id=roles_map["librarian"].id,
            email="librarian@eduflow.com",
            hashed_password=get_password_hash("librarian123"),
            full_name="Eleanor Gray",
            phone="+91 98450 99001",
            user_type="librarian",
            is_active=True,
        )
        db.add_all([
            owner_user, principal_user, teacher_math, teacher_cs,
            student_alex, student_sophia, parent_robert,
            accountant_user, librarian_user,
        ])
        await db.flush()

        # Teacher Profiles
        tp1 = TeacherProfile(
            user_id=teacher_math.id,
            organization_id=school.id,
            campus_id=campus_main.id,
            department_id=dept_sci.id,
            shift_id=shift_morn.id,
            employee_code="FAC-001",
            qualification="Ph.D in Applied Mathematics, Cambridge",
            specialization="Calculus & Mathematical Modeling",
            designation="Head of Department",
            employment_type="permanent",
            max_weekly_hours=20.0,
            hourly_rate=0.0,
        )
        tp2 = TeacherProfile(
            user_id=teacher_cs.id,
            organization_id=school.id,
            campus_id=campus_city.id,
            department_id=dept_cs.id,
            shift_id=shift_eve.id,
            employee_code="FAC-002",
            qualification="M.Tech Computer Science, IIT",
            specialization="Algorithms, Machine Learning & Robotics",
            designation="Competitive Exam Mentor & Senior Lecturer",
            employment_type="visiting_lecturer",
            max_weekly_hours=16.0,
            hourly_rate=1500.0,
        )
        db.add_all([tp1, tp2])
        await db.flush()

        # Classes & Batches (School Classes + Coaching Batches)
        c10a = SchoolClass(
            organization_id=school.id,
            campus_id=campus_main.id,
            academic_year_id=acad_year.id,
            shift_id=shift_morn.id,
            name="Grade 10",
            section="A",
            room_id=r101.id,
            class_teacher_id=teacher_math.id,
            capacity=40,
        )
        c10b = SchoolClass(
            organization_id=school.id,
            campus_id=campus_main.id,
            academic_year_id=acad_year.id,
            shift_id=shift_morn.id,
            name="Grade 10",
            section="B",
            capacity=40,
        )
        c12sci = SchoolClass(
            organization_id=school.id,
            campus_id=campus_main.id,
            academic_year_id=acad_year.id,
            shift_id=shift_morn.id,
            name="Grade 12",
            section="Science",
            capacity=35,
        )
        c_jee = SchoolClass(
            organization_id=school.id,
            campus_id=campus_city.id,
            academic_year_id=acad_year.id,
            shift_id=shift_eve.id,
            name="JEE Advanced Super-30",
            section="Evening Batch",
            room_id=lab1.id,
            class_teacher_id=teacher_cs.id,
            capacity=30,
        )
        db.add_all([c10a, c10b, c12sci, c_jee])
        await db.flush()

        # Student Profiles
        sp_alex = StudentProfile(
            user_id=student_alex.id,
            organization_id=school.id,
            campus_id=campus_main.id,
            class_id=c10a.id,
            shift_id=shift_morn.id,
            roll_number="10A-01",
            admission_number="ADM-2026-0101",
            admission_date=date(2026, 6, 5),
            dob=date(2010, 4, 15),
            gender="male",
            blood_group="O+",
            emergency_contact="+91 98450 77889",
            parent_user_id=parent_robert.id,
            parent_name="Robert Rivera",
            parent_phone="+91 98450 77889",
            parent_email="parent@eduflow.com",
            address="Villa 14, Palm Meadows, Whitefield, Bengaluru",
            status="active",
        )
        sp_sophia = StudentProfile(
            user_id=student_sophia.id,
            organization_id=school.id,
            campus_id=campus_main.id,
            class_id=c10a.id,
            roll_number="10A-02",
            admission_number="ADM-2026-0102",
            admission_date=date(2026, 6, 5),
            dob=date(2010, 8, 22),
            gender="female",
            blood_group="A+",
            emergency_contact="+91 98450 66778",
            parent_name="Elena Miller",
            parent_phone="+91 98450 66778",
            parent_email="elena.miller@example.com",
            address="Apt 402, Green Acres, Indiranagar, Bengaluru",
            status="active",
        )
        db.add_all([sp_alex, sp_sophia])
        await db.flush()

        # Subjects
        sub_math = Subject(
            organization_id=school.id,
            class_id=c10a.id,
            name="Advanced Mathematics",
            code="MATH10",
            credits=4.0,
            teacher_id=teacher_math.id,
            syllabus_description="Coordinate Geometry, Trigonometry, Quadratic Functions and Statistics",
        )
        sub_cs = Subject(
            organization_id=school.id,
            class_id=c10a.id,
            name="Computer Science & Python",
            code="CS10",
            credits=3.0,
            teacher_id=teacher_cs.id,
            syllabus_description="Python Programming, Object-Oriented Design, Data Structures & Web Basics",
        )
        db.add_all([sub_math, sub_cs])
        await db.flush()

        # Timetable
        tt1 = TimetableSlot(
            organization_id=school.id,
            class_id=c10a.id,
            shift_id=shift_morn.id,
            subject_id=sub_math.id,
            teacher_id=teacher_math.id,
            room_id=r101.id,
            day_of_week=0,  # Monday
            period_number=1,
            start_time="09:00",
            end_time="09:45",
        )
        tt2 = TimetableSlot(
            organization_id=school.id,
            class_id=c10a.id,
            shift_id=shift_morn.id,
            subject_id=sub_cs.id,
            teacher_id=teacher_cs.id,
            room_id=lab1.id,
            day_of_week=0,  # Monday
            period_number=2,
            start_time="09:50",
            end_time="10:35",
        )
        tt3 = TimetableSlot(
            organization_id=school.id,
            class_id=c_jee.id,
            shift_id=shift_eve.id,
            subject_id=sub_cs.id,
            teacher_id=teacher_cs.id,
            room_id=lab1.id,
            day_of_week=0,  # Monday
            period_number=1,
            start_time="17:00",
            end_time="18:30",
        )
        db.add_all([tt1, tt2, tt3])

        # Today's Attendance
        today = date.today()
        att1 = StudentAttendance(
            organization_id=school.id,
            student_id=sp_alex.id,
            class_id=c10a.id,
            date=today,
            status="present",
            marked_by=teacher_math.id,
        )
        att2 = StudentAttendance(
            organization_id=school.id,
            student_id=sp_sophia.id,
            class_id=c10a.id,
            date=today,
            status="present",
            marked_by=teacher_math.id,
        )
        db.add_all([att1, att2])

        # LMS Homework
        hw1 = Assignment(
            organization_id=school.id,
            class_id=c10a.id,
            subject_id=sub_math.id,
            teacher_id=teacher_math.id,
            title="Quadratic Equations & Parabolic Trajectories",
            description="Solve exercises 4.1 through 4.5 from NCERT/Cambridge syllabus and graph the vertex.",
            due_date=now + timedelta(days=3),
            max_marks=50.0,
        )
        hw2 = Assignment(
            organization_id=school.id,
            class_id=c10a.id,
            subject_id=sub_cs.id,
            teacher_id=teacher_cs.id,
            title="Building an Object-Oriented Student Gradebook in Python",
            description="Implement Student and Course classes with GPA calculation and export to JSON.",
            due_date=now + timedelta(days=5),
            max_marks=100.0,
        )
        db.add_all([hw1, hw2])
        await db.flush()

        # Submission
        sub_alex = AssignmentSubmission(
            assignment_id=hw1.id,
            student_id=sp_alex.id,
            content="Completed all 25 quadratic equations with step-by-step discriminant checks.",
            marks_awarded=48.0,
            feedback="Outstanding work! Clear graphing of roots.",
            status="graded",
        )
        db.add(sub_alex)

        # Examination
        term_exam = Exam(
            organization_id=school.id,
            academic_year_id=acad_year.id,
            name="Term 1 Board Preparatory Examination",
            exam_type="term",
            start_date=today + timedelta(days=14),
            end_date=today + timedelta(days=24),
            is_published=True,
        )
        db.add(term_exam)
        await db.flush()

        # Fee Category & Invoices
        fee_cat = FeeCategory(organization_id=school.id, name="Academic Tuition Fee", description="Term 1 Tuition")
        db.add(fee_cat)
        await db.flush()

        inv1 = FeeInvoice(
            organization_id=school.id,
            student_id=sp_alex.id,
            invoice_number="INV-2026-1001",
            title="Term 1 Composite Tuition & Lab Fee",
            total_amount=35000.0,
            paid_amount=35000.0,
            due_date=today + timedelta(days=15),
            status="paid",
        )
        inv2 = FeeInvoice(
            organization_id=school.id,
            student_id=sp_sophia.id,
            invoice_number="INV-2026-1002",
            title="Term 1 Composite Tuition & Lab Fee",
            total_amount=35000.0,
            paid_amount=20000.0,
            due_date=today + timedelta(days=15),
            status="partial",
        )
        db.add_all([inv1, inv2])
        await db.flush()

        pay1 = FeePayment(
            organization_id=school.id,
            invoice_id=inv1.id,
            amount=35000.0,
            payment_method="upi",
            receipt_number="REC-2026-0084",
            transaction_reference="UPI/2026/8934892",
        )
        db.add(pay1)

        # Library Books
        b1 = LibraryBook(
            organization_id=school.id,
            campus_id=campus_main.id,
            title="Introduction to Algorithms (CLRS)",
            author="Thomas H. Cormen",
            isbn="978-0262033848",
            category="Computer Science",
            total_copies=8,
            available_copies=7,
            rack_number="RACK-CS-04",
        )
        b2 = LibraryBook(
            organization_id=school.id,
            campus_id=campus_main.id,
            title="Calculus: Early Transcendentals",
            author="James Stewart",
            isbn="978-1285741550",
            category="Mathematics",
            total_copies=10,
            available_copies=9,
            rack_number="RACK-MATH-02",
        )
        db.add_all([b1, b2])
        await db.flush()

        # School Notices
        n1 = Notice(
            organization_id=school.id,
            campus_id=campus_main.id,
            title="Annual Science & Innovation Exhibition 2026 Announced",
            content="The Annual Science Exhibition will be held on December 15. All Grade 9-12 students are invited to submit project abstracts by Friday.",
            target_audience="all",
            priority="high",
            published_by=principal_user.id,
        )
        n2 = Notice(
            organization_id=school.id,
            campus_id=campus_main.id,
            title="Term 1 Preparatory Examination Schedule Released",
            content="The timetable for Term 1 Preparatory Examinations is now available under the Exams module. Hall tickets will be issued next week.",
            target_audience="students",
            priority="urgent",
            published_by=principal_user.id,
        )
        db.add_all([n1, n2])

        # Chat message
        msg1 = ChatMessage(
            organization_id=school.id,
            sender_id=principal_user.id,
            channel="general",
            message="Welcome everyone to the new academic term at Greenwood International Academy!",
        )
        db.add(msg1)

        await db.commit()
        print("[EduFlow Seeder] Successfully seeded Greenwood International Academy with full demo environment.")
