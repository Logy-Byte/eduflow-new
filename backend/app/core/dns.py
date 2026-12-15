import asyncio
import ipaddress
import re
import secrets
import socket
from typing import Any, Dict, List, Optional

import httpx

from app.core.config import settings
from app.core.tenancy import RESERVED_SLUGS

SUBDOMAIN_RE = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,46}[a-z0-9])?$")
DOMAIN_LABEL_RE = re.compile(r"^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$")


def validate_subdomain(raw: str) -> str:
    """Validate and normalize an institution subdomain slug."""
    slug = (raw or "").strip().lower()
    if not slug or not SUBDOMAIN_RE.match(slug) or "--" in slug:
        raise ValueError(
            "Subdomain may use lowercase letters, numbers and single hyphens only"
        )
    if slug in RESERVED_SLUGS:
        raise ValueError("That subdomain is reserved")
    return slug


def normalize_custom_domain(raw: Optional[str]) -> Optional[str]:
    """Normalize and validate a custom DNS hostname (e.g. portal.school.edu)."""
    if raw is None:
        return None
    val = raw.strip().lower()
    if not val:
        return None

    # Strip scheme and path if someone pasted a URL
    if "://" in val:
        val = val.split("://", 1)[1]
    val = val.split("/", 1)[0].split("?", 1)[0].split("#", 1)[0]
    val = val.split(":", 1)[0].strip().rstrip(".")

    if not val or len(val) > 253 or "." not in val:
        raise ValueError("Enter a valid domain name such as portal.myschool.edu")

    # Reject IP addresses
    try:
        ipaddress.ip_address(val)
        raise ValueError("Custom domain must be a hostname, not an IP address")
    except ValueError as exc:
        if "IP address" in str(exc):
            raise

    base = settings.base_domain
    if val == base or val.endswith(f".{base}"):
        raise ValueError(
            f"Custom domain cannot be on {base}; use the subdomain field instead"
        )
    if val in ("localhost",) or val.endswith(".localhost") or val.endswith(".local"):
        raise ValueError("Localhost and .local domains cannot be used as custom domains")

    labels = val.split(".")
    if len(labels) < 2 or len(labels[-1]) < 2 or labels[-1].isdigit():
        raise ValueError("Enter a valid domain name with a valid top-level domain")
    for label in labels:
        if not DOMAIN_LABEL_RE.match(label):
            raise ValueError(
                "Domain labels may contain lowercase letters, numbers, and hyphens only"
            )
    return val


def generate_dns_token() -> str:
    """Generate a TXT verification token for custom domain ownership."""
    return f"eduflow-verify={secrets.token_hex(12)}"


def build_dns_instructions(org: Any) -> Dict[str, Any]:
    """Build the DNS configuration and verification instructions payload for an organization."""
    subdomain_host = f"{org.slug}.{settings.base_domain}"
    custom_domain = getattr(org, "custom_domain", None)
    token = getattr(org, "dns_verification_token", None)
    dns_verified = bool(getattr(org, "dns_verified", False))
    dns_verified_at = getattr(org, "dns_verified_at", None)

    records: List[Dict[str, str]] = []
    if custom_domain:
        records.append({
            "type": "CNAME",
            "name": custom_domain,
            "value": subdomain_host,
            "purpose": "Route your custom domain traffic to EduFlow",
        })
        if token:
            records.append({
                "type": "TXT",
                "name": f"_eduflow-verify.{custom_domain}",
                "value": token,
                "purpose": "Verify ownership of your domain",
            })

    return {
        "subdomain": org.slug,
        "subdomain_host": subdomain_host,
        "subdomain_url": settings.tenant_url(org.slug),
        "custom_domain": custom_domain,
        "custom_domain_url": (
            f"{settings.public_scheme}://{custom_domain}"
            + (f":{settings.public_port}" if settings.public_port else "")
            if custom_domain
            else None
        ),
        "dns_verified": dns_verified,
        "dns_verified_at": dns_verified_at.isoformat() if dns_verified_at else None,
        "cname_target": subdomain_host,
        "txt_host": f"_eduflow-verify.{custom_domain}" if custom_domain else None,
        "txt_value": token,
        "records": records,
    }


