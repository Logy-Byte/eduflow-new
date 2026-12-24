"""Multi-Channel Communications Hub API (Categorized Email, SMS, Voice Calls, WhatsApp, Campaigns & DND)."""
import os
import uuid
from typing import Any, Dict, List, Literal, Optional
from fastapi import APIRouter, Depends, File, HTTPException, Query, Request, UploadFile
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.api.deps import require_permission
from app.core.db import get_db
from app.core.notifications.comms_service import COMMUNICATION_CATEGORIES, comms_service
from app.core.notifications.email_service import email_service
from app.models import CommunicationCampaign, CommunicationLog, CommunicationOptOut, StudentProfile, User

router = APIRouter(prefix="/communications", tags=["Communications (Email, SMS & Calls)"])


class CategorizedEmailRequest(BaseModel):
    category: str = Field(default="general")
    template_key: Optional[str] = None
    to_emails: List[str] = Field(default_factory=list)
    audience: Optional[Literal["all", "students", "parents", "teachers", "support_staff"]] = None
    class_id: Optional[int] = None
    context: Dict[str, Any] = Field(default_factory=dict)


class HubMessageRequest(BaseModel):
    category: str = Field(default="general")
    to_phones: List[str] = Field(default_factory=list)
    audience: Optional[Literal["all", "students", "parents", "teachers", "support_staff"]] = None
    class_id: Optional[int] = None
    template_key: Optional[str] = None
    channel_id: Optional[str] = None
    text: Optional[str] = None
    audio_url: Optional[str] = None
    call_mode: Literal["one_way_tts", "one_way_audio", "interactive_ai"] = "one_way_tts"
    context: Dict[str, Any] = Field(default_factory=dict)
    consent: Optional[str] = None


BROADCAST_PRESETS = [
    {
        "key": "holiday_reason",
        "label": "Holiday Announcement",
        "category": "general",
        "subject": "Holiday Notice — {{school_name}}",
        "text": "Dear Parent, please note that {{school_name}} is declared a holiday today due to {{reason}}. Regular classes will resume as scheduled.",
    },
    {
        "key": "low_performance",
        "label": "Student Performance Alert",
        "category": "academic",
        "subject": "Academic Progress Update — {{school_name}}",
        "text": "Dear Parent, this is an academic update from {{school_name}}: your child needs extra attention in recent assessments/classwork. Please connect with the class teacher.",
    },
    {
        "key": "absentee_alert",
        "label": "Absentee Intimation",
        "category": "attendance",
        "subject": "Absence Alert — {{school_name}}",
        "text": "Dear Parent, your child was marked absent today at {{school_name}}. Please inform the school office with the reason.",
    },
    {
        "key": "ptm_reminder",
        "label": "Parent-Teacher Meeting",
        "category": "general",
        "subject": "Parent-Teacher Meeting Reminder",
        "text": "Dear Parent, you are invited to the Parent-Teacher Meeting at {{school_name}} to discuss your child's progress.",
    },
    {
        "key": "emergency_alert",
        "label": "Emergency / Urgent Circular",
        "category": "general",
        "subject": "Urgent Notice from {{school_name}}",
        "text": "Urgent notice from {{school_name}}: please check the parent portal or contact the school office immediately.",
    },
]


async def _resolve_audience_targets(
    db: AsyncSession,
    org_id: int,
    audience: Optional[str],
    class_id: Optional[int],
) -> List[Dict[str, Optional[str]]]:
    targets: List[Dict[str, Optional[str]]] = []
    seen = set()

    if class_id is not None or audience in ("students", "parents"):
        st_q = select(StudentProfile, User).join(User, StudentProfile.user_id == User.id).where(
            StudentProfile.organization_id == org_id,
            User.is_active == True,
        )
        if class_id is not None:
            st_q = st_q.where(StudentProfile.class_id == class_id)
        rows = (await db.execute(st_q)).all()
        for sp, u in rows:
            if audience == "parents":
                email = (sp.parent_email or u.email or "").strip()
                phone = (sp.parent_phone or sp.emergency_contact or u.phone or "").strip()
                name = sp.parent_name or f"Parent of {u.full_name}"
            else:
                email = (u.email or "").strip()
                phone = (u.phone or sp.parent_phone or "").strip()
                name = u.full_name
            key = (email, phone)
            if key not in seen:
                seen.add(key)
                targets.append({"name": name, "email": email, "phone": phone})
        if audience in ("students", "parents") or class_id is not None:
            return targets

    u_q = select(User).where(User.organization_id == org_id, User.is_active == True)
    if audience == "teachers":
        u_q = u_q.where(User.user_type == "teacher")
    elif audience == "support_staff":
        u_q = u_q.where(User.user_type.in_(["support_staff", "staff", "accountant", "librarian"]))
    for u in (await db.execute(u_q)).scalars().all():
        key = ((u.email or "").strip(), (u.phone or "").strip())
        if key not in seen:
            seen.add(key)
            targets.append({"name": u.full_name, "email": u.email, "phone": u.phone})
    return targets


