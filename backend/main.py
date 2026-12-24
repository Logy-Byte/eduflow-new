import asyncio
from contextlib import asynccontextmanager
import re
import uvicorn
from fastapi import FastAPI, Request, Response
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import select

from app.core.config import settings
from app.core.observability import error_alerts
from app.core.db import AsyncSessionLocal, Base, engine
from app.models import Organization
from app.seed import ensure_default_plans

from app.api.auth import public_router, router as auth_router
from app.api.organization import router as org_router
from app.api.campuses import router as campuses_router
from app.api.shifts import router as shifts_router
from app.api.academic_years import router as ay_router
from app.api.classes import router as classes_router
from app.api.students import router as students_router
from app.api.teachers import router as teachers_router
from app.api.subjects import router as subjects_router
from app.api.timetable import router as tt_router
from app.api.attendance import router as att_router
from app.api.assignments import router as assignments_router
from app.api.exams import router as exams_router
from app.api.fees import router as fees_router
from app.api.library import router as library_router
from app.api.notices import router as notices_router
from app.api.chat import router as chat_router
from app.api.dashboard import router as dashboard_router
from app.api.plans import router as plans_router
from app.api.users import router as users_router
from app.api.platform_admin import router as platform_admin_router
from app.api.invites import router as invites_router
from app.api.cpanel import router as cpanel_router
from app.api.staff_attendance import router as staff_att_router
from app.api.payroll import router as payroll_router
from app.api.leaves import router as leaves_router
from app.api.reports import router as reports_router
from app.api.uploads import router as uploads_router
from app.api.billing import router as billing_router
from app.api.push import router as push_router
from app.api.bell_schedules import router as bell_schedules_router
from app.api.id_cards import router as id_cards_router
from app.api.chat_direct import router as chat_direct_router
from app.api.achievements import router as achievements_router
from app.api.health_records import router as health_records_router
from app.api.campaign_schedule import router as campaign_schedule_router
from app.api.revaluation import router as revaluation_router
from app.api.transcript import router as transcript_router
from app.api.grade_scales import router as grade_scales_router
from app.api.fee_defaulters import router as fee_defaulters_router
from app.api.attendance_corrections import router as attendance_corrections_router
from app.api.fee_statement import router as fee_statement_router
from app.api.public_admissions import router as public_admissions_router
from app.api.transport_billing import router as transport_billing_router
from app.api.inventory import router as inventory_router
from app.api.mfa import router as mfa_router
from app.api.api_keys import router as api_keys_router
from app.api.saved_reports import router as saved_reports_router
from app.api.compliance import router as compliance_router
from app.api.report_cards import router as report_cards_router
from app.api.board_imports import router as board_imports_router
from app.api.substitutions import router as substitutions_router
from app.api.accounting import router as accounting_router
from app.api.staff_documents import router as staff_documents_router
from app.api.recruitment import router as recruitment_router
from app.api.guardians import router as guardians_router
from app.api.backups import router as backups_router
from app.api.certificates import router as certificates_router, public_router as certificates_public_router
from app.api.communications import router as communications_router
from app.api.promotions import router as promotions_router
from app.api.admissions import router as admissions_router
from app.api.programmes import router as programmes_router
from app.api.houses import router as houses_router
from app.api.transport import router as transport_router
from app.api.transport_live import router as transport_live_router
from app.api.hostel import router as hostel_router
from app.api.campus_ops import router as campus_ops_router
from app.api.events import router as events_router
from app.api.payments import router as payments_router
from app.api.institution_settings import router as institution_settings_router
from app.api.notification_matrix import router as notification_matrix_router
from app.api.notification_policy import router as notification_policy_router

DEFAULT_SECRET = "eduflow-super-secret-jwt-key-2026-secure-random-32chars"


def _run_migrations():
    try:
        from migrate import run_migrations
        run_migrations()
    except Exception as e:
        print(f"[EduFlow Startup] Migration notice: {e}")


@asynccontextmanager
async def lifespan(app: FastAPI):
    if settings.SECRET_KEY == DEFAULT_SECRET or len(settings.SECRET_KEY) < 32:
        raise RuntimeError("Set a strong SECRET_KEY (32+ random characters) before running in production.")

    # 1. Run migrations
    await asyncio.to_thread(_run_migrations)

    # 2. Ensure all tables exist in database
    try:
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
    except Exception as e:
        print(f"[EduFlow Startup] Table sync notice: {e}")

    # 3. Make sure the subscription plan catalog exists (plans only)
    try:
        await ensure_default_plans()
    except Exception as e:
        print(f"[EduFlow Startup] Plans notice: {e}")

    # 4. Start daily absentee call/message scheduler
    from app.core.notifications.absentee_scheduler import absentee_scheduler_loop
    scheduler_task = asyncio.create_task(absentee_scheduler_loop())

    try:
        yield
    finally:
        scheduler_task.cancel()
        try:
            await scheduler_task
        except asyncio.CancelledError:
            pass
        await engine.dispose()