async def _doh_lookup(name: str, record_type: str) -> List[str]:
    """Query DNS-over-HTTPS (Google / Cloudflare) for CNAME or TXT records."""
    type_num = {"CNAME": 5, "TXT": 16}.get(record_type.upper())
    results: List[str] = []
    endpoints = [
        ("https://dns.google/resolve", {"name": name, "type": record_type}),
        ("https://cloudflare-dns.com/dns-query", {"name": name, "type": record_type}),
    ]
    async with httpx.AsyncClient(timeout=4.0) as client:
        for url, params in endpoints:
            try:
                resp = await client.get(
                    url,
                    params=params,
                    headers={"Accept": "application/dns-json"},
                )
                if resp.status_code != 200:
                    continue
                data = resp.json()
                for ans in data.get("Answer", []) or []:
                    if type_num is None or ans.get("type") == type_num:
                        raw = str(ans.get("data", "")).strip()
                        if record_type.upper() == "TXT":
                            raw = raw.strip('"')
                        elif record_type.upper() == "CNAME":
                            raw = raw.rstrip(".").lower()
                        if raw:
                            results.append(raw)
                if results:
                    return results
            except Exception:
                continue
    return results


async def _resolve_ips(host: str) -> List[str]:
    """Resolve A/AAAA IP addresses via system DNS."""
    loop = asyncio.get_running_loop()
    try:
        infos = await loop.getaddrinfo(host, None, type=socket.SOCK_STREAM)
        return sorted({info[4][0] for info in infos if info[4]})
    except Exception:
        return []


async def verify_domain_dns(
    custom_domain: str,
    expected_cname: str,
    expected_txt: Optional[str],
) -> Dict[str, Any]:
    """Check whether custom_domain has valid TXT ownership and/or CNAME/A DNS pointing to EduFlow."""
    expected_cname_norm = expected_cname.strip().lower().rstrip(".")
    base_norm = settings.base_domain.strip().lower().rstrip(".")

    cname_records, txt_records, custom_ips, target_ips = await asyncio.gather(
        _doh_lookup(custom_domain, "CNAME"),
        _doh_lookup(f"_eduflow-verify.{custom_domain}", "TXT") if expected_txt else asyncio.sleep(0, result=[]),
        _resolve_ips(custom_domain),
        _resolve_ips(expected_cname_norm),
    )

    cname_ok = any(
        rec in (expected_cname_norm, base_norm) for rec in cname_records
    )
    ip_match = bool(custom_ips and target_ips and set(custom_ips) & set(target_ips))
    routing_ok = cname_ok or ip_match

    txt_ok = bool(expected_txt and any(expected_txt in rec for rec in txt_records))

    # Verified when TXT ownership matches (or CNAME directly points to expected target)
    verified = bool(txt_ok and routing_ok) or bool(cname_ok and (not expected_txt or txt_ok))

    if verified:
        message = f"DNS verified for {custom_domain}."
    elif not txt_ok and not routing_ok:
        message = (
            f"Neither the TXT record (_eduflow-verify.{custom_domain}) nor the CNAME record "
            f"pointing to {expected_cname_norm} was detected yet. DNS changes can take a few minutes to propagate."
        )
    elif not txt_ok:
        message = (
            f"Routing is resolving, but the TXT verification record at _eduflow-verify.{custom_domain} "
            "was not found yet."
        )
    else:
        message = (
            f"TXT ownership verified, but {custom_domain} does not point to {expected_cname_norm} yet."
        )

    return {
        "verified": verified,
        "cname_ok": cname_ok,
        "ip_match": ip_match,
        "routing_ok": routing_ok,
        "txt_ok": txt_ok,
        "cname_records": cname_records,
        "resolved_ips": custom_ips,
        "message": message,
    }
