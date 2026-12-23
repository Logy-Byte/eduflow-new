"""Unified multi-channel communication hub (Categorized Email, SMS, Voice Calls, WhatsApp).

Backed by Mailflow (`http://mailflow-backend:8000`):
  - Categorized Emails via POST /email/send
  - SMS, Voice Calls (Sarvam / Plivo), and WhatsApp (Meta) via POST /messages/send
  - Optional direct webhook fallbacks (SMS_WEBHOOK_URL, CALL_WEBHOOK_URL) if Mailflow channels are not configured.
"""
import json
import logging
import os
import uuid
from typing import Any, Dict, List, Optional

import httpx
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.notifications.email_service import email_service
from app.models import CommunicationLog

logger = logging.getLogger("eduflow.comms")

COMMUNICATION_CATEGORIES: Dict[str, Dict[str, Any]] = {
    "admissions": {
        "label": "Admissions & Onboarding",
        "default_email_template": "welcome_email",
        "description": "Welcome letters, enrollment confirmations, and portal credentials.",
    },
    "academic": {
        "label": "Academic & Coursework",
        "default_email_template": "task_assignment",
        "description": "Homework deadlines, syllabus circulars, and classroom notices.",
    },
    "attendance": {
        "label": "Attendance Alerts",
        "default_email_template": "notice_broadcast",
        "description": "Daily absence alerts, late arrival notices, and attendance thresholds.",
    },
    "fees": {
        "label": "Fees, Invoices & Receipts",
        "default_email_template": "fee_reminder",
        "description": "Fee due reminders, overdue alerts, and payment confirmation receipts.",
    },
    "examinations": {
        "label": "Examinations & Results",
        "default_email_template": "exam_notification",
        "description": "Exam schedules, hall ticket reminders, and result publication notices.",
    },
    "events_sports": {
        "label": "Sports, Competitions & Events",
        "default_email_template": "sport_notification",
        "description": "Sports meets, inter-school competitions, and cultural events.",
    },
    "leaves_workflow": {
        "label": "Leave & Approval Workflows",
        "default_email_template": "task_update",
        "description": "Student/staff leave submission, escalation, approval, and rejection alerts.",
    },
    "certificates": {
        "label": "Certificates & Credentials",
        "default_email_template": "notice_broadcast",
        "description": "Transfer, Bonafide, Character, ID card, and Merit certificate notifications.",
    },
    "payroll": {
        "label": "Staff Salary & Payroll",
        "default_email_template": "payment_recorded",
        "description": "Monthly payslip generation and salary disbursement notifications.",
    },
    "security": {
        "label": "Account & Security",
        "default_email_template": "password_reset",
        "description": "Password resets, account invites, and session security alerts.",
    },
    "general": {
        "label": "General Notices & Circulars",
        "default_email_template": "notice_broadcast",
        "description": "Institution-wide circulars, holidays, and parent-teacher meet alerts.",
    },
}


