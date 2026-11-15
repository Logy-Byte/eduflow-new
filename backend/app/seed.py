from sqlalchemy import select
from app.core.db import AsyncSessionLocal
from app.models import Plan


async def ensure_default_plans():
    """Create the subscription plan catalog if it is missing.

    Only plans are created. No schools, users or other records. Plans that
    already exist are left as they are.
    """
    async with AsyncSessionLocal() as db:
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
            await db.commit()
