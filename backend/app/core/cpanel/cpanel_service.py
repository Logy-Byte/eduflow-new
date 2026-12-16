"""Client for the cPanelFlow control-plane microservice.

cPanelFlow container on logybyte_internal: http://cpanelflow-backend:8000
Host mapped port: http://localhost:8015

Configure via environment variables:
    CPANELFLOW_SVC=http://cpanelflow-backend:8000
    CPANELFLOW_API_KEY=<cPanelFlow internal API key>
    CPANELFLOW_ACCOUNT_ID=eduflow
    CPANELFLOW_AUTO_SUBDOMAIN=false
"""
import logging
import os
from typing import Any, Dict, Optional

import httpx

logger = logging.getLogger("eduflow.cpanel")


def _env_bool(name: str, default: bool = False) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() in ("1", "true", "yes", "on")


class CpanelService:
    _transport: Optional[httpx.AsyncBaseTransport] = None  # Overridden in tests

    def _base_url(self) -> str:
        base = (
            os.getenv("CPANELFLOW_SVC")
            or os.getenv("CPANELFLOW_URL")
            or os.getenv("CPANELFLOW_BASE_URL")
            or "http://cpanelflow-backend:8000"
        ).strip().rstrip("/")
        return base

    def _api_key(self) -> str:
        return (
            os.getenv("CPANELFLOW_API_KEY")
            or os.getenv("CPANELFLOW_API_TOKEN")
            or ""
        ).strip()

    def _account_id(self) -> str:
        return (os.getenv("CPANELFLOW_ACCOUNT_ID") or "eduflow").strip()

    def is_configured(self) -> bool:
        if os.getenv("CPANELFLOW_ENABLED") is not None:
            return _env_bool("CPANELFLOW_ENABLED", False) and bool(self._api_key())
        return bool(self._api_key())

    def auto_subdomain_enabled(self) -> bool:
        return self.is_configured() and _env_bool("CPANELFLOW_AUTO_SUBDOMAIN", False)

    def _headers(self) -> Dict[str, str]:
        headers = {"Content-Type": "application/json", "Accept": "application/json"}
        key = self._api_key()
        if key:
            headers["X-API-Key"] = key
            headers["Authorization"] = f"Bearer {key}"
        return headers

    async def request(
        self,
        method: str,
        path: str,
        *,
        json_body: Optional[Dict[str, Any]] = None,
        params: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        if not self.is_configured():
            return {"ok": False, "skipped": True, "detail": "cPanelFlow API key is not configured"}

        url = f"{self._base_url()}/{path.lstrip('/')}"
        kwargs: Dict[str, Any] = {"timeout": 20.0}
        if self._transport is not None:
            kwargs["transport"] = self._transport

        try:
            async with httpx.AsyncClient(**kwargs) as client:
                resp = await client.request(
                    method.upper(),
                    url,
                    json=json_body,
                    params=params,
                    headers=self._headers(),
                )
            try:
                data = resp.json()
            except ValueError:
                data = {"detail": resp.text[:300]}

            if resp.status_code >= 400:
                logger.warning("cPanelFlow %s %s failed (%s): %s", method, path, resp.status_code, data)
                return {"ok": False, "status_code": resp.status_code, "error": data}
            return data if isinstance(data, dict) else {"ok": True, "data": data}
        except Exception as exc:
            logger.warning("cPanelFlow %s %s error: %s", method, path, type(exc).__name__)
            return {"ok": False, "error": f"{type(exc).__name__}: {exc}"}

    async def provision_custom_domain(
        self,
        custom_domain: str,
        *,
        topdomain: Optional[str] = None,
        trigger_autossl: bool = True,
        account_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        return await self.request(
            "POST",
            "/domains/custom/provision",
            json_body={
                "custom_domain": custom_domain,
                "topdomain": topdomain,
                "trigger_autossl": trigger_autossl,
                "account_id": account_id or self._account_id(),
            },
        )

    async def deprovision_custom_domain(
        self,
        custom_domain: str,
        *,
        account_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        return await self.request(
            "POST",
            "/domains/custom/deprovision",
            json_body={
                "custom_domain": custom_domain,
                "account_id": account_id or self._account_id(),
            },
        )

    async def create_subdomain(
        self,
        subdomain: str,
        *,
        root_domain: Optional[str] = None,
        docroot: Optional[str] = None,
        account_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        return await self.request(
            "POST",
            "/domains/subdomains",
            json_body={
                "subdomain": subdomain,
                "root_domain": root_domain,
                "docroot": docroot,
                "account_id": account_id or self._account_id(),
            },
        )

    async def list_domains(self, account_id: Optional[str] = None) -> Dict[str, Any]:
        return await self.request("GET", "/domains", params={"account_id": account_id or self._account_id()})

    async def trigger_autossl(self, account_id: Optional[str] = None) -> Dict[str, Any]:
        return await self.request(
            "POST", "/ssl/autossl/check", params={"account_id": account_id or self._account_id()}
        )

    async def call_raw_uapi(
        self,
        module: str,
        function: str,
        params: Optional[Dict[str, Any]] = None,
        method: str = "GET",
        account_id: Optional[str] = None,
    ) -> Dict[str, Any]:
        return await self.request(
            "POST",
            "/raw/uapi",
            json_body={
                "module": module,
                "function": function,
                "params": params or {},
                "method": method,
                "account_id": account_id or self._account_id(),
            },
        )


cpanel_service = CpanelService()
