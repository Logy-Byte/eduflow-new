import asyncio
import os
import sys
from alembic.config import Config
from alembic import command
from app.core.db import engine, Base
# Import all models to ensure they are registered on Base.metadata
import app.models.models  # noqa: F401


async def init_db_schema():
    print("[EduFlow Migration] Ensuring all tables exist via Base.metadata.create_all...")
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
        # Nullable, backwards-compatible palette preference; existing subjects retain automatic colors.
        await conn.exec_driver_sql("ALTER TABLE subjects ADD COLUMN IF NOT EXISTS color_key VARCHAR(16)")
        # Ensure new DNS columns exist on existing databases
        await conn.exec_driver_sql(
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS mfa_secret VARCHAR(64)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS mfa_enabled BOOLEAN DEFAULT FALSE"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS mfa_recovery_codes JSONB DEFAULT '[]'::jsonb"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE users ADD COLUMN IF NOT EXISTS mfa_enabled_at TIMESTAMPTZ"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE transport_routes ADD COLUMN IF NOT EXISTS monthly_fee DOUBLE PRECISION DEFAULT 0"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE transport_stops ADD COLUMN IF NOT EXISTS monthly_fee DOUBLE PRECISION"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE communication_campaigns ADD COLUMN IF NOT EXISTS send_at TIMESTAMPTZ"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE communication_campaigns ADD COLUMN IF NOT EXISTS repeat VARCHAR(20) DEFAULT 'none'"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE communication_campaigns ADD COLUMN IF NOT EXISTS ends_on TIMESTAMPTZ"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE communication_campaigns ADD COLUMN IF NOT EXISTS last_run_at TIMESTAMPTZ"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE communication_campaigns ADD COLUMN IF NOT EXISTS run_count INTEGER DEFAULT 0"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_payments ADD COLUMN IF NOT EXISTS voided_at TIMESTAMPTZ"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_payments ADD COLUMN IF NOT EXISTS voided_by INTEGER"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_payments ADD COLUMN IF NOT EXISTS void_reason VARCHAR(300)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_payments ADD COLUMN IF NOT EXISTS student_id INTEGER"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_payments ADD COLUMN IF NOT EXISTS invoice_number VARCHAR(60)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_payments ALTER COLUMN invoice_id DROP NOT NULL"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE book_issues ADD COLUMN IF NOT EXISTS renewals INTEGER DEFAULT 0"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE student_profiles ADD COLUMN IF NOT EXISTS is_class_leader BOOLEAN DEFAULT FALSE"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE campuses ADD COLUMN IF NOT EXISTS wing VARCHAR(20) DEFAULT 'school'"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE school_classes ADD COLUMN IF NOT EXISTS programme_id INTEGER"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE school_classes ADD COLUMN IF NOT EXISTS semester_number INTEGER"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE school_classes ADD COLUMN IF NOT EXISTS wing VARCHAR(20) DEFAULT 'school'"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS school_wing_enabled BOOLEAN DEFAULT TRUE"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS college_wing_enabled BOOLEAN DEFAULT FALSE"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS term_model VARCHAR(20) DEFAULT 'year'"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_invoices ADD COLUMN IF NOT EXISTS tax_rate DOUBLE PRECISION DEFAULT 0"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_invoices ADD COLUMN IF NOT EXISTS tax_amount DOUBLE PRECISION DEFAULT 0"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_invoices ADD COLUMN IF NOT EXISTS gstin VARCHAR(20)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE fee_invoices ADD COLUMN IF NOT EXISTS place_of_supply VARCHAR(80)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE organizations ADD COLUMN IF NOT EXISTS custom_domain VARCHAR(255)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE organizations ADD COLUMN IF NOT EXISTS dns_verified BOOLEAN DEFAULT FALSE"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE organizations ADD COLUMN IF NOT EXISTS dns_verification_token VARCHAR(64)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE organizations ADD COLUMN IF NOT EXISTS dns_verified_at TIMESTAMPTZ"
        )
        await conn.exec_driver_sql(
            "CREATE UNIQUE INDEX IF NOT EXISTS ix_organizations_custom_domain ON organizations (custom_domain) WHERE custom_domain IS NOT NULL"
        )
        # Ensure extended StaffAttendance & Exam columns exist on existing databases
        await conn.exec_driver_sql(
            "ALTER TABLE staff_attendances ADD COLUMN IF NOT EXISTS staff_category VARCHAR(30) DEFAULT 'teaching'"
        )
        # Attendance periods: one row per student per day, or per period.
        await conn.exec_driver_sql(
            "ALTER TABLE student_attendances ADD COLUMN IF NOT EXISTS period INTEGER"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE student_attendances DROP CONSTRAINT IF EXISTS uq_eduflow_student_attendance_date"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE student_attendances DROP CONSTRAINT IF EXISTS uq_eduflow_student_attendance_day_period"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE student_attendances ADD CONSTRAINT uq_eduflow_student_attendance_day_period UNIQUE (student_id, date, period)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE staff_attendances ADD COLUMN IF NOT EXISTS shift_name VARCHAR(80)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE staff_attendances ADD COLUMN IF NOT EXISTS remarks VARCHAR(255)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE staff_attendances ADD COLUMN IF NOT EXISTS marked_by INTEGER REFERENCES users(id)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE exams ADD COLUMN IF NOT EXISTS is_published BOOLEAN DEFAULT FALSE"
        )
        # Online fee payment switches and keys, on the institution's settings row.
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS payments_enabled BOOLEAN DEFAULT FALSE"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS razorpay_key_id VARCHAR(120)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS razorpay_key_secret VARCHAR(255)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS razorpay_webhook_secret VARCHAR(255)"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS notification_policy JSONB"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE institution_settings ADD COLUMN IF NOT EXISTS custom_roles_enabled "
            "BOOLEAN NOT NULL DEFAULT TRUE"
        )
        # One-time backfill: role editing is on for every existing school. The guard on the
        # old default makes this run once, so a school that later turns it off stays off.
        await conn.exec_driver_sql(
            """
            DO $$
            BEGIN
              IF EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_name = 'institution_settings'
                  AND column_name = 'custom_roles_enabled'
                  AND column_default LIKE 'false%'
              ) THEN
                UPDATE institution_settings SET custom_roles_enabled = TRUE;
                ALTER TABLE institution_settings ALTER COLUMN custom_roles_enabled SET DEFAULT TRUE;
              END IF;
            END $$;
            """
        )
        await conn.exec_driver_sql(
            "ALTER TABLE timetable_slots ALTER COLUMN subject_id DROP NOT NULL"
        )
        await conn.exec_driver_sql(
            "ALTER TABLE timetable_slots ADD COLUMN IF NOT EXISTS slot_type VARCHAR(20) DEFAULT 'regular'"
        )
        # Additive: give the built-in roles the promotion & events permissions so
        # existing institutions can use those screens. Owner already has everything.
        for _permission in (
            "promotions.view", "promotions.manage", "events.view", "events.manage",
        ):
            await conn.exec_driver_sql(
                "UPDATE roles SET permissions = (permissions::jsonb || '[\"%s\"]'::jsonb)::json "
                "WHERE is_system = TRUE AND permissions IS NOT NULL "
                "AND NOT (permissions::jsonb @> '[\"%s\"]'::jsonb)" % (_permission, _permission)
            )
        # One-time backfill: link a parent login to a student by the parent_email the
        # school recorded, so those parents keep seeing their children now that the
        # email alone no longer grants access. Only where no link exists yet.
        await conn.exec_driver_sql(
            "UPDATE student_profiles sp SET parent_user_id = u.id FROM users u "
            "WHERE sp.parent_user_id IS NULL AND u.user_type = 'parent' "
            "AND u.organization_id = sp.organization_id "
            "AND lower(sp.parent_email) = lower(u.email)"
        )
    print("[EduFlow Migration] All database tables created/verified successfully.")
    await engine.dispose()


def run_migrations():
    backend_dir = os.path.dirname(os.path.abspath(__file__))
    ini_path = os.path.join(backend_dir, "alembic.ini")
    script_dir = os.path.join(backend_dir, "alembic")

    # 1. Direct DDL synchronization to guarantee all tables exist in PostgreSQL
    try:
        asyncio.run(init_db_schema())
    except Exception as e:
        print(f"[EduFlow Migration] Error during schema initialization: {e}", file=sys.stderr)
        raise

    # 2. Alembic migration execution
    if os.path.isfile(ini_path):
        print(f"[EduFlow Migration] Initializing Alembic migrations from: {ini_path}")
        alembic_cfg = Config(ini_path)
        alembic_cfg.set_main_option("script_location", script_dir)

        try:
            command.upgrade(alembic_cfg, "head")
            print("[EduFlow Migration] Database schema upgraded to head successfully.")
        except Exception as e:
            print(f"[EduFlow Migration] Alembic notice: {e}", file=sys.stderr)


if __name__ == "__main__":
    run_migrations()
