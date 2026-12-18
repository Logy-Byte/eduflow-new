"""Staff Leave Management & Multi-Step Student Leave Approval Workflow API."""
from datetime import date, datetime, timedelta, timezone
from typing import Literal, Optional
from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.api.deps import get_current_user, has_any_permission, own_student_ids, require_permission
from app.core.db import get_db
from app.core.notifications.comms_service import comms_service
from app.models import (
    LeaveApprovalLog,
    LeavePolicy,
    LeaveRequest,
    StaffAttendance,
    StudentAttendance,
    StudentProfile,
    User,
)

router = APIRouter(prefix="/leaves", tags=["Staff & Student Leave Workflow"])

SUPPORT_TYPES = {"support_staff", "staff", "accountant", "librarian", "driver", "security", "clerk", "lab_assistant"}


class LeavePolicyCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=80)
    code: str = Field(..., min_length=1, max_length=20)
    applies_to: Literal["all", "staff", "student"] = "all"
    annual_quota: int = Field(default=12, ge=0, le=365)
    requires_approval_levels: int = Field(default=1, ge=1, le=2)
    is_paid: bool = True


class LeaveApplyRequest(BaseModel):
    leave_type: str = Field(..., min_length=1, max_length=40)
    start_date: date
    end_date: date
    reason: str = Field(..., min_length=3, max_length=2000)
    student_id: Optional[int] = None  # Required when a parent applies for a child; optional for students
    attachment_url: Optional[str] = Field(default=None, max_length=500)


class LeaveWorkflowAction(BaseModel):
    action: Literal["approve", "forward", "reject", "cancel"]
    remarks: Optional[str] = Field(default=None, max_length=300)


def _leave_out(lv: LeaveRequest) -> dict:
    return {
        "id": lv.id,
        "applicant_user_id": lv.applicant_user_id,
        "applicant_name": lv.applicant.full_name if lv.applicant else None,
        "student_id": lv.student_id,
        "applicant_type": lv.applicant_type,
        "leave_type": lv.leave_type,
        "start_date": str(lv.start_date),
        "end_date": str(lv.end_date),
        "total_days": lv.total_days,
        "reason": lv.reason,
        "attachment_url": lv.attachment_url,
        "current_step": lv.current_step,
        "required_steps": lv.required_steps,
        "status": lv.status,
        "decision_remarks": lv.decision_remarks,
        "final_decision_at": lv.final_decision_at.isoformat() if lv.final_decision_at else None,
        "created_at": lv.created_at.isoformat() if lv.created_at else None,
        "workflow_logs": [
            {
                "id": lg.id,
                "step_number": lg.step_number,
                "approver_role": lg.approver_role,
                "approver_id": lg.approver_id,
                "action": lg.action,
                "remarks": lg.remarks,
                "acted_at": lg.acted_at.isoformat() if lg.acted_at else None,
            }
            for lg in sorted(lv.logs or [], key=lambda x: x.id)
        ],
    }


@router.get("/policies")
async def list_leave_policies(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.execute(
            select(LeavePolicy)
            .where(LeavePolicy.organization_id == user.organization_id, LeavePolicy.is_active == True)
            .order_by(LeavePolicy.id)
        )
    ).scalars().all()
    return [
        {
            "id": p.id,
            "name": p.name,
            "code": p.code,
            "applies_to": p.applies_to,
            "annual_quota": p.annual_quota,
            "requires_approval_levels": p.requires_approval_levels,
            "is_paid": p.is_paid,
        }
        for p in rows
    ]


@router.post("/policies", status_code=201)
async def create_leave_policy(
    body: LeavePolicyCreate,
    user: User = Depends(require_permission("leaves.manage")),
    db: AsyncSession = Depends(get_db),
):
    code = body.code.strip().upper()
    dup = (
        await db.execute(
            select(LeavePolicy.id).where(LeavePolicy.organization_id == user.organization_id, LeavePolicy.code == code)
        )
    ).first()
    if dup:
        raise HTTPException(status_code=409, detail="Leave policy code already exists")
    p = LeavePolicy(
        organization_id=user.organization_id,
        name=body.name.strip(),
        code=code,
        applies_to=body.applies_to,
        annual_quota=body.annual_quota,
        requires_approval_levels=body.requires_approval_levels,
        is_paid=body.is_paid,
        is_active=True,
    )
    db.add(p)
    await db.commit()
    await db.refresh(p)
    return {
        "id": p.id,
        "name": p.name,
        "code": p.code,
        "applies_to": p.applies_to,
        "annual_quota": p.annual_quota,
        "requires_approval_levels": p.requires_approval_levels,
        "is_paid": p.is_paid,
    }