@router.get("/categories")
async def list_communication_categories(
    _: User = Depends(require_permission("communications.view")),
):
    return {
        "categories": COMMUNICATION_CATEGORIES,
        "available_email_templates": sorted(email_service.templates.keys()),
        "channels": ["email", "sms", "call", "whatsapp"],
        "call_modes": ["one_way_tts", "one_way_audio", "interactive_ai"],
        "presets": BROADCAST_PRESETS,
    }


@router.post("/email/send")
async def send_categorized_email(
    body: CategorizedEmailRequest,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    if body.category not in COMMUNICATION_CATEGORIES:
        raise HTTPException(status_code=422, detail=f"Unknown category. Valid: {sorted(COMMUNICATION_CATEGORIES)}")

    targets: List[Dict[str, Optional[str]]] = [
        {"name": None, "email": e.strip(), "phone": None} for e in body.to_emails if e and e.strip()
    ]
    if body.audience or body.class_id is not None:
        targets.extend(await _resolve_audience_targets(db, user.organization_id, body.audience, body.class_id))

    if not targets:
        raise HTTPException(status_code=422, detail="Provide to_emails or an audience/class_id with email recipients")

    results = []
    sent_emails = set()
    for t in targets:
        em = (t.get("email") or "").strip().lower()
        if not em or em in sent_emails:
            continue
        sent_emails.add(em)
        ctx = {**body.context, "school_name": user.organization.name if user.organization else "EduFlow"}
        if t.get("name"):
            ctx.setdefault("recipient_name", t["name"])
            ctx.setdefault("student_name", t["name"])
        res = await comms_service.send_categorized_email(
            category=body.category,
            to_email=em,
            recipient_name=t.get("name"),
            template_key=body.template_key,
            context=ctx,
            db=db,
            org_id=user.organization_id,
            sent_by=user.id,
            action_key="notice_or_circular",
        )
        results.append({"to": em, **res})

    await db.commit()
    sent = sum(1 for r in results if r.get("ok"))
    failed = [r for r in results if not r.get("ok")]
    return {
        "total": len(results),
        "sent": sent,
        "failed": len(failed),
        "error": failed[0].get("detail") if failed else None,
        "results": results,
    }


async def _opt_out_targets(db: AsyncSession, org_id: int, channel: str) -> set:
    rows = (
        await db.execute(
            select(CommunicationOptOut.target).where(
                CommunicationOptOut.organization_id == org_id,
                CommunicationOptOut.channel.in_(["all", channel]),
            )
        )
    ).scalars().all()
    return {str(t).strip().lower() for t in rows if t}


async def _dispatch_phone_channel(
    channel: str,
    body: HubMessageRequest,
    user: User,
    db: AsyncSession,
) -> Dict[str, Any]:
    targets: List[Dict[str, Optional[str]]] = [
        {"name": None, "email": None, "phone": p.strip()} for p in body.to_phones if p and p.strip()
    ]
    if body.audience or body.class_id is not None:
        targets.extend(await _resolve_audience_targets(db, user.organization_id, body.audience, body.class_id))

    if not targets:
        raise HTTPException(status_code=422, detail="Provide to_phones or an audience/class_id")

    results = []
    seen_phones = set()
    opted_out = await _opt_out_targets(db, user.organization_id, channel)
    for t in targets:
        phone = (t.get("phone") or "").strip()
        if not phone or phone in seen_phones:
            continue
        seen_phones.add(phone)
        if phone.lower() in opted_out:
            results.append({"to": phone, "ok": False, "channel": channel, "status": "opted_out"})
            continue
        ctx = {**body.context, "school_name": user.organization.name if user.organization else "EduFlow"}
        if t.get("name"):
            ctx.setdefault("name", t["name"])
        res = await comms_service.send_hub_message(
            channel=channel,
            to_phone=phone,
            category=body.category,
            recipient_name=t.get("name"),
            template_key=body.template_key,
            channel_id=body.channel_id,
            text=body.text,
            audio_url=body.audio_url,
            call_mode=body.call_mode if channel == "call" else None,
            context=ctx,
            consent=body.consent,
            db=db,
            org_id=user.organization_id,
            sent_by=user.id,
        )
        results.append({"to": phone, **res})

    await db.commit()
    return {"channel": channel, "total": len(results), "results": results}


@router.post("/sms/send")
async def send_sms(
    body: HubMessageRequest,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    return await _dispatch_phone_channel("sms", body, user, db)


@router.post("/calls/trigger")
async def trigger_voice_call(
    body: HubMessageRequest,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    return await _dispatch_phone_channel("call", body, user, db)


@router.post("/whatsapp/send")
async def send_whatsapp(
    body: HubMessageRequest,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    return await _dispatch_phone_channel("whatsapp", body, user, db)


@router.get("/logs")
async def list_communication_logs(
    channel: Optional[str] = Query(default=None),
    category: Optional[str] = Query(default=None),
    status_filter: Optional[str] = Query(default=None, alias="status"),
    limit: int = Query(default=100, ge=1, le=500),
    user: User = Depends(require_permission("communications.view")),
    db: AsyncSession = Depends(get_db),
):
    q = select(CommunicationLog).where(CommunicationLog.organization_id == user.organization_id)
    if channel:
        q = q.where(CommunicationLog.channel == channel.strip().lower())
    if category:
        q = q.where(CommunicationLog.category == category.strip().lower())
    if status_filter:
        q = q.where(CommunicationLog.status == status_filter.strip().lower())
    rows = (await db.execute(q.order_by(CommunicationLog.id.desc()).limit(limit))).scalars().all()
    return [
        {
            "id": r.id,
            "channel": r.channel,
            "category": r.category,
            "recipient_name": r.recipient_name,
            "recipient_target": r.recipient_target,
            "subject_or_template": r.subject_or_template,
            "message_preview": r.message_preview,
            "provider_message_id": r.provider_message_id,
            "status": r.status,
            "error_detail": r.error_detail,
            "created_at": r.created_at.isoformat() if r.created_at else None,
        }
        for r in rows
    ]


# ---------------- Audio Upload (One-Way Voice Playback) ----------------
_AUDIO_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "../../../uploads/audio"))
_ALLOWED_AUDIO_EXT = {".mp3", ".wav", ".ogg", ".m4a", ".aac"}


@router.post("/upload-audio")
async def upload_voice_audio(
    request: Request,
    file: UploadFile = File(...),
    user: User = Depends(require_permission("communications.send")),
):
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in _ALLOWED_AUDIO_EXT:
        raise HTTPException(status_code=422, detail=f"Supported audio formats: {', '.join(sorted(_ALLOWED_AUDIO_EXT))}")
    data = await file.read()
    if len(data) > 10 * 1024 * 1024:
        raise HTTPException(status_code=422, detail="Audio file too large (max 10MB)")
    os.makedirs(_AUDIO_DIR, exist_ok=True)
    fname = f"org{user.organization_id}_{uuid.uuid4().hex[:12]}{ext}"
    with open(os.path.join(_AUDIO_DIR, fname), "wb") as f:
        f.write(data)
    base_url = str(request.base_url).rstrip("/")
    return {"filename": fname, "audio_url": f"{base_url}/api/communications/audio/{fname}"}


@router.get("/audio/{filename}")
async def get_voice_audio(filename: str):
    safe = os.path.basename(filename)
    path = os.path.join(_AUDIO_DIR, safe)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="Audio file not found")
    return FileResponse(path)


# ---------------- Campaigns (Pause/Resume/Cancel, Calling Hours, Retries) ----------------
class CampaignCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=160)
    channel: Literal["call", "sms", "whatsapp", "email"] = "call"
    category: str = "general"
    audience: Literal["all", "students", "parents", "teachers", "support_staff"] = "parents"
    class_id: Optional[int] = None
    call_mode: Literal["one_way_tts", "one_way_audio", "interactive_ai"] = "one_way_tts"
    audio_url: Optional[str] = None
    message_text: Optional[str] = None
    calling_hours_start: str = "09:00"
    calling_hours_end: str = "19:00"
    max_retries: int = Field(default=2, ge=0, le=5)
    retry_interval_minutes: int = Field(default=30, ge=5, le=240)


