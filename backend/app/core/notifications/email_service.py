"""Client for the Mailflow service.

Mailflow queues the message and delivers it with retries, so a 202 here means
"accepted", not "delivered". Configure:

    MAIL_FLOW_SVC=http://mailflow-backend:8000     (base URL, no trailing /email/send)
    MAILFLOW_API_KEY=<one of mailflow's SERVICE_API_KEYS or a key from POST /api-clients>

Templates are addressed by their stable key (e.g. "password_reset"); set that key
on the template in Mailflow. email_templates.json lists the keys this service uses
and may map a key to an explicit Mailflow template id.
"""

import json
import logging
import os
import re
import uuid
from typing import Optional, Union

import httpx

logger = logging.getLogger(__name__)

_UUID_RE = re.compile(r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
_OBJECTID_RE = re.compile(r"^[0-9a-fA-F]{24}$")


class EmailService:
    def __init__(self):
        base = os.getenv("MAIL_FLOW_SVC", "").strip().rstrip("/")
        if base.endswith("/email/send"):
            base = base[: -len("/email/send")]
        self.base_url = base
        self.api_key = os.getenv("MAILFLOW_API_KEY", "").strip()
        self.templates_file = os.path.join(os.path.dirname(__file__), "email_templates.json")
        self.templates = self._load_templates()
        if not self.base_url:
            logger.warning("MAIL_FLOW_SVC is not set - emails will not be sent")
        elif not self.api_key:
            logger.warning("MAILFLOW_API_KEY is not set - Mailflow will reject send requests (401)")

    def _load_templates(self) -> dict:
        try:
            with open(self.templates_file, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception as e:
            logger.error(f"Failed to load email templates: {e}")
            return {}

    def _payload(self, template_key: str, recipients: list, context: dict, idempotency_key: Optional[str]) -> dict:
        payload = {"template_key": template_key, "to": recipients, "context": context}
        mapped = str(self.templates.get(template_key) or "").strip()
        if mapped and (_UUID_RE.match(mapped) or _OBJECTID_RE.match(mapped)):
            payload["template_id"] = mapped
        if idempotency_key:
            payload["idempotency_key"] = idempotency_key[:200]
        return payload

    async def send_email(
        self,
        template_key: str,
        to_email: Union[str, list, None],
        context: dict,
        idempotency_key: Optional[str] = None,
    ) -> bool:
        if not self.base_url:
            return False
        if template_key not in self.templates:
            logger.error(f"Template key '{template_key}' is not listed in email_templates.json")
            return False

        if isinstance(to_email, str):
            recipients = [a.strip() for a in to_email.split(",") if a.strip()]
        else:
            recipients = [str(a).strip() for a in (to_email or []) if a and str(a).strip()]
        if not recipients:
            logger.warning(f"Email '{template_key}' skipped: no recipient")
            return False

        payload = self._payload(template_key, recipients, context or {}, idempotency_key)
        headers = {"X-API-Key": self.api_key} if self.api_key else {}
        try:
            async with httpx.AsyncClient(timeout=10.0) as client:
                response = await client.post(
                    f"{self.base_url}/email/send",
                    content=json.dumps(payload, default=str),
                    headers={**headers, "Content-Type": "application/json"},
                )
            if response.status_code in (200, 202):
                logger.info(f"Email '{template_key}' queued for {len(recipients)} recipient(s)")
                return True
            logger.error(
                f"Mailflow rejected '{template_key}' (HTTP {response.status_code}): {response.text[:300]}"
            )
            return False
        except Exception as e:
            logger.error(f"Could not reach Mailflow for '{template_key}': {e}")
            return False

    @staticmethod
    def new_idempotency_key(*parts) -> str:
        """Deterministic key for 'send once' mails, e.g. new_idempotency_key('welcome', user_id)."""
        return str(uuid.uuid5(uuid.NAMESPACE_URL, "|".join(str(p) for p in parts)))


email_service = EmailService()
