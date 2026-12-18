"""School owner invites: the owner sets their own password from an emailed, single-use link.

Tokens are random, shown only in the email link (in the URL fragment, so web servers and proxies never log them), and stored as a SHA-256 hash. A link works once,
expires, and can only set a password on an owner who has never had one, so it cannot be used to
reset an account that is already in use. 
"""
import hashlib
import os
import secrets
from datetime import datetime, timedelta, timezone
from typing import Optional, Tuple

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import HTMLResponse
from pydantic import BaseModel, Field
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.db import get_db
from app.core.security import get_password_hash
from app.models import Organization, User
from app.models.models import SchoolInvite

router = APIRouter(prefix="/invite", tags=["School owner invites"])

# Not a valid password hash (verify_password only accepts pbkdf2_sha256$...), so sign-in always fails.
PENDING_HASH = "!pending-invite"

# Its own Mailflow template (set-your-password wording, expiry). Never falls back to welcome_email.
INVITE_TEMPLATE_KEY = os.getenv("OWNER_INVITE_TEMPLATE_KEY", "school_owner_invite")

_NO_CACHE = {
    "Cache-Control": "no-store",
    "Referrer-Policy": "no-referrer",
    "X-Frame-Options": "DENY",
    "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; form-action 'none'; base-uri 'none'",
}


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def invite_url(token: str) -> str:
    hosts = settings.API_HOSTS or []
    host = hosts[0] if hosts else f"api.{settings.base_domain}"
    return f"{settings.public_scheme}://{host}/api/invite#{token}"


async def issue_invite(db: AsyncSession, org: Organization, user: User, created_by: Optional[int], hours: int) -> Tuple[str, int]:
    """Create a new invite and end any earlier unused ones. Returns (raw token, invite id)."""
    now = datetime.now(timezone.utc)
    await db.execute(
        update(SchoolInvite)
        .where(SchoolInvite.user_id == user.id, SchoolInvite.used_at.is_(None), SchoolInvite.expires_at > now)
        .values(expires_at=now)
    )
    token = secrets.token_urlsafe(32)
    invite = SchoolInvite(organization_id=org.id, user_id=user.id, token_hash=hash_token(token),
                          expires_at=now + timedelta(hours=hours), created_by=created_by)
    db.add(invite)
    await db.commit()
    await db.refresh(invite)
    return token, invite.id


async def send_invite_email(org: Organization, user: User, token: str, invite_id: int, hours: int) -> bool:
    """Send the invite through its own Mailflow template. False when the template is not registered or sending fails."""
    try:
        from app.core.notifications.email_service import email_service
        if INVITE_TEMPLATE_KEY not in email_service.templates:
            print("[EduFlow Invite] Invite template is not registered; email not sent", flush=True)
            return False
        first = (user.full_name or "").strip().split()[0] if (user.full_name or "").strip() else "there"
        return bool(await email_service.send_email(
            template_key=INVITE_TEMPLATE_KEY, to_email=user.email,
            context={"name": user.full_name, "first_name": first, "username": user.email, "email": user.email,
                     "login_url": invite_url(token), "platform_name": "EduFlow",
                     "school_name": org.name, "invite_url": invite_url(token), "valid_hours": hours},
            idempotency_key=email_service.new_idempotency_key("owner-invite", invite_id),
        ))
    except Exception as e:  # the invite exists either way; it can be sent again
        print(f"[EduFlow Invite] Could not send invite email: {type(e).__name__}", flush=True)
        return False


async def _valid(db: AsyncSession, token: str):
    now = datetime.now(timezone.utc)
    row = (await db.execute(
        select(SchoolInvite, User, Organization)
        .join(User, SchoolInvite.user_id == User.id)
        .join(Organization, SchoolInvite.organization_id == Organization.id)
        .where(SchoolInvite.token_hash == hash_token(token), SchoolInvite.used_at.is_(None),
               SchoolInvite.expires_at > now)
    )).first()
    if not row:
        return None
    _, user, org = row
    if not user.is_active or not org.is_active or user.hashed_password != PENDING_HASH:
        return None
    return row