app = FastAPI(
    title="EduFlow API",
    description="Multi-tenant School, College & University Management SaaS: institutions on <slug>." + settings.base_domain,
    version="1.0.0",
    lifespan=lifespan,
)

_base = re.escape(settings.base_domain)
_origin_regex = re.compile(rf"^https?://([a-z0-9-]+\.)?{_base}(:\d+)?$")
_static_origins = set(settings.CORS_ORIGINS) | set(settings.PANEL_ORIGINS)


@app.middleware("http")
async def custom_domain_cors_middleware(request: Request, call_next):
    """Allow CORS from verified institution custom domains in addition to static/base-domain origins."""
    origin = request.headers.get("origin")
    if not origin or origin in _static_origins or _origin_regex.match(origin):
        return await call_next(request)

    host = origin.split("://", 1)[-1].split("/", 1)[0].split(":", 1)[0].lower()
    allowed = False
    if host:
        try:
            async with AsyncSessionLocal() as db:
                row = (
                    await db.execute(
                        select(Organization.id).where(
                            Organization.custom_domain == host,
                            Organization.dns_verified == True,
                            Organization.is_active == True,
                        )
                    )
                ).first()
                allowed = row is not None
        except Exception:
            allowed = False

    if not allowed:
        return await call_next(request)

    if request.method == "OPTIONS":
        resp = Response(status_code=200)
    else:
        resp = await call_next(request)

    resp.headers["Access-Control-Allow-Origin"] = origin
    resp.headers["Access-Control-Allow-Credentials"] = "true"
    resp.headers["Access-Control-Allow-Methods"] = "GET, POST, PUT, PATCH, DELETE, OPTIONS"
    resp.headers["Access-Control-Allow-Headers"] = (
        request.headers.get("access-control-request-headers") or "*"
    )
    resp.headers["Vary"] = "Origin"
    return resp


app.add_middleware(
    CORSMiddleware,
    allow_origins=list(settings.CORS_ORIGINS) + [o for o in settings.PANEL_ORIGINS if o not in settings.CORS_ORIGINS],
    allow_origin_regex=rf"^https?://([a-z0-9-]+\.)?{_base}(:\d+)?$",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


import logging

logger = logging.getLogger("eduflow.errors")


@app.exception_handler(Exception)
async def unhandled_exception_handler(request: Request, exc: Exception):
    """Never let a 500 pass quietly, and never let the alert break the request."""
    request_id = None
    try:
        request.state.error_alerted = True
        group = error_alerts.record(request, exc)
        request_id = group.get("request_id")
        if group["count"] == 1:
            error_alerts.schedule(group)
        logger.exception("Unhandled error on %s %s", request.method, request.url.path)
    except Exception:
        logger.exception("Could not record an unhandled error")
    return JSONResponse(
        status_code=500,
        content={"detail": "Internal server error", "request_id": request_id},
    )

@app.middleware("http")
async def alert_server_error_responses(request: Request, call_next):
    """Also alert on 500s a route returns itself instead of raising."""
    response = await call_next(request)
    try:
        if response.status_code >= 500 and not getattr(request.state, "error_alerted", False):
            group = error_alerts.record_status(request, response.status_code)
            if group["count"] == 1:
                error_alerts.schedule(group)
    except Exception:
        logger.exception("Could not record a %s response", response.status_code)
    return response


for r in (
    public_router, auth_router, org_router, campuses_router, shifts_router, ay_router,
    classes_router, students_router, teachers_router, subjects_router,
    tt_router, att_router, assignments_router, exams_router, fees_router,
    library_router, notices_router, chat_router, dashboard_router,
    plans_router, users_router, platform_admin_router, invites_router, cpanel_router,
    staff_att_router, payroll_router, leaves_router, reports_router,
    certificates_router, certificates_public_router, communications_router,
    promotions_router, events_router, admissions_router, payments_router, programmes_router, houses_router,
    transport_router, hostel_router, campus_ops_router,
    institution_settings_router, notification_matrix_router, notification_policy_router,
    saved_reports_router, compliance_router, report_cards_router, board_imports_router, substitutions_router, accounting_router, staff_documents_router, recruitment_router, guardians_router, backups_router, mfa_router, api_keys_router, uploads_router, push_router, bell_schedules_router, id_cards_router, chat_direct_router, achievements_router, health_records_router, campaign_schedule_router, revaluation_router, transcript_router, grade_scales_router, fee_defaulters_router, attendance_corrections_router, fee_statement_router, public_admissions_router, transport_billing_router, inventory_router, billing_router, transport_live_router,
):
    app.include_router(r, prefix="/api")


@app.get("/")
async def root():
    return {
        "service": "EduFlow School & University Management API",
        "version": "1.0.0",
        "status": "online",
        "docs": "/docs",
    }


@app.get("/health")
async def health():
    return {"status": "ok"}


if __name__ == "__main__":
    uvicorn.run("main:app", host=settings.HOST, port=settings.PORT, reload=False)

# Trigger deployment pipeline: 2026-11-15 mailflow integration
