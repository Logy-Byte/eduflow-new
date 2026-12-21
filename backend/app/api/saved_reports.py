"""Saved report views: a filter set a school keeps and re-runs in one click."""
from datetime import date, datetime
from typing import Any, Dict, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import SavedReport, User

router = APIRouter(prefix="/saved-reports", tags=["Saved reports"])

REPORT_TYPES = ("students", "invoices", "payments", "attendance")
FILTER_KEYS = ("class_id", "status", "start", "end", "method", "voided")


class SavedReportIn(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    report_type: str
    filters: Dict[str, Any] = Field(default_factory=dict)
    is_shared: bool = False


def _clean_filters(report_type: str, filters: Dict[str, Any]) -> Dict[str, Any]:
    if report_type not in REPORT_TYPES:
        raise HTTPException(
            status_code=422,
            detail=f"report_type must be one of {', '.join(REPORT_TYPES)}",
        )
    unknown = [k for k in filters if k not in FILTER_KEYS]
    if unknown:
        # A filter the export ignores would silently widen the report; refuse it.
        raise HTTPException(
            status_code=422,
            detail=f"Unknown filter(s): {', '.join(sorted(unknown))}. Allowed: {', '.join(FILTER_KEYS)}",
        )
    cleaned: Dict[str, Any] = {}
    for key, value in filters.items():
        if value is None or value == "":
            continue
        if key == "class_id":
            try:
                cleaned[key] = int(value)
            except (TypeError, ValueError):
                raise HTTPException(status_code=422, detail="class_id must be a number")
        elif key in ("start", "end"):
            try:
                cleaned[key] = date.fromisoformat(str(value)).isoformat()
            except ValueError:
                raise HTTPException(status_code=422, detail=f"{key} must be a date like 2026-04-01")
        elif key == "voided":
            if str(value).lower() not in ("live", "voided", "all"):
                raise HTTPException(status_code=422, detail="voided must be live, voided or all")
            cleaned[key] = str(value).lower()
        else:
            cleaned[key] = str(value)
    return cleaned


def _out(row: SavedReport) -> Dict[str, Any]:
    return {
        "id": row.id,
        "name": row.name,
        "report_type": row.report_type,
        "filters": row.filters or {},
        "is_shared": bool(row.is_shared),
        "created_by": row.created_by,
        "created_at": row.created_at,
        "updated_at": row.updated_at,
    }


def _may_edit(user: User, row: SavedReport) -> bool:
    """Whoever saved it, plus the school's owner and principal."""
    return row.created_by == user.id or user.user_type in ("owner", "principal")


async def _load(db: AsyncSession, report_id: int, user: User) -> SavedReport:
    row = (
        await db.execute(
            select(SavedReport).where(
                SavedReport.id == report_id,
                SavedReport.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Saved report not found")
    return row


@router.get("")
async def list_saved_reports(
    report_type: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Your own saved views plus the ones shared with the institution."""
    query = select(SavedReport).where(SavedReport.organization_id == user.organization_id)
    if report_type:
        query = query.where(SavedReport.report_type == report_type)
    rows = (await db.execute(query.order_by(SavedReport.name))).scalars().all()
    return [_out(r) for r in rows if r.created_by == user.id or r.is_shared]


@router.post("")
async def create_saved_report(
    data: SavedReportIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    if not has_any_permission(user, "reports.view", "fees.manage", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot save reports")
    filters = _clean_filters(data.report_type, data.filters)
    row = SavedReport(
        organization_id=user.organization_id,
        name=data.name.strip(),
        report_type=data.report_type,
        filters=filters,
        is_shared=data.is_shared,
        created_by=user.id,
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.get("/{report_id}")
async def get_saved_report(
    report_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = await _load(db, report_id, user)
    if row.created_by != user.id and not row.is_shared:
        raise HTTPException(status_code=404, detail="Saved report not found")
    return _out(row)


@router.put("/{report_id}")
async def update_saved_report(
    report_id: int,
    data: SavedReportIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = await _load(db, report_id, user)
    if not _may_edit(user, row):
        raise HTTPException(status_code=403, detail="Only the person who saved it can change it")
    row.name = data.name.strip()
    row.report_type = data.report_type
    row.filters = _clean_filters(data.report_type, data.filters)
    row.is_shared = data.is_shared
    row.updated_at = datetime.now()
    await db.commit()
    await db.refresh(row)
    return _out(row)


@router.delete("/{report_id}")
async def delete_saved_report(
    report_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = await _load(db, report_id, user)
    if not _may_edit(user, row):
        raise HTTPException(status_code=403, detail="Only the person who saved it can delete it")
    name = row.name
    await db.delete(row)
    await record_activity(
        db, user.organization_id, user.id, "reports.saved_delete",
        entity_type="saved_report", entity_id=report_id, details={"name": name},
    )
    await db.commit()
    return {"id": report_id, "deleted": True}


@router.get("/{report_id}/run")
async def run_saved_report(
    report_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """The CSV this saved view describes, built by the export route itself so a saved
    view can never drift from the report it names."""
    from app.api.reports import export_report

    row = await _load(db, report_id, user)
    if row.created_by != user.id and not row.is_shared:
        raise HTTPException(status_code=404, detail="Saved report not found")
    filters = row.filters or {}
    return await export_report(
        report=row.report_type,
        class_id=filters.get("class_id"),
        status=filters.get("status"),
        start=date.fromisoformat(filters["start"]) if filters.get("start") else None,
        end=date.fromisoformat(filters["end"]) if filters.get("end") else None,
        method=filters.get("method"),
        voided=filters.get("voided"),
        user=user,
        db=db,
    )