class CampaignStatusUpdate(BaseModel):
    status: Literal["active", "paused", "cancelled", "completed"]


@router.get("/campaigns")
async def list_campaigns(
    user: User = Depends(require_permission("communications.view")),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.execute(
            select(CommunicationCampaign)
            .where(CommunicationCampaign.organization_id == user.organization_id)
            .order_by(CommunicationCampaign.id.desc())
        )
    ).scalars().all()
    return [
        {
            "id": c.id,
            "name": c.name,
            "channel": c.channel,
            "category": c.category,
            "audience": c.audience,
            "class_id": c.class_id,
            "call_mode": c.call_mode,
            "audio_url": c.audio_url,
            "message_text": c.message_text,
            "calling_hours_start": c.calling_hours_start,
            "calling_hours_end": c.calling_hours_end,
            "max_retries": c.max_retries,
            "retry_interval_minutes": c.retry_interval_minutes,
            "status": c.status,
            "send_at": c.send_at.isoformat() if getattr(c, "send_at", None) else None,
            "repeat": getattr(c, "repeat", None) or "none",
            "ends_on": c.ends_on.isoformat() if getattr(c, "ends_on", None) else None,
            "last_run_at": (
                c.last_run_at.isoformat() if getattr(c, "last_run_at", None) else None
            ),
            "run_count": getattr(c, "run_count", 0) or 0,
            "created_at": c.created_at.isoformat() if c.created_at else None,
        }
        for c in rows
    ]


