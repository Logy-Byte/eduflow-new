"""Platform-admin endpoints proxying cPanelFlow operations for EduFlow."""
from typing import Any, Dict, Literal, Optional
from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel

from app.api.platform_admin import require_platform_admin
from app.core.cpanel.cpanel_service import cpanel_service
from app.models import User

router = APIRouter(prefix="/platform/cpanel", tags=["Platform cPanel Control"])


class SubdomainBody(BaseModel):
    subdomain: str
    root_domain: Optional[str] = None
    docroot: Optional[str] = None
    account_id: Optional[str] = None


class CustomDomainBody(BaseModel):
    custom_domain: str
    topdomain: Optional[str] = None
    trigger_autossl: bool = True
    account_id: Optional[str] = None


class RawUapiBody(BaseModel):
    module: str
    function: str
    params: Dict[str, Any] = {}
    method: Literal["GET", "POST"] = "GET"
    account_id: Optional[str] = None


class RawWhmBody(BaseModel):
    function: str
    params: Dict[str, Any] = {}
    account_id: Optional[str] = None


def _raise_if_failed(res: Dict[str, Any]) -> Dict[str, Any]:
    if not res.get("ok"):
        code = int(res.get("status_code") or 502)
        if res.get("skipped"):
            code = 503
        raise HTTPException(status_code=code, detail=res.get("error") or res.get("detail") or "cPanelFlow error")
    return res


@router.get("/domains")
async def list_cpanel_domains(
    account_id: Optional[str] = Query(default=None),
    _: User = Depends(require_platform_admin),
):
    return _raise_if_failed(await cpanel_service.list_domains(account_id=account_id))


@router.post("/subdomains")
async def create_cpanel_subdomain(
    body: SubdomainBody,
    _: User = Depends(require_platform_admin),
):
    return _raise_if_failed(
        await cpanel_service.create_subdomain(
            body.subdomain,
            root_domain=body.root_domain,
            docroot=body.docroot,
            account_id=body.account_id,
        )
    )


@router.post("/custom-domains/provision")
async def provision_cpanel_custom_domain(
    body: CustomDomainBody,
    _: User = Depends(require_platform_admin),
):
    return _raise_if_failed(
        await cpanel_service.provision_custom_domain(
            body.custom_domain,
            topdomain=body.topdomain,
            trigger_autossl=body.trigger_autossl,
            account_id=body.account_id,
        )
    )


@router.post("/ssl/autossl-check")
async def trigger_cpanel_autossl(
    account_id: Optional[str] = Query(default=None),
    _: User = Depends(require_platform_admin),
):
    return _raise_if_failed(await cpanel_service.trigger_autossl(account_id=account_id))


@router.post("/raw/uapi")
async def execute_cpanel_uapi(
    body: RawUapiBody,
    _: User = Depends(require_platform_admin),
):
    return _raise_if_failed(
        await cpanel_service.call_raw_uapi(
            body.module,
            body.function,
            body.params,
            method=body.method,
            account_id=body.account_id,
        )
    )


@router.post("/raw/whm")
async def execute_cpanel_whm(
    body: RawWhmBody,
    _: User = Depends(require_platform_admin),
):
    return _raise_if_failed(
        await cpanel_service.request(
            "POST",
            "/raw/whm",
            json_body={
                "function": body.function,
                "params": body.params,
                "account_id": body.account_id or cpanel_service._account_id(),
            },
        )
    )
