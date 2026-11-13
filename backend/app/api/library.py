from datetime import date
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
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

    issue.return_date = date.today()
    issue.fine_amount = data.fine_amount
    issue.status = "returned"
    if issue.book:
        issue.book.available_copies += 1

    await db.commit()
    return {"status": "success", "message": "Book returned successfully"}
