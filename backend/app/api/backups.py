"""Backup visibility: when the database was last copied, and whether it restored.

The school's database is backed up by a workflow that dumps it and restores the dump
into a throwaway Postgres to compare row counts. What was missing was any way to see,
inside the product, whether that happened and when. This records each run and answers
the only question a head really asks: how old is the last copy that was proved to
restore?

It records; it does not take the backup. The dump and the restore check stay where
they are, and this module does not touch them.
"""
from datetime import date, datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import record_activity, require_permission
from app.api.platform_admin import require_platform_admin
from app.core.db import get_db
from app.models import BackupRun, User

router = APIRouter(prefix="/ops/backups", tags=["Backup visibility"])

KINDS = ("scheduled", "manual")
STATUSES = ("ok", "failed")
STALE_AFTER_DAYS = 7


class BackupIn(BaseModel):
    kind: str = "manual"
    status: str = "ok"
    started_at: Optional[datetime] = None
    finished_at: Optional[datetime] = None
    size_bytes: Optional[int] = Field(default=None, ge=0)
    sha256: Optional[str] = Field(default=None, max_length=64)
    location: Optional[str] = Field(default=None, max_length=300)
    restore_checked: bool = False
    note: Optional[str] = Field(default=None, max_length=500)


def _out(row: BackupRun) -> dict:
    return {
        "id": row.id,
        "kind": row.kind,
        "status": row.status,
        "started_at": row.started_at,
        "finished_at": row.finished_at,
        "size_bytes": row.size_bytes,
        "sha256": row.sha256,
        "location": row.location,
        "restore_checked": bool(row.restore_checked),
        "note": row.note,
        "recorded_by": row.recorded_by,
    }


@router.get("")
async def list_backups(
    limit: int = 30,
    user: User = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    """The recent runs, and the one fact that matters: how old the last proved copy is."""
    limit = max(1, min(limit, 200))
    rows = (
        await db.execute(
            select(BackupRun).order_by(BackupRun.started_at.desc()).limit(limit)
        )
    ).scalars().all()
    proved = next(
        (row for row in rows if row.status == "ok" and row.restore_checked), None
    )
    last_ok = next((row for row in rows if row.status == "ok"), None)
    reference = proved or last_ok
    days = None
    if reference is not None and reference.started_at is not None:
        days = (datetime.now(reference.started_at.tzinfo) - reference.started_at).days
    return {
        "runs": [_out(row) for row in rows],
        "last_ok_at": last_ok.started_at if last_ok else None,
        "last_proved_at": proved.started_at if proved else None,
        "days_since_proved": days,
        "stale": reference is None or (days is not None and days > STALE_AFTER_DAYS),
        "stale_after_days": STALE_AFTER_DAYS,
        "restore_proved": proved is not None,
        "note": (
            "This shows what was recorded. The dump and the restore check are run by "
            "the backup workflow on the server; a run appears here once it is recorded."
        ),
    }


@router.post("")
async def record_backup(
    data: BackupIn,
    user: User = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    """Records a run, so a person or a job can leave proof that a copy exists."""
    if data.kind not in KINDS:
        raise HTTPException(status_code=422, detail="kind must be one of " + ", ".join(KINDS))
    if data.status not in STATUSES:
        raise HTTPException(status_code=422, detail="status must be one of " + ", ".join(STATUSES))
    started = data.started_at or datetime.now()
    finished = data.finished_at
    if finished is not None and finished < started:
        raise HTTPException(status_code=422, detail="The run cannot finish before it started")
    row = BackupRun(
        kind=data.kind,
        status=data.status,
        started_at=started,
        finished_at=finished,
        size_bytes=data.size_bytes,
        sha256=data.sha256,
        location=data.location,
        restore_checked=data.restore_checked,
        note=data.note,
        recorded_by=getattr(user, "id", None),
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    await record_activity(
        db, user.organization_id, getattr(user, "id", None), "ops.backup_recorded",
        entity_type="backup_run", entity_id=row.id,
        details={"status": row.status, "restore_checked": row.restore_checked},
    )
    await db.commit()
    return _out(row)


@router.delete("/{run_id}")
async def delete_backup(
    run_id: int,
    user: User = Depends(require_platform_admin),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(select(BackupRun).where(BackupRun.id == run_id))
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Backup run not found")
    await db.delete(row)
    await db.commit()
    return {"id": run_id, "deleted": True}