class CommsService:
    _transport: Optional[httpx.AsyncBaseTransport] = None

    def _base_url(self) -> str:
        return email_service.base_url

    def _api_key(self) -> str:
        return email_service.api_key

    def _headers(self) -> Dict[str, str]:
        headers = {"Content-Type": "application/json", "Accept": "application/json"}
        if self._api_key():
            headers["X-API-Key"] = self._api_key()
            headers["Authorization"] = f"Bearer {self._api_key()}"
        return headers

    def _channel_id_for(self, channel: str, explicit: Optional[str] = None) -> Optional[str]:
        if explicit and explicit.strip():
            return explicit.strip()
        env_map = {
            "sms": os.getenv("MAILFLOW_SMS_CHANNEL_ID", ""),
            "call": os.getenv("MAILFLOW_CALL_CHANNEL_ID", ""),
            "whatsapp": os.getenv("MAILFLOW_WHATSAPP_CHANNEL_ID", ""),
        }
        val = env_map.get(channel, "").strip()
        return val or None

    async def _log(
        self,
        db: Optional[AsyncSession],
        *,
        org_id: Optional[int],
        channel: str,
        category: str,
        recipient_name: Optional[str],
        recipient_target: str,
        subject_or_template: Optional[str],
        message_preview: Optional[str],
        status: str,
        provider_message_id: Optional[str] = None,
        error_detail: Optional[str] = None,
        sent_by: Optional[int] = None,
    ) -> Optional[CommunicationLog]:
        if db is None or not org_id:
            return None
        row = CommunicationLog(
            organization_id=org_id,
            channel=channel,
            category=category,
            recipient_name=recipient_name,
            recipient_target=recipient_target,
            subject_or_template=subject_or_template,
            message_preview=(message_preview or "")[:1000],
            provider_message_id=provider_message_id,
            status=status,
            error_detail=(error_detail or "")[:300] or None,
            sent_by=sent_by,
        )
        db.add(row)
        return row

    async def send_categorized_email(
        self,
        *,
        category: str,
        to_email: str,
        recipient_name: Optional[str] = None,
        template_key: Optional[str] = None,
        context: Optional[Dict[str, Any]] = None,
        idempotency_key: Optional[str] = None,
        db: Optional[AsyncSession] = None,
        org_id: Optional[int] = None,
        sent_by: Optional[int] = None,
        action_key: Optional[str] = None,
    ) -> Dict[str, Any]:
        # A switched-off action sends nothing at all, and says so in the log.
        if action_key:
            from app.core.notifications import notification_matrix as matrix

            if not await matrix.enabled_for_org(db, org_id, action_key):
                detail = "Turned off for this institution in the notification matrix."
                await self._log(
                    db,
                    org_id=org_id,
                    channel="email",
                    category=category,
                    recipient_name=recipient_name,
                    recipient_target=to_email,
                    subject_or_template=template_key or "",
                    message_preview=json.dumps(context or {}, default=str)[:400],
                    status="skipped",
                    error_detail=detail,
                    sent_by=sent_by,
                )
                return {
                    "ok": False,
                    "channel": "email",
                    "category": category,
                    "template_key": template_key,
                    "status": "skipped",
                    "action": action_key,
                    "detail": detail,
                }

        cat_info = COMMUNICATION_CATEGORIES.get(category, COMMUNICATION_CATEGORIES["general"])
        chosen_template = template_key or cat_info["default_email_template"]
        # Fill every name this template might use, so no field arrives blank.
        from app.core.notifications.email_context import fill as fill_template_context

        ctx = fill_template_context(chosen_template, context)

        # Never send a different mail than the one asked for. If the template is
        # not mapped to a Mailflow template id, say so and log it as failed
        # instead of silently falling back to the welcome mail.
        if chosen_template not in email_service.templates:
            detail = (
                f"Email template '{chosen_template}' is not configured for this institution. "
                "Add it in Mailflow and map it in email_templates.json."
            )
            await self._log(
                db,
                org_id=org_id,
                channel="email",
                category=category,
                recipient_name=recipient_name,
                recipient_target=to_email,
                subject_or_template=chosen_template,
                message_preview=json.dumps(ctx, default=str)[:2000],
                status="failed",
                error_detail=detail,
                sent_by=sent_by,
            )
            return {
                "ok": False,
                "channel": "email",
                "category": category,
                "template_key": chosen_template,
                "status": "failed",
                "detail": detail,
            }
        ctx.setdefault("category", category)

        ok = await email_service.send_email(
            template_key=chosen_template,
            to_email=to_email,
            context=ctx,
            idempotency_key=idempotency_key,
        )
        status_str = "sent" if ok else ("skipped" if not self._api_key() else "failed")
        preview = json.dumps(ctx, default=str)[:2000]
        await self._log(
            db,
            org_id=org_id,
            channel="email",
            category=category,
            recipient_name=recipient_name,
            recipient_target=to_email,
            subject_or_template=chosen_template,
            message_preview=preview,
            status=status_str,
            error_detail=None if ok else "Mailflow email dispatch failed or key missing",
            sent_by=sent_by,
        )
        return {
            "ok": ok,
            "channel": "email",
            "category": category,
            "template_key": chosen_template,
            "status": status_str,
            "detail": None if ok else f"Mailflow rejected or could not be reached for '{chosen_template}'",
        }

    async def send_hub_message(
        self,
        *,
        channel: str,  # sms, call, whatsapp
        to_phone: str,
        category: str = "general",
        recipient_name: Optional[str] = None,
        template_key: Optional[str] = None,
        channel_id: Optional[str] = None,
        text: Optional[str] = None,
        audio_url: Optional[str] = None,
        call_mode: Optional[str] = None,
        context: Optional[Dict[str, Any]] = None,
        consent: Optional[str] = None,
        idempotency_key: Optional[str] = None,
        db: Optional[AsyncSession] = None,
        org_id: Optional[int] = None,
        sent_by: Optional[int] = None,
    ) -> Dict[str, Any]:
        clean_phone = (to_phone or "").strip()
        if not clean_phone:
            return {"ok": False, "status": "skipped", "detail": "Phone number missing"}

        resolved_channel_id = self._channel_id_for(channel, channel_id)
        idem = idempotency_key or str(uuid.uuid4())
        ctx_payload = dict(context or {})
        if channel == "call":
            effective_mode = call_mode or ("one_way_audio" if audio_url else "one_way_tts")
            ctx_payload["call_mode"] = effective_mode
            ctx_payload["wait_for_input"] = effective_mode == "interactive_ai"
            if audio_url:
                ctx_payload["audio_url"] = audio_url.strip()

        payload: Dict[str, Any] = {
            "channel": channel,
            "to": clean_phone,
            "context": ctx_payload,
            "category": "transactional",
            "idempotency_key": idem[:200],
        }
        if template_key:
            payload["template_key"] = template_key
        if resolved_channel_id:
            payload["channel_id"] = resolved_channel_id
        if text:
            payload["text"] = text
        if audio_url:
            payload["audio_url"] = audio_url.strip()
        if consent:
            payload["consent"] = consent
        elif channel == "call":
            payload["consent"] = f"Institutional transactional alert ({category})"

        if not self._api_key() or (not template_key and not resolved_channel_id):
            # Also allow optional custom webhook fallback if configured
            webhook_url = (
                os.getenv("SMS_WEBHOOK_URL", "") if channel == "sms" else os.getenv("CALL_WEBHOOK_URL", "")
            ).strip()
            if webhook_url:
                try:
                    kwargs: Dict[str, Any] = {"timeout": 10.0}
                    if self._transport is not None:
                        kwargs["transport"] = self._transport
                    async with httpx.AsyncClient(**kwargs) as client:
                        resp = await client.post(
                            webhook_url,
                            json={"channel": channel, "to": clean_phone, "text": text, "category": category, "context": context or {}},
                        )
                    ok = resp.status_code < 400
                    st = "sent" if ok else "failed"
                    await self._log(
                        db,
                        org_id=org_id,
                        channel=channel,
                        category=category,
                        recipient_name=recipient_name,
                        recipient_target=clean_phone,
                        subject_or_template=template_key or f"{channel}_webhook",
                        message_preview=text or json.dumps(context or {}, default=str),
                        status=st,
                        sent_by=sent_by,
                    )
                    return {"ok": ok, "channel": channel, "status": st}
                except Exception as exc:
                    err = f"{type(exc).__name__}: {exc}"
                    await self._log(
                        db,
                        org_id=org_id,
                        channel=channel,
                        category=category,
                        recipient_name=recipient_name,
                        recipient_target=clean_phone,
                        subject_or_template=template_key or f"{channel}_webhook",
                        message_preview=text,
                        status="failed",
                        error_detail=err,
                        sent_by=sent_by,
                    )
                    return {"ok": False, "channel": channel, "status": "failed", "detail": err}

            detail = "Configure MAILFLOW_API_KEY and a template_key or channel_id to dispatch live messages"
            await self._log(
                db,
                org_id=org_id,
                channel=channel,
                category=category,
                recipient_name=recipient_name,
                recipient_target=clean_phone,
                subject_or_template=template_key or channel,
                message_preview=text or json.dumps(context or {}, default=str),
                status="skipped",
                error_detail=detail,
                sent_by=sent_by,
            )
            return {"ok": False, "channel": channel, "status": "skipped", "detail": detail}

        url = f"{self._base_url()}/messages/send"
        kwargs = {"timeout": 12.0}
        if self._transport is not None:
            kwargs["transport"] = self._transport

        try:
            async with httpx.AsyncClient(**kwargs) as client:
                resp = await client.post(url, json=payload, headers=self._headers())
            data = {}
            try:
                data = resp.json()
            except ValueError:
                data = {"detail": resp.text[:300]}

            if resp.status_code in (200, 202):
                msg_id = str(data.get("message_id") or "")
                st = "simulated" if data.get("test_mode") else str(data.get("status") or "queued")
                await self._log(
                    db,
                    org_id=org_id,
                    channel=channel,
                    category=category,
                    recipient_name=recipient_name,
                    recipient_target=clean_phone,
                    subject_or_template=template_key or resolved_channel_id,
                    message_preview=text or json.dumps(context or {}, default=str),
                    provider_message_id=msg_id,
                    status=st,
                    sent_by=sent_by,
                )
                return {"ok": True, "channel": channel, "status": st, "message_id": msg_id, "raw": data}

            err = json.dumps(data, default=str)[:300]
            await self._log(
                db,
                org_id=org_id,
                channel=channel,
                category=category,
                recipient_name=recipient_name,
                recipient_target=clean_phone,
                subject_or_template=template_key or resolved_channel_id,
                message_preview=text,
                status="failed",
                error_detail=err,
                sent_by=sent_by,
            )
            return {"ok": False, "channel": channel, "status": "failed", "detail": err}
        except Exception as exc:
            err = f"{type(exc).__name__}: {exc}"
            await self._log(
                db,
                org_id=org_id,
                channel=channel,
                category=category,
                recipient_name=recipient_name,
                recipient_target=clean_phone,
                subject_or_template=template_key or resolved_channel_id,
                message_preview=text,
                status="failed",
                error_detail=err,
                sent_by=sent_by,
            )
            return {"ok": False, "channel": channel, "status": "failed", "detail": err}


comms_service = CommsService()