_PAGE = """<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex"><title>EduFlow</title><style>
body{margin:0;font:16px/1.5 system-ui,sans-serif;background:#f6f7fb;color:#1c2230}main{max-width:420px;margin:48px auto;padding:0 16px}
.c{background:#fff;border:1px solid #dfe3ec;border-radius:12px;padding:24px}h1{font-size:20px;margin:0 0 8px}p{color:#5d6678}
label{display:block;margin:14px 0 0;font-size:14px;color:#5d6678}input{display:block;width:100%;box-sizing:border-box;margin-top:4px;padding:10px 12px;font:inherit;border:1px solid #dfe3ec;border-radius:8px}
button{margin-top:18px;padding:12px 18px;font:inherit;border:0;border-radius:8px;background:#4f46e5;color:#fff;min-height:44px;cursor:pointer}button:disabled{opacity:.5}
.e{color:#b42318;font-size:14px;min-height:20px}a{color:#4f46e5}[hidden]{display:none}</style></head><body><main><div class="c">
<div id="load"><h1>EduFlow</h1><p>Checking your link...</p></div>
<div id="bad" hidden><h1>This link has expired or was already used</h1><p>Ask the EduFlow team to send you a new invite.</p></div>
<form id="f" hidden><h1>Set your password</h1><p id="who"></p>
<label>New password (8 or more characters)<input id="p" type="password" minlength="8" maxlength="128" autocomplete="new-password" required></label>
<label>Repeat password<input id="q" type="password" minlength="8" maxlength="128" autocomplete="new-password" required></label>
<p id="m" class="e" role="alert"></p><button id="b" type="submit">Save password</button></form>
<div id="ok" hidden><h1>Password saved</h1><p>You can now <a id="l" href="#">sign in to your school</a>.</p></div>
</div></main>
<script>
(function(){
var t=location.hash.slice(1);
history.replaceState(null,"",location.pathname);
var base=location.pathname.replace(/\/$/,""),$=function(i){return document.getElementById(i)};
function post(path,body){return fetch(base+path,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify(body)}).then(function(r){return r.json().catch(function(){return{}}).then(function(d){return{ok:r.ok,d:d}})})}
function show(id){["load","bad","f","ok"].forEach(function(x){$(x).hidden=x!==id})}
if(!t){show("bad");return}
post("/check",{token:t}).then(function(r){
if(!r.ok){show("bad");return}
$("who").textContent=r.d.school+" - "+r.d.email;show("f")}).catch(function(){show("bad")});
$("f").addEventListener("submit",function(e){e.preventDefault();$("m").textContent="";
var p=$("p").value,q=$("q").value;
if(p!==q){$("m").textContent="The two passwords do not match.";return}
$("b").disabled=true;
post("/accept",{token:t,password:p}).then(function(r){
if(r.ok){$("l").href=r.d.login_url;t="";show("ok");return}
$("m").textContent=typeof r.d.detail==="string"?r.d.detail:"Could not save the password.";$("b").disabled=false
}).catch(function(){$("m").textContent="Could not reach the server.";$("b").disabled=false})});
})();
</script></body></html>"""


@router.get("", response_class=HTMLResponse)
async def invite_page():
    """Static page. The token stays in the URL fragment, which browsers never send to a server."""
    return HTMLResponse(_PAGE, headers=_NO_CACHE)


class TokenBody(BaseModel):
    token: str = Field(..., min_length=20, max_length=100)


class AcceptInvite(TokenBody):
    password: str = Field(..., min_length=8, max_length=128)


_BAD = "This link has expired or was already used"


@router.post("/check")
async def check_invite(body: TokenBody, db: AsyncSession = Depends(get_db)):
    row = await _valid(db, body.token)
    if not row:
        raise HTTPException(status_code=400, detail=_BAD)
    _, user, org = row
    return {"school": org.name, "email": user.email}


@router.post("/accept")
async def accept_invite(body: AcceptInvite, db: AsyncSession = Depends(get_db)):
    bad = HTTPException(status_code=400, detail=_BAD)
    now = datetime.now(timezone.utc)
    # Claim the invite in one statement so two requests cannot both succeed.
    claimed = (await db.execute(
        update(SchoolInvite)
        .where(SchoolInvite.token_hash == hash_token(body.token), SchoolInvite.used_at.is_(None),
               SchoolInvite.expires_at > now)
        .values(used_at=now).returning(SchoolInvite.user_id, SchoolInvite.organization_id)
    )).first()
    if not claimed:
        await db.rollback()
        raise bad
    user = (await db.execute(select(User).where(User.id == claimed[0]))).scalar_one_or_none()
    org = (await db.execute(select(Organization).where(Organization.id == claimed[1]))).scalar_one_or_none()
    if not user or not org or not user.is_active or not org.is_active or user.hashed_password != PENDING_HASH:
        await db.rollback()
        raise bad
    user.hashed_password = get_password_hash(body.password)
    await db.commit()
    return {"status": "success", "login_url": f"{settings.tenant_url(org.slug)}/login"}
