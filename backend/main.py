import asyncio
from contextlib import asynccontextmanager
import re
import uvicorn
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import settings
from app.core.db import Base, engine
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

    yield
    await engine.dispose()


app = FastAPI(
    title="EduFlow API",
    description="Multi-tenant School, College & University Management SaaS: institutions on <slug>." + settings.base_domain,
    version="1.0.0",
    lifespan=lifespan,
)

_base = re.escape(settings.base_domain)
app.add_middleware(
    CORSMiddleware,
    allow_origins=list(settings.CORS_ORIGINS) + [o for o in settings.PANEL_ORIGINS if o not in settings.CORS_ORIGINS],
    allow_origin_regex=rf"^https?://([a-z0-9-]+\.)?{_base}(:\d+)?$",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

for r in (
    public_router, auth_router, org_router, campuses_router, shifts_router, ay_router,
    classes_router, students_router, teachers_router, subjects_router,
    tt_router, att_router, assignments_router, exams_router, fees_router,
    library_router, notices_router, chat_router, dashboard_router,
    plans_router, users_router, platform_admin_router, invites_router,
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
