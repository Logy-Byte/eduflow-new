from datetime import date
from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, require_permission
from app.core.db import get_db
from app.models import BookIssue, LibraryBook, User
from app.schemas.schemas import BookIssueRequest, LibraryBookCreate, LibraryBookOut, ReturnBookRequest

router = APIRouter(prefix="/library", tags=["Library Management"])


@router.get("/books", response_model=List[LibraryBookOut])
async def list_books(
    search: Optional[str] = None,
    category: Optional[str] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    query = select(LibraryBook).where(LibraryBook.organization_id == user.organization_id)
    if category:
        query = query.where(LibraryBook.category == category)

    res = await db.execute(query.order_by(LibraryBook.title))
    books = res.scalars().all()

    if search:
        s = search.lower()
        books = [b for b in books if s in b.title.lower() or s in b.author.lower() or (b.isbn and s in b.isbn.lower())]

    return books


@router.post("/books", response_model=LibraryBookOut)
async def add_book(
    data: LibraryBookCreate,
    user: User = Depends(require_permission("library.manage")),
    db: AsyncSession = Depends(get_db),
):
    book = LibraryBook(
        organization_id=user.organization_id,
        campus_id=user.campus_id,
        title=data.title,
        author=data.author,
        isbn=data.isbn,
        category=data.category or "General",
        total_copies=data.total_copies,
        available_copies=data.total_copies,
        rack_number=data.rack_number,
    )
    db.add(book)
    await db.commit()
    await db.refresh(book)
    return book


@router.post("/issue")
async def issue_book(
    data: BookIssueRequest,
    user: User = Depends(require_permission("library.issue")),
    db: AsyncSession = Depends(get_db),
):
    res_b = await db.execute(select(LibraryBook).where(LibraryBook.id == data.book_id, LibraryBook.organization_id == user.organization_id))
    book = res_b.scalar_one_or_none()
    if not book:
        raise HTTPException(status_code=404, detail="Book not found")
    if book.available_copies <= 0:
        raise HTTPException(status_code=400, detail="No copies currently available")
    res_u = await db.execute(select(User.id).where(User.id == data.user_id, User.organization_id == user.organization_id))
    if res_u.scalar_one_or_none() is None:
        raise HTTPException(status_code=422, detail="user_id does not exist in this institution")

    issue = BookIssue(
        organization_id=user.organization_id,
        book_id=book.id,
        user_id=data.user_id,
        issue_date=date.today(),
        due_date=data.due_date,
        status="issued",
    )
    book.available_copies -= 1
    db.add(issue)
    await db.commit()
    return {"status": "success", "message": f"Book '{book.title}' issued successfully", "issue_id": issue.id}


@router.get("/issues")
async def list_issues(
    status: Optional[str] = "issued",
    user: User = Depends(require_permission("library.issue")),
    db: AsyncSession = Depends(get_db),
):
    """Books that are out (default) or returned, newest first, for the return screen."""
    q = (
        select(BookIssue)
        .options(selectinload(BookIssue.book), selectinload(BookIssue.user))
        .where(BookIssue.organization_id == user.organization_id)
        .order_by(BookIssue.id.desc())
        .limit(500)
    )
    if status:
        q = q.where(BookIssue.status == status)
    rows = (await db.execute(q)).scalars().all()
    return [
        {
            "id": i.id,
            "book_id": i.book_id,
            "book_title": i.book.title if i.book else None,
            "user_id": i.user_id,
            "user_name": i.user.full_name if i.user else None,
            "issue_date": i.issue_date.isoformat() if i.issue_date else None,
            "due_date": i.due_date.isoformat() if i.due_date else None,
            "status": i.status,
        }
        for i in rows
    ]


@router.post("/issues/{issue_id}/return")
async def return_book(
    issue_id: int,
    data: ReturnBookRequest,
    user: User = Depends(require_permission("library.issue")),
    db: AsyncSession = Depends(get_db),
):
    res_i = await db.execute(
        select(BookIssue).options(selectinload(BookIssue.book)).where(BookIssue.id == issue_id, BookIssue.organization_id == user.organization_id)
    )
    issue = res_i.scalar_one_or_none()
    if not issue:
        raise HTTPException(status_code=404, detail="Issue record not found")
    if issue.status == "returned":
        raise HTTPException(status_code=409, detail="This book was already returned")
    if data.fine_amount < 0:
        raise HTTPException(status_code=422, detail="fine_amount cannot be negative")

    issue.return_date = date.today()
    issue.fine_amount = data.fine_amount
    issue.status = "returned"
    if issue.book:
        issue.book.available_copies += 1

    await db.commit()
    return {"status": "success", "message": "Book returned successfully"}


class LibraryBookUpdate(BaseModel):
    title: Optional[str] = Field(None, min_length=1, max_length=200)
    author: Optional[str] = Field(None, min_length=1, max_length=120)
    isbn: Optional[str] = Field(None, max_length=40)
    category: Optional[str] = Field(None, min_length=1, max_length=80)
    total_copies: Optional[int] = Field(None, ge=0, le=100000)
    rack_number: Optional[str] = Field(None, max_length=40)


async def _get_own_book(db: AsyncSession, user: User, book_id: int) -> LibraryBook:
    res = await db.execute(
        select(LibraryBook).where(LibraryBook.id == book_id, LibraryBook.organization_id == user.organization_id)
    )
    book = res.scalar_one_or_none()
    if book is None:
        raise HTTPException(status_code=404, detail="Book not found")
    return book


async def _copies_out(db: AsyncSession, book_id: int) -> int:
    res = await db.execute(
        select(func.count(BookIssue.id)).where(BookIssue.book_id == book_id, BookIssue.status != "returned")
    )
    return res.scalar_one()


@router.put("/books/{book_id}", response_model=LibraryBookOut)
async def update_book(
    book_id: int,
    data: LibraryBookUpdate,
    user: User = Depends(require_permission("library.manage")),
    db: AsyncSession = Depends(get_db),
):
    book = await _get_own_book(db, user, book_id)
    changes = data.model_dump(exclude_unset=True)
    for required in ("title", "author", "category", "total_copies"):
        if required in changes and changes[required] is None:
            raise HTTPException(status_code=422, detail=f"{required} cannot be empty")
    if "total_copies" in changes:
        out = await _copies_out(db, book.id)
        if changes["total_copies"] < out:
            raise HTTPException(
                status_code=409,
                detail=f"{out} cop{'y is' if out == 1 else 'ies are'} still issued, so the total cannot be below {out}.",
            )
        book.available_copies = changes["total_copies"] - out
    for key, value in changes.items():
        setattr(book, key, value)
    await db.commit()
    await db.refresh(book)
    return book


@router.delete("/books/{book_id}")
async def delete_book(
    book_id: int,
    user: User = Depends(require_permission("library.manage")),
    db: AsyncSession = Depends(get_db),
):
    book = await _get_own_book(db, user, book_id)
    n = (await db.execute(select(func.count(BookIssue.id)).where(BookIssue.book_id == book.id))).scalar_one()
    if n:
        raise HTTPException(
            status_code=409,
            detail=f"This book has {n} issue record(s), so it cannot be deleted. Set its copies to 0 instead.",
        )
    await db.delete(book)
    await db.commit()
    return {"deleted": True, "id": book_id}
