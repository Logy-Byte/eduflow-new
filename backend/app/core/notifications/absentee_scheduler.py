"""Daily absentee notification scheduler & manual dispatcher (Call, SMS, WhatsApp, Email)."""
import asyncio
from datetime import date, datetime, timezone, timedelta
import logging
import os
from typing import Any, Dict, List, Optional

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.core.db import AsyncSessionLocal
from app.core.notifications.comms_service import comms_service
from app.models import CommunicationLog, Organization, StaffAttendance, StudentAttendance, StudentProfile

logger = logging.getLogger("eduflow.absentee_scheduler")

IST = timezone(timedelta(hours=5, minutes=30))
_last_auto_run_date: Optional[date] = None
_last_auto_run_summary: Optional[Dict[str, Any]] = None


def scheduler_config() -> Dict[str, Any]:
    enabled = os.getenv("ABSENTEE_SCHEDULER_ENABLED", "true").strip().lower() not in ("0", "false", "no")
    run_time = os.getenv("ABSENTEE_SCHEDULER_TIME_IST", "10:30").strip()
    channels = [
        c.strip().lower()
        for c in os.getenv("ABSENTEE_SCHEDULER_CHANNELS", "call,sms,whatsapp,email").split(",")
        if c.strip()
    ]
    return {
        "enabled": enabled,
        "run_time_ist": run_time,
        "channels": channels,
        "last_run_date": _last_auto_run_date.isoformat() if _last_auto_run_date else None,
        "last_run_summary": _last_auto_run_summary,
    }


