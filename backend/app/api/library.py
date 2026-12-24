from datetime import date, timedelta
from typing import List, Optional
from pydantic import BaseModel, Field
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, require_permission
from app.core.db import get_db
from app.models import (
    BookIssue,
    BookReservation,
    LibraryBook,
    SchoolClass,
    StudentProfile,
    TeacherProfile,
    User,
)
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


@router.get("/scan")
async def scan_code(
    code: str,
    user: User = Depends(require_permission("library.issue")),
    db: AsyncSession = Depends(get_db),
):
    """Resolve one scanned code to a book or a person, for the issue desk.

    A scanner types a code and presses enter, so this takes whatever it read:
    an ISBN, a copy label like BK-12, a student admission number or a staff
    employee code. It answers with what the code is and what is currently on loan
    against it, so the desk can issue or take a return without a search.
    """
    raw = (code or "").strip()
    if not raw:
        raise HTTPException(status_code=422, detail="Scan or type a code first")

    book = None
    if raw.upper().startswith("BK-"):
        try:
            book_id = int(raw[3:])
        except ValueError:
            book_id = None
        if book_id is not None:
            book = (
                await db.execute(
                    select(LibraryBook).where(
                        LibraryBook.id == book_id,
                        LibraryBook.organization_id == user.organization_id,
                    )
                )
            ).scalar_one_or_none()
    if book is None:
        book = (
            await db.execute(
                select(LibraryBook).where(
                    LibraryBook.organization_id == user.organization_id,
                    LibraryBook.isbn == raw,
                )
            )
        ).scalars().first()

    person = None
    profile = (
        await db.execute(
            select(StudentProfile, User.full_name, SchoolClass.name, SchoolClass.section)
            .join(User, User.id == StudentProfile.user_id)
            .outerjoin(SchoolClass, SchoolClass.id == StudentProfile.class_id)
            .where(
                StudentProfile.organization_id == user.organization_id,
                StudentProfile.admission_number == raw,
            )
        )
    ).first()
    if profile:
        student, full_name, class_name, section = profile
        person = {
            "kind": "student",
            "user_id": student.user_id,
            "student_id": student.id,
            "name": full_name,
            "class_name": f"{class_name} - {section}" if class_name else None,
        }
    if person is None:
        staff = (
            await db.execute(
                select(User.id, User.full_name)
                .join(TeacherProfile, TeacherProfile.user_id == User.id)
                .where(
                    TeacherProfile.organization_id == user.organization_id,
                    TeacherProfile.employee_code == raw,
                )
            )
        ).first()
        if staff:
            person = {
                "kind": "staff",
                "user_id": staff.id,
                "student_id": None,
                "name": staff.full_name,
                "class_name": None,
            }

    if book is None and person is None:
        raise HTTPException(
            status_code=404,
            detail=(
                "Nothing here matches that code. A book is its ISBN or BK-<number>; "
                "a student is their admission number; a teacher is their employee code."
            ),
        )

    open_issues = []
    query = select(BookIssue).options(selectinload(BookIssue.book)).where(
        BookIssue.organization_id == user.organization_id,
        BookIssue.status == "issued",
    )
    if book is not None:
        query = query.where(BookIssue.book_id == book.id)
    else:
        query = query.where(BookIssue.user_id == person["user_id"])
    for issue in (await db.execute(query.order_by(BookIssue.due_date))).scalars().all():
        open_issues.append({
            "issue_id": issue.id,
            "book_id": issue.book_id,
            "title": issue.book.title if issue.book else None,
            "user_id": issue.user_id,
            "issue_date": issue.issue_date,
            "due_date": issue.due_date,
            "overdue": bool(issue.due_date and issue.due_date < date.today()),
        })

    return {
        "code": raw,
        "book": None if book is None else {
            "id": book.id,
            "title": book.title,
            "author": book.author,
            "isbn": book.isbn,
            "available_copies": book.available_copies,
            "total_copies": book.total_copies,
            "rack_number": book.rack_number,
        },
        "person": person,
        "open_issues": open_issues,
    }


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


# --- Reservations and renewals ---------------------------------------------------

LOAN_DAYS = 14
MAX_RENEWALS = 2


class ReservationIn(BaseModel):
    user_id: Optional[int] = None


