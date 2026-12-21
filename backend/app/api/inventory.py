"""Inventory and assets: what the school owns, where it is, and who has it."""
from datetime import datetime
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import get_current_user, has_any_permission, record_activity
from app.core.db import get_db
from app.models import InventoryIssue, InventoryItem, User

router = APIRouter(prefix="/inventory", tags=["Inventory and assets"])

STATUSES = ("in_store", "in_use", "damaged", "disposed")


class ItemIn(BaseModel):
    name: str = Field(min_length=1, max_length=150)
    category: str = Field(default="general", max_length=60)
    quantity: float = Field(default=0, ge=0)
    unit: str = Field(default="unit", max_length=20)
    location: Optional[str] = Field(default=None, max_length=120)
    purchase_date: Optional[str] = None
    unit_cost: float = Field(default=0, ge=0)
    supplier: Optional[str] = Field(default=None, max_length=150)
    reorder_level: float = Field(default=0, ge=0)
    status: str = "in_store"
    notes: Optional[str] = None


class IssueIn(BaseModel):
    quantity: float = Field(gt=0)
    issued_to_type: str = "staff"          # student, staff, department, class
    issued_to_id: Optional[int] = None
    issued_to_name: Optional[str] = Field(default=None, max_length=150)
    notes: Optional[str] = None


def _item_out(item: InventoryItem, on_loan: float = 0.0) -> dict:
    return {
        "id": item.id,
        "name": item.name,
        "category": item.category,
        "quantity": item.quantity,
        "on_loan": on_loan,
        "available": max((item.quantity or 0) - on_loan, 0),
        "unit": item.unit,
        "location": item.location,
        "purchase_date": item.purchase_date,
        "unit_cost": item.unit_cost,
        "supplier": item.supplier,
        "reorder_level": item.reorder_level,
        "low_stock": (item.quantity or 0) <= (item.reorder_level or 0),
        "status": item.status,
        "notes": item.notes,
        "created_at": item.created_at,
    }


async def _on_loan(db: AsyncSession, item_id: int) -> float:
    total = (
        await db.execute(
            select(func.coalesce(func.sum(InventoryIssue.quantity), 0)).where(
                InventoryIssue.item_id == item_id, InventoryIssue.returned_at.is_(None)
            )
        )
    ).scalar()
    return float(total or 0)


def _require_staff(user: User) -> None:
    if not has_any_permission(user, "settings.manage", "reports.view", "students.manage"):
        raise HTTPException(status_code=403, detail="You cannot manage inventory")