async def dispatch_absentee_notifications(
    db: AsyncSession,
    *,
    org_id: Optional[int] = None,
    target_date: Optional[date] = None,
    class_id: Optional[int] = None,
    channels: Optional[List[str]] = None,
    include_staff: bool = False,
    triggered_by_user_id: Optional[int] = None,
) -> Dict[str, Any]:
    """Send absentee notifications (Call/SMS/WhatsApp/Email) for a date, skipping already-notified targets."""
    att_date = target_date or datetime.now(IST).date()
    active_channels = {c.strip().lower() for c in (channels or ["call", "sms", "whatsapp", "email"]) if c.strip()}

    q = (
        select(StudentAttendance)
        .options(
            selectinload(StudentAttendance.student).selectinload(StudentProfile.user),
        )
        .where(StudentAttendance.date == att_date, StudentAttendance.status == "absent")
    )
    if org_id is not None:
        q = q.where(StudentAttendance.organization_id == org_id)
    if class_id is not None:
        q = q.where(StudentAttendance.class_id == class_id)

    absent_rows = (await db.execute(q)).scalars().all()

    # Load org names
    org_ids = {r.organization_id for r in absent_rows}
    org_names: Dict[int, str] = {}
    if org_ids:
        orgs = (await db.execute(select(Organization).where(Organization.id.in_(org_ids)))).scalars().all()
        org_names = {o.id: o.name for o in orgs}

    # Check already-sent today to avoid duplicate calls on repeated scheduler/manual runs
    day_start = datetime(att_date.year, att_date.month, att_date.day, tzinfo=timezone.utc)
    log_q = select(CommunicationLog.recipient_target, CommunicationLog.channel, CommunicationLog.organization_id).where(
        CommunicationLog.category == "attendance",
        CommunicationLog.created_at >= day_start,
        CommunicationLog.status.in_(["sent", "queued"]),
    )
    if org_id is not None:
        log_q = log_q.where(CommunicationLog.organization_id == org_id)
    already_sent = {(t, ch, oid) for (t, ch, oid) in (await db.execute(log_q)).all()}

    notified_students = 0
    skipped_already_notified = 0
    dispatched_messages = 0

    for rec in absent_rows:
        sp = rec.student
        if not sp:
            continue
        school_name = org_names.get(rec.organization_id, "EduFlow")
        student_name = sp.user.full_name if sp.user else f"Student #{sp.id}"
        parent_name = sp.parent_name or f"Parent of {student_name}"
        target_phone = (sp.parent_phone or sp.emergency_contact or (sp.user.phone if sp.user else "") or "").strip()
        target_email = (sp.parent_email or (sp.user.email if sp.user else "") or "").strip().lower()
        msg_text = (
            f"Absence Alert from {school_name}: Your child {student_name} was marked absent on {att_date}. "
            f"Please contact the school office or submit a leave note in the parent portal."
        )

        sent_for_student = False
        if target_phone:
            for ch in ("call", "sms", "whatsapp"):
                if ch not in active_channels:
                    continue
                if (target_phone, ch, rec.organization_id) in already_sent:
                    continue
                await comms_service.send_hub_message(
                    channel=ch,
                    to_phone=target_phone,
                    category="attendance",
                    recipient_name=parent_name,
                    text=msg_text,
                    call_mode="one_way_tts" if ch == "call" else None,
                    context={"student_name": student_name, "date": str(att_date), "school_name": school_name},
                    db=db,
                    org_id=rec.organization_id,
                    sent_by=triggered_by_user_id,
                    action_key="attendance_absent",
                )
                already_sent.add((target_phone, ch, rec.organization_id))
                dispatched_messages += 1
                sent_for_student = True

        if target_email and "email" in active_channels:
            if (target_email, "email", rec.organization_id) not in already_sent:
                await comms_service.send_categorized_email(
                    category="attendance",
                    to_email=target_email,
                    recipient_name=parent_name,
                    context={"student_name": student_name, "date": str(att_date), "school_name": school_name},
                    db=db,
                    org_id=rec.organization_id,
                    sent_by=triggered_by_user_id,
                    action_key="attendance_absent",
                )
                already_sent.add((target_email, "email", rec.organization_id))
                dispatched_messages += 1
                sent_for_student = True

        if sent_for_student:
            notified_students += 1
        else:
            skipped_already_notified += 1

    notified_staff = 0
    if include_staff:
        sq = (
            select(StaffAttendance)
            .options(selectinload(StaffAttendance.user))
            .where(StaffAttendance.date == att_date, StaffAttendance.status == "absent")
        )
        if org_id is not None:
            sq = sq.where(StaffAttendance.organization_id == org_id)
        for srec in (await db.execute(sq)).scalars().all():
            u = srec.user
            if not u:
                continue
            school_name = org_names.get(srec.organization_id, "EduFlow")
            st_msg = f"Staff Absence Alert from {school_name}: {u.full_name} is marked absent on {att_date}."
            sent_for_staff = False
            if u.phone:
                for ch in ("call", "sms", "whatsapp"):
                    if ch in active_channels and (u.phone, ch, srec.organization_id) not in already_sent:
                        await comms_service.send_hub_message(
                            channel=ch,
                            to_phone=u.phone,
                            category="attendance",
                            recipient_name=u.full_name,
                            text=st_msg,
                            call_mode="one_way_tts" if ch == "call" else None,
                            db=db,
                            org_id=srec.organization_id,
                            sent_by=triggered_by_user_id,
                        )
                        already_sent.add((u.phone, ch, srec.organization_id))
                        dispatched_messages += 1
                        sent_for_staff = True
            if u.email and "email" in active_channels and (u.email.lower(), "email", srec.organization_id) not in already_sent:
                await comms_service.send_categorized_email(
                    category="attendance",
                    to_email=u.email.lower(),
                    recipient_name=u.full_name,
                    context={"student_name": u.full_name, "date": str(att_date), "school_name": school_name},
                    db=db,
                    org_id=srec.organization_id,
                    sent_by=triggered_by_user_id,
                )
                already_sent.add((u.email.lower(), "email", srec.organization_id))
                dispatched_messages += 1
                sent_for_staff = True
            if sent_for_staff:
                notified_staff += 1

    await db.commit()
    return {
        "date": str(att_date),
        "absent_students_found": len(absent_rows),
        "notified_students": notified_students,
        "skipped_already_notified": skipped_already_notified,
        "notified_staff": notified_staff,
        "dispatched_messages": dispatched_messages,
        "channels": sorted(active_channels),
    }


async def absentee_scheduler_loop() -> None:
    """Background loop running once per day after ABSENTEE_SCHEDULER_TIME_IST."""
    global _last_auto_run_date, _last_auto_run_summary
    while True:
        try:
            cfg = scheduler_config()
            if cfg["enabled"]:
                now_ist = datetime.now(IST)
                today_ist = now_ist.date()
                try:
                    hh, mm = map(int, cfg["run_time_ist"].split(":"))
                except Exception:
                    hh, mm = 10, 30
                if (_last_auto_run_date != today_ist) and ((now_ist.hour, now_ist.minute) >= (hh, mm)):
                    async with AsyncSessionLocal() as db:
                        summary = await dispatch_absentee_notifications(
                            db,
                            target_date=today_ist,
                            channels=cfg["channels"],
                            include_staff=True,
                        )
                    _last_auto_run_date = today_ist
                    _last_auto_run_summary = summary
                    logger.info("Daily absentee scheduler ran: %s", summary)
        except asyncio.CancelledError:
            raise
        except Exception as exc:
            logger.warning("Absentee scheduler tick error: %s", exc)
        await asyncio.sleep(60)
