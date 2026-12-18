import re
from typing import Optional
from fastapi import Request
from app.core.config import settings

RESERVED_SLUGS = {
    "www", "api", "app", "admin", "root", "mail", "smtp", "ftp",
    "cdn", "static", "assets", "docs", "status", "support", "eduflow",
}


def slugify(text: str) -> str:
    s = (text or "").strip().lower()
    s = re.sub(r"[^a-z0-9]+", "-", s).strip("-")
    s = re.sub(r"-{2,}", "-", s)
    return s[:48] or "school"


def extract_host(request: Request) -> str:
    raw = (
        request.headers.get("x-tenant-host")
        or request.headers.get("x-forwarded-host")
        or request.headers.get("host")
        or ""
    )
    return raw.split(",")[0].strip().split(":")[0].rstrip(".").lower()


def extract_tenant_slug(request: Request) -> Optional[str]:
    explicit = (request.headers.get("x-tenant-slug") or "").strip().lower()
    if explicit:
        return explicit

    host = extract_host(request)
    if not host or host in ("localhost", "127.0.0.1"):
        return None
    if host in set(settings.API_HOSTS or []):
        return None

    base = settings.base_domain
    if host == base or host == f"www.{base}":
        return None
    suffix = f".{base}"
    if host.endswith(suffix):
        sub = host[: -len(suffix)]
        if sub and "." not in sub and sub not in RESERVED_SLUGS:
            return sub
    return None


def extract_custom_domain(request: Request) -> Optional[str]:
    """Return the request host if it could be a tenant custom DNS domain."""
    host = extract_host(request)
    if not host or host in ("localhost", "127.0.0.1"):
        return None
    if host in set(settings.API_HOSTS or []):
        return None
    base = settings.base_domain
    if host == base or host == f"www.{base}" or host.endswith(f".{base}"):
        return None
    return host