async def _load_item(db: AsyncSession, item_id: int, user: User) -> InventoryItem:
    item = (
        await db.execute(
            select(InventoryItem).where(
                InventoryItem.id == item_id,
                InventoryItem.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not item:
        raise HTTPException(status_code=404, detail="Item not found")
    return item


@router.get("/items")
async def list_items(
    category: Optional[str] = None,
    status: Optional[str] = None,
    search: Optional[str] = None,
    low_stock_only: bool = False,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(InventoryItem).where(InventoryItem.organization_id == user.organization_id)
    if category:
        query = query.where(InventoryItem.category == category.strip().lower())
    if status:
        query = query.where(InventoryItem.status == status)
    if search:
        query = query.where(InventoryItem.name.ilike(f"%{search.strip()}%"))
    rows = (await db.execute(query.order_by(InventoryItem.name))).scalars().all()
    out = []
    for item in rows:
        row = _item_out(item, await _on_loan(db, item.id))
        if low_stock_only and not row["low_stock"]:
            continue
        out.append(row)
    return out


@router.post("/items")
async def create_item(
    data: ItemIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    _require_staff(user)
    if data.status not in STATUSES:
        raise HTTPException(status_code=422, detail=f"status must be one of {', '.join(STATUSES)}")
    item = InventoryItem(
        organization_id=user.organization_id,
        name=data.name.strip(),
        category=(data.category or "general").strip().lower(),
        quantity=data.quantity,
        unit=data.unit,
        location=data.location,
        purchase_date=data.purchase_date,
        unit_cost=data.unit_cost,
        supplier=data.supplier,
        reorder_level=data.reorder_level,
        status=data.status,
        notes=data.notes,
    )
    db.add(item)
    await db.commit()
    await db.refresh(item)
    await record_activity(
        db, user.organization_id, user.id, "inventory.item_created",
        entity_type="inventory_item", entity_id=item.id,
        details={"name": item.name, "quantity": item.quantity},
    )
    await db.commit()
    return _item_out(item)


@router.put("/items/{item_id}")
async def update_item(
    item_id: int,
    data: ItemIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    _require_staff(user)
    item = await _load_item(db, item_id, user)
    if data.status not in STATUSES:
        raise HTTPException(status_code=422, detail=f"status must be one of {', '.join(STATUSES)}")
    item.name = data.name.strip()
    item.category = (data.category or "general").strip().lower()
    item.quantity = data.quantity
    item.unit = data.unit
    item.location = data.location
    item.purchase_date = data.purchase_date
    item.unit_cost = data.unit_cost
    item.supplier = data.supplier
    item.reorder_level = data.reorder_level
    item.status = data.status
    item.notes = data.notes
    await db.commit()
    await db.refresh(item)
    return _item_out(item, await _on_loan(db, item.id))


@router.delete("/items/{item_id}")
async def delete_item(
    item_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    _require_staff(user)
    item = await _load_item(db, item_id, user)
    open_loans = await _on_loan(db, item.id)
    if open_loans:
        raise HTTPException(
            status_code=409,
            detail=f"{open_loans:g} {item.unit} of this item is still out. Take it back before deleting it.",
        )
    name = item.name
    # An item leaving the register takes its loan history with it; the audit entry keeps
    # the name, and any stock still out was refused above.
    from sqlalchemy import delete as _delete

    await db.execute(_delete(InventoryIssue).where(InventoryIssue.item_id == item.id))
    await db.delete(item)
    await record_activity(
        db, user.organization_id, user.id, "inventory.item_deleted",
        entity_type="inventory_item", entity_id=item_id, details={"name": name},
    )
    await db.commit()
    return {"id": item_id, "deleted": True}


@router.post("/items/{item_id}/issue")
async def issue_item(
    item_id: int,
    data: IssueIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Hands stock out. What is out is what has not come back, so the shelf count stays true."""
    _require_staff(user)
    item = await _load_item(db, item_id, user)
    available = (item.quantity or 0) - await _on_loan(db, item.id)
    if data.quantity > available:
        raise HTTPException(
            status_code=409,
            detail=f"Only {available:g} {item.unit} of {item.name} is on the shelf",
        )
    issue = InventoryIssue(
        organization_id=user.organization_id,
        item_id=item.id,
        quantity=data.quantity,
        issued_to_type=data.issued_to_type,
        issued_to_id=data.issued_to_id,
        issued_to_name=data.issued_to_name,
        notes=data.notes,
        issued_by=user.id,
    )
    db.add(issue)
    await db.commit()
    await db.refresh(issue)
    await record_activity(
        db, user.organization_id, user.id, "inventory.issued",
        entity_type="inventory_issue", entity_id=issue.id,
        details={"item": item.name, "quantity": data.quantity,
                 "to": data.issued_to_name or data.issued_to_type},
    )
    await db.commit()
    return {
        "id": issue.id,
        "item_id": item.id,
        "quantity": issue.quantity,
        "issued_at": issue.issued_at,
        "issued_to_type": issue.issued_to_type,
        "issued_to_id": issue.issued_to_id,
        "issued_to_name": issue.issued_to_name,
        "available": max(available - issue.quantity, 0),
    }


@router.post("/issues/{issue_id}/return")
async def return_item(
    issue_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    _require_staff(user)
    issue = (
        await db.execute(
            select(InventoryIssue).where(
                InventoryIssue.id == issue_id,
                InventoryIssue.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not issue:
        raise HTTPException(status_code=404, detail="Issue not found")
    if issue.returned_at is not None:
        raise HTTPException(status_code=409, detail="This was already returned")
    issue.returned_at = datetime.now()
    await record_activity(
        db, user.organization_id, user.id, "inventory.returned",
        entity_type="inventory_issue", entity_id=issue.id,
        details={"item_id": issue.item_id, "quantity": issue.quantity},
    )
    await db.commit()
    return {"id": issue.id, "returned_at": issue.returned_at}


@router.get("/issues")
async def list_issues(
    item_id: Optional[int] = None,
    open_only: bool = True,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(InventoryIssue).where(InventoryIssue.organization_id == user.organization_id)
    if item_id:
        query = query.where(InventoryIssue.item_id == item_id)
    if open_only:
        query = query.where(InventoryIssue.returned_at.is_(None))
    rows = (
        await db.execute(query.order_by(InventoryIssue.issued_at.desc()).limit(500))
    ).scalars().all()
    names = {
        item_id_value: name
        for item_id_value, name in (
            await db.execute(
                select(InventoryItem.id, InventoryItem.name).where(
                    InventoryItem.organization_id == user.organization_id
                )
            )
        ).all()
    }
    return [
        {
            "id": r.id,
            "item_id": r.item_id,
            "item_name": names.get(r.item_id),
            "quantity": r.quantity,
            "issued_to_type": r.issued_to_type,
            "issued_to_id": r.issued_to_id,
            "issued_to_name": r.issued_to_name,
            "issued_at": r.issued_at,
            "returned_at": r.returned_at,
            "notes": r.notes,
        }
        for r in rows
    ]


@router.get("/summary")
async def inventory_summary(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """What the school owns by category and status, plus what needs buying again."""
    items = (
        await db.execute(
            select(InventoryItem).where(InventoryItem.organization_id == user.organization_id)
        )
    ).scalars().all()
    by_category: dict = {}
    by_status: dict = {}
    value = 0.0
    low_stock: List[dict] = []
    for item in items:
        by_category[item.category] = by_category.get(item.category, 0) + 1
        by_status[item.status] = by_status.get(item.status, 0) + 1
        value += float(item.quantity or 0) * float(item.unit_cost or 0)
        if (item.quantity or 0) <= (item.reorder_level or 0):
            low_stock.append({"id": item.id, "name": item.name, "quantity": item.quantity,
                              "reorder_level": item.reorder_level, "unit": item.unit})
    open_loans = (
        await db.execute(
            select(func.coalesce(func.count(InventoryIssue.id), 0)).where(
                InventoryIssue.organization_id == user.organization_id,
                InventoryIssue.returned_at.is_(None),
            )
        )
    ).scalar()
    return {
        "items": len(items),
        "by_category": by_category,
        "by_status": by_status,
        "stock_value": round(value, 2),
        "open_loans": int(open_loans or 0),
        "low_stock": low_stock,
    }