@router.post("/campaigns", status_code=201)
async def create_campaign(
    body: CampaignCreate,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    c = CommunicationCampaign(
        organization_id=user.organization_id,
        name=body.name.strip(),
        channel=body.channel,
        category=body.category,
        audience=body.audience,
        class_id=body.class_id,
        call_mode=body.call_mode,
        audio_url=body.audio_url,
        message_text=body.message_text,
        calling_hours_start=body.calling_hours_start,
        calling_hours_end=body.calling_hours_end,
        max_retries=body.max_retries,
        retry_interval_minutes=body.retry_interval_minutes,
        status="active",
        created_by=user.id,
    )
    db.add(c)
    await db.commit()
    await db.refresh(c)
    return {"id": c.id, "name": c.name, "status": c.status}


@router.post("/campaigns/{campaign_id}/status")
async def update_campaign_status(
    campaign_id: int,
    body: CampaignStatusUpdate,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    c = (
        await db.execute(
            select(CommunicationCampaign).where(
                CommunicationCampaign.id == campaign_id,
                CommunicationCampaign.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not c:
        raise HTTPException(status_code=404, detail="Campaign not found")
    c.status = body.status
    await db.commit()
    return {"id": c.id, "status": c.status}


# ---------------- Opt-Out / Do-Not-Call Registry ----------------
class OptOutCreate(BaseModel):
    target: str = Field(..., min_length=3, max_length=255)
    channel: Literal["all", "call", "sms", "whatsapp", "email"] = "all"
    reason: Optional[str] = Field(default="Requested DND / Opt-out", max_length=255)


@router.get("/opt-out")
async def list_opt_outs(
    user: User = Depends(require_permission("communications.view")),
    db: AsyncSession = Depends(get_db),
):
    rows = (
        await db.execute(
            select(CommunicationOptOut)
            .where(CommunicationOptOut.organization_id == user.organization_id)
            .order_by(CommunicationOptOut.id.desc())
        )
    ).scalars().all()
    return [
        {
            "id": o.id,
            "target": o.target,
            "channel": o.channel,
            "reason": o.reason,
            "created_at": o.created_at.isoformat() if o.created_at else None,
        }
        for o in rows
    ]


@router.post("/opt-out", status_code=201)
async def add_opt_out(
    body: OptOutCreate,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    o = CommunicationOptOut(
        organization_id=user.organization_id,
        target=body.target.strip().lower(),
        channel=body.channel,
        reason=body.reason,
        created_by=user.id,
    )
    db.add(o)
    await db.commit()
    await db.refresh(o)
    return {"id": o.id, "target": o.target, "channel": o.channel}


@router.delete("/opt-out/{entry_id}")
async def remove_opt_out(
    entry_id: int,
    user: User = Depends(require_permission("communications.send")),
    db: AsyncSession = Depends(get_db),
):
    o = (
        await db.execute(
            select(CommunicationOptOut).where(
                CommunicationOptOut.id == entry_id,
                CommunicationOptOut.organization_id == user.organization_id,
            )
        )
    ).scalar_one_or_none()
    if not o:
        raise HTTPException(status_code=404, detail="Opt-out entry not found")
    await db.delete(o)
    await db.commit()
    return {"deleted": True, "id": entry_id}