@router.post("/books/{book_id}/reserve")
async def reserve_book(
    book_id: int,
    data: Optional[ReservationIn] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Join the queue for a book. Staff can reserve for someone else; anyone else
    reserves for themselves. A free copy makes the reservation ready straight away."""
    book = await _get_own_book(db, user, book_id)
    target_user = (data.user_id if data and data.user_id else user.id)
    if target_user != user.id and not has_any_permission(user, "library.manage"):
        raise HTTPException(status_code=403, detail="You can only reserve a book for yourself")
    existing = (
        await db.execute(
            select(BookReservation).where(
                BookReservation.book_id == book.id,
                BookReservation.user_id == target_user,
                BookReservation.status.in_(("waiting", "ready")),
            )
        )
    ).scalar_one_or_none()
    if existing:
        return {"id": existing.id, "status": existing.status, "already": True}

    out = await _copies_out(db, book.id)
    waiting = (
        await db.execute(
            select(func.count(BookReservation.id)).where(
                BookReservation.book_id == book.id, BookReservation.status == "waiting"
            )
        )
    ).scalar_one()
    ready = out < (book.total_copies or 0) and waiting == 0
    row = BookReservation(
        organization_id=user.organization_id,
        book_id=book.id,
        user_id=target_user,
        status="ready" if ready else "waiting",
    )
    db.add(row)
    await db.commit()
    await db.refresh(row)
    return {"id": row.id, "status": row.status, "position": 0 if ready else waiting + 1, "already": False}


@router.get("/reservations")
async def list_reservations(
    user: User = Depends(get_current_user), db: AsyncSession = Depends(get_db)
):
    query = select(BookReservation).where(
        BookReservation.organization_id == user.organization_id,
        BookReservation.status.in_(("waiting", "ready")),
    )
    if not has_any_permission(user, "library.manage", "library.view"):
        query = query.where(BookReservation.user_id == user.id)
    rows = (await db.execute(query.order_by(BookReservation.created_at))).scalars().all()
    titles = {
        bid: title
        for bid, title in (
            await db.execute(
                select(LibraryBook.id, LibraryBook.title).where(
                    LibraryBook.organization_id == user.organization_id
                )
            )
        ).all()
    }
    return [
        {
            "id": r.id,
            "book_id": r.book_id,
            "book_title": titles.get(r.book_id),
            "user_id": r.user_id,
            "status": r.status,
            "created_at": r.created_at,
        }
        for r in rows
    ]


@router.delete("/reservations/{reservation_id}")
async def cancel_reservation(
    reservation_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    row = (
        await db.execute(
            select(BookReservation).where(
                BookReservation.id == reservation_id,
                BookReservation.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Reservation not found")
    if row.user_id != user.id and not has_any_permission(user, "library.manage"):
        raise HTTPException(status_code=404, detail="Reservation not found")
    row.status = "cancelled"
    await db.commit()
    return {"id": row.id, "status": row.status}


@router.post("/issues/{issue_id}/renew")
async def renew_issue(
    issue_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Extend one loan by the loan period. Refused when the book is already returned,
    when the renewals are used up, or when someone is waiting for that book."""
    row = (
        await db.execute(
            select(BookIssue).where(
                BookIssue.id == issue_id, BookIssue.organization_id == user.organization_id
            )
        )
    ).scalar_one_or_none()
    if not row:
        raise HTTPException(status_code=404, detail="Issue record not found")
    if row.user_id != user.id and not has_any_permission(user, "library.manage"):
        raise HTTPException(status_code=404, detail="Issue record not found")
    if row.return_date is not None or row.status == "returned":
        raise HTTPException(status_code=409, detail="This copy has already been returned")
    if (row.renewals or 0) >= MAX_RENEWALS:
        raise HTTPException(
            status_code=409, detail=f"This loan has already been renewed {MAX_RENEWALS} times"
        )
    waiting = (
        await db.execute(
            select(func.count(BookReservation.id)).where(
                BookReservation.book_id == row.book_id,
                BookReservation.status == "waiting",
            )
        )
    ).scalar_one()
    if waiting:
        raise HTTPException(
            status_code=409,
            detail=f"{waiting} reader(s) are waiting for this book, so it cannot be renewed",
        )
    base = row.due_date or date.today()
    row.due_date = base + timedelta(days=LOAN_DAYS)
    row.renewals = (row.renewals or 0) + 1
    await db.commit()
    return {
        "id": row.id,
        "due_date": row.due_date,
        "renewals": row.renewals,
        "renewals_left": MAX_RENEWALS - row.renewals,
    }