@router.get("/balances")
async def get_leave_balances(
    user_id: Optional[int] = Query(default=None),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    target_uid = user.id
    if user_id and user_id != user.id:
        if not has_any_permission(user, "leaves.approve_staff", "leaves.approve_student", "leaves.manage"):
            raise HTTPException(status_code=403, detail="Cannot view another user's leave balance")
        target_uid = user_id

    policies = (
        await db.execute(
            select(LeavePolicy).where(LeavePolicy.organization_id == user.organization_id, LeavePolicy.is_active == True)
        )
    ).scalars().all()
    year_start = date(date.today().year, 1, 1)
    approved = (
        await db.execute(
            select(LeaveRequest).where(
                LeaveRequest.organization_id == user.organization_id,
                LeaveRequest.applicant_user_id == target_uid,
                LeaveRequest.status == "approved",
                LeaveRequest.start_date >= year_start,
            )
        )
    ).scalars().all()

    used_by_type = {}
    for lv in approved:
        k = (lv.leave_type or "").upper()
        used_by_type[k] = used_by_type.get(k, 0.0) + float(lv.total_days or 0.0)

    return {
        "user_id": target_uid,
        "year": date.today().year,
        "balances": [
            {
                "code": p.code,
                "name": p.name,
                "annual_quota": p.annual_quota,
                "used_days": round(used_by_type.get(p.code.upper(), 0.0), 1),
                "remaining_days": round(max(0.0, float(p.annual_quota) - used_by_type.get(p.code.upper(), 0.0)), 1),
            }
            for p in policies
        ],
    }


@router.get("/requests")
async def list_leave_requests(
    status_filter: Optional[Literal["pending", "in_review", "approved", "rejected", "cancelled"]] = Query(
        default=None, alias="status"
    ),
    applicant_type: Optional[Literal["student", "teacher", "support_staff"]] = None,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    q = (
        select(LeaveRequest)
        .options(selectinload(LeaveRequest.applicant), selectinload(LeaveRequest.logs))
        .where(LeaveRequest.organization_id == user.organization_id)
    )
    can_manage = has_any_permission(user, "leaves.manage")
    can_student = has_any_permission(user, "leaves.approve_student")
    can_staff = has_any_permission(user, "leaves.approve_staff")

    if not can_manage:
        if can_student and can_staff:
            pass
        elif can_student:
            q = q.where((LeaveRequest.applicant_type == "student") | (LeaveRequest.applicant_user_id == user.id))
        elif can_staff:
            q = q.where(
                LeaveRequest.applicant_type.in_(["teacher", "support_staff"])
                | (LeaveRequest.applicant_user_id == user.id)
            )
        else:
            own_students = await own_student_ids(db, user)
            if own_students:
                q = q.where(
                    (LeaveRequest.applicant_user_id == user.id) | (LeaveRequest.student_id.in_(own_students))
                )
            else:
                q = q.where(LeaveRequest.applicant_user_id == user.id)

    if status_filter:
        q = q.where(LeaveRequest.status == status_filter)
    if applicant_type:
        q = q.where(LeaveRequest.applicant_type == applicant_type)

    rows = (await db.execute(q.order_by(LeaveRequest.id.desc()))).scalars().all()
    return [_leave_out(r) for r in rows]


@router.post("/requests", status_code=201)
async def apply_leave(
    body: LeaveApplyRequest,
    background_tasks: BackgroundTasks,
    user: User = Depends(require_permission("leaves.apply")),
    db: AsyncSession = Depends(get_db),
):
    if body.end_date < body.start_date:
        raise HTTPException(status_code=422, detail="End date cannot be before start date")

    total_days = float((body.end_date - body.start_date).days + 1)
    student_id: Optional[int] = None
    role_key = (user.role.key if user.role else user.user_type or "").lower()

    if body.student_id is not None or role_key in ("student", "parent"):
        own = await own_student_ids(db, user)
        if body.student_id is not None:
            if body.student_id not in own and not has_any_permission(user, "leaves.manage"):
                raise HTTPException(status_code=403, detail="You can only submit leave requests for your own child")
            student_id = body.student_id
        elif own:
            student_id = next(iter(own))
        else:
            raise HTTPException(status_code=400, detail="Student profile not linked to this account")
        applicant_type = "student"
    elif (user.user_type or "").lower() in SUPPORT_TYPES or role_key in SUPPORT_TYPES:
        applicant_type = "support_staff"
    else:
        applicant_type = "teacher"

    # Determine workflow depth from LeavePolicy (or escalate multi-day student leaves > 3 days to 2 levels)
    code_norm = body.leave_type.strip().upper()
    pol = (
        await db.execute(
            select(LeavePolicy).where(
                LeavePolicy.organization_id == user.organization_id,
                LeavePolicy.code == code_norm,
                LeavePolicy.is_active == True,
            )
        )
    ).scalar_one_or_none()
    required_steps = pol.requires_approval_levels if pol else (2 if (applicant_type == "student" and total_days > 3) else 1)

    req = LeaveRequest(
        organization_id=user.organization_id,
        applicant_user_id=user.id,
        student_id=student_id,
        applicant_type=applicant_type,
        leave_type=body.leave_type.strip(),
        start_date=body.start_date,
        end_date=body.end_date,
        total_days=total_days,
        reason=body.reason.strip(),
        attachment_url=body.attachment_url,
        current_step=1,
        required_steps=required_steps,
        status="pending",
    )
    db.add(req)
    await db.flush()
    db.add(
        LeaveApprovalLog(
            organization_id=user.organization_id,
            leave_request_id=req.id,
            step_number=1,
            approver_role=role_key,
            approver_id=user.id,
            action="submitted",
            remarks=body.reason.strip()[:300],
        )
    )
    await db.commit()

    req = (
        await db.execute(
            select(LeaveRequest)
            .options(selectinload(LeaveRequest.applicant), selectinload(LeaveRequest.logs))
            .where(LeaveRequest.id == req.id)
        )
    ).scalar_one()
    return _leave_out(req)


async def _sync_attendance_on_approval(db: AsyncSession, lv: LeaveRequest, approver_id: int) -> None:
    cur = lv.start_date
    while cur <= lv.end_date:
        if lv.applicant_type == "student" and lv.student_id:
            sp = (
                await db.execute(
                    select(StudentProfile).where(
                        StudentProfile.id == lv.student_id,
                        StudentProfile.organization_id == lv.organization_id,
                    )
                )
            ).scalar_one_or_none()
            if sp and sp.class_id:
                existing = (
                    await db.execute(
                        select(StudentAttendance).where(
                            StudentAttendance.organization_id == lv.organization_id,
                            StudentAttendance.student_id == sp.id,
                            StudentAttendance.date == cur,
                        )
                    )
                ).scalar_one_or_none()
                if existing:
                    existing.status = "excused"
                    existing.remarks = f"Approved leave ({lv.leave_type})"
                    existing.marked_by = approver_id
                else:
                    db.add(
                        StudentAttendance(
                            organization_id=lv.organization_id,
                            student_id=sp.id,
                            class_id=sp.class_id,
                            date=cur,
                            status="excused",
                            remarks=f"Approved leave ({lv.leave_type})",
                            marked_by=approver_id,
                        )
                    )
        else:
            existing_staff = (
                await db.execute(
                    select(StaffAttendance).where(
                        StaffAttendance.organization_id == lv.organization_id,
                        StaffAttendance.user_id == lv.applicant_user_id,
                        StaffAttendance.date == cur,
                    )
                )
            ).scalar_one_or_none()
            cat = "support" if lv.applicant_type == "support_staff" else "teaching"
            if existing_staff:
                existing_staff.status = "leave"
                existing_staff.remarks = f"Approved leave ({lv.leave_type})"
                existing_staff.marked_by = approver_id
            else:
                db.add(
                    StaffAttendance(
                        organization_id=lv.organization_id,
                        user_id=lv.applicant_user_id,
                        date=cur,
                        staff_category=cat,
                        status="leave",
                        remarks=f"Approved leave ({lv.leave_type})",
                        marked_by=approver_id,
                    )
                )
        cur += timedelta(days=1)


@router.post("/requests/{request_id}/action")
async def process_leave_workflow(
    request_id: int,
    body: LeaveWorkflowAction,
    background_tasks: BackgroundTasks,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    lv = (
        await db.execute(
            select(LeaveRequest)
            .options(selectinload(LeaveRequest.applicant), selectinload(LeaveRequest.logs))
            .where(LeaveRequest.id == request_id, LeaveRequest.organization_id == user.organization_id)
        )
    ).scalar_one_or_none()
    if not lv:
        raise HTTPException(status_code=404, detail="Leave request not found")

    if lv.status in ("approved", "rejected", "cancelled"):
        raise HTTPException(status_code=409, detail=f"Leave request is already {lv.status}")

    if body.action == "cancel":
        own_students = await own_student_ids(db, user)
        if lv.applicant_user_id != user.id and (lv.student_id not in own_students) and not has_any_permission(user, "leaves.manage"):
            raise HTTPException(status_code=403, detail="Only the applicant or an admin can cancel this leave")
        lv.status = "cancelled"
        lv.final_decision_by = user.id
        lv.final_decision_at = datetime.now(timezone.utc)
        lv.decision_remarks = body.remarks
        db.add(
            LeaveApprovalLog(
                organization_id=user.organization_id,
                leave_request_id=lv.id,
                step_number=lv.current_step,
                approver_role=user.role.key if user.role else user.user_type,
                approver_id=user.id,
                action="cancelled",
                remarks=body.remarks,
            )
        )
        await db.commit()
        return _leave_out(lv)

    # Approval / Forward / Reject permission check
    if lv.applicant_type == "student":
        if not has_any_permission(user, "leaves.approve_student", "leaves.manage"):
            raise HTTPException(status_code=403, detail="Missing permission to review student leaves")
        if lv.current_step >= 2 and not has_any_permission(user, "leaves.manage", "leaves.approve_staff"):
            # Escalated step 2 requires higher authority (principal/admin/leaves.manage)
            raise HTTPException(status_code=403, detail="Step 2 escalated student leave requires Principal/Admin approval")
    else:
        if not has_any_permission(user, "leaves.approve_staff", "leaves.manage"):
            raise HTTPException(status_code=403, detail="Missing permission to review staff leaves")

    role_label = user.role.key if user.role else user.user_type
    now = datetime.now(timezone.utc)

    if body.action == "forward":
        if lv.current_step >= 2:
            raise HTTPException(status_code=400, detail="Leave request is already at the final approval step")
        lv.current_step = 2
        lv.required_steps = max(2, lv.required_steps or 2)
        lv.status = "in_review"
        db.add(
            LeaveApprovalLog(
                organization_id=user.organization_id,
                leave_request_id=lv.id,
                step_number=1,
                approver_role=role_label,
                approver_id=user.id,
                action="forwarded",
                remarks=body.remarks or "Escalated to Principal / Final Approver",
            )
        )
        await db.commit()
    elif body.action == "approve":
        # If multi-step leave at step 1 and reviewer isn't final authority (leaves.manage), auto-forward to step 2
        if lv.required_steps > 1 and lv.current_step == 1 and not has_any_permission(user, "leaves.manage"):
            lv.current_step = 2
            lv.status = "in_review"
            db.add(
                LeaveApprovalLog(
                    organization_id=user.organization_id,
                    leave_request_id=lv.id,
                    step_number=1,
                    approver_role=role_label,
                    approver_id=user.id,
                    action="forwarded",
                    remarks=body.remarks or "Step 1 cleared; forwarded for Step 2 approval",
                )
            )
            await db.commit()
        else:
            lv.status = "approved"
            lv.final_decision_by = user.id
            lv.final_decision_at = now
            lv.decision_remarks = body.remarks
            db.add(
                LeaveApprovalLog(
                    organization_id=user.organization_id,
                    leave_request_id=lv.id,
                    step_number=lv.current_step,
                    approver_role=role_label,
                    approver_id=user.id,
                    action="approved",
                    remarks=body.remarks,
                )
            )
            await _sync_attendance_on_approval(db, lv, user.id)
            await db.commit()
    else:  # reject
        lv.status = "rejected"
        lv.final_decision_by = user.id
        lv.final_decision_at = now
        lv.decision_remarks = body.remarks
        db.add(
            LeaveApprovalLog(
                organization_id=user.organization_id,
                leave_request_id=lv.id,
                step_number=lv.current_step,
                approver_role=role_label,
                approver_id=user.id,
                action="rejected",
                remarks=body.remarks,
            )
        )
        await db.commit()

    # Notify applicant via Mailflow categorized email + SMS (when final decision reached)
    if lv.status in ("approved", "rejected") and lv.applicant and lv.applicant.email:
        background_tasks.add_task(
            comms_service.send_categorized_email,
            category="leaves_workflow",
            to_email=lv.applicant.email,
            recipient_name=lv.applicant.full_name,
            context={
                "recipient_name": lv.applicant.full_name,
                "task_title": f"Leave Request ({lv.leave_type}: {lv.start_date} to {lv.end_date})",
                "old_status": "pending",
                "new_status": lv.status.upper(),
                "updated_by": user.full_name,
                "task_url": "/leaves",
            },
        )
        if lv.applicant.phone:
            background_tasks.add_task(
                comms_service.send_hub_message,
                channel="sms",
                to_phone=lv.applicant.phone,
                category="leaves_workflow",
                recipient_name=lv.applicant.full_name,
                text=f"EduFlow Leave Update: Your {lv.leave_type} ({lv.start_date} to {lv.end_date}) has been {lv.status}.",
            )

    lv = (
        await db.execute(
            select(LeaveRequest)
            .options(selectinload(LeaveRequest.applicant), selectinload(LeaveRequest.logs))
            .where(LeaveRequest.id == lv.id)
        )
    ).scalar_one()
    return _leave_out(lv)
