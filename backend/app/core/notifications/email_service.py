"""Client for the Mailflow service.

Mailflow container on logybyte_internal: http://mailflow-backend:8000
Host mapped port: http://localhost:8005

Configure via environment variables:
    MAIL_FLOW_SVC=http://mailflow-backend:8000     (base URL, no trailing /email/send)
    MAILFLOW_API_KEY=<Mailflow service API key or Bearer token>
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
        if not base:
            base = os.getenv("MAILFLOW_SVC", "").strip().rstrip("/")
        if not base:
            base = os.getenv("MAILFLOW_URL", "").strip().rstrip("/")
        if not base:
            # Default internal Docker DNS on logybyte_internal network
            base = "http://mailflow-backend:8000"

        if base.endswith("/email/send"):
            base = base[: -len("/email/send")]
        self.base_url = base

        # Support multiple env variable names for API key
        self.api_key = (
            os.getenv("MAILFLOW_API_KEY")
            or os.getenv("MAILFLOW_API_TOKEN")
            or os.getenv("MAIL_FLOW_API_KEY")
            or ""
        ).strip()

        self.templates_file = os.path.join(os.path.dirname(__file__), "email_templates.json")
        self.templates = self._load_templates()
        print(f"[EmailService] Initialized with Mailflow base URL: {self.base_url} (API Key configured: {'yes' if self.api_key else 'NO'})", flush=True)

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
        if template_key not in self.templates:
            print(f"[EmailService] ERROR: Template key '{template_key}' is not listed in email_templates.json", flush=True)
            return False

        if isinstance(to_email, str):
            recipients = [a.strip() for a in to_email.split(",") if a.strip()]
        else:
            recipients = [str(a).strip() for a in (to_email or []) if a and str(a).strip()]
        if not recipients:
            print(f"[EmailService] WARNING: Email '{template_key}' skipped: no valid recipient", flush=True)
            return False

        payload = self._payload(template_key, recipients, context or {}, idempotency_key)
        headers = {"Content-Type": "application/json"}
        if self.api_key:
            headers["X-API-Key"] = self.api_key
            headers["Authorization"] = f"Bearer {self.api_key}"

        target_url = f"{self.base_url}/email/send"
        print(f"[EmailService] Dispatching '{template_key}' (template_id={payload.get('template_id')}) to {recipients} via {target_url}...", flush=True)

        try:
            async with httpx.AsyncClient(timeout=10.0) as client:
                response = await client.post(
                    target_url,
                    content=json.dumps(payload, default=str),
                    headers=headers,
                )
            if response.status_code in (200, 202):
                print(f"[EmailService] SUCCESS: Email '{template_key}' queued by Mailflow for {recipients} (HTTP {response.status_code})", flush=True)
                return True
            print(
                f"[EmailService] FAILED: Mailflow rejected '{template_key}' (HTTP {response.status_code}): {response.text[:300]}",
                flush=True
            )
            return False
        except Exception as e:
            print(f"[EmailService] ERROR: Could not connect to Mailflow at {target_url} for '{template_key}': {e}", flush=True)
            return False

    @staticmethod
    def new_idempotency_key(*parts) -> str:
        """Deterministic key for 'send once' mails, e.g. new_idempotency_key('welcome', user_id)."""
        return str(uuid.uuid5(uuid.NAMESPACE_URL, "|".join(str(p) for p in parts)))


email_service = EmailService()
