from datetime import datetime, timedelta, timezone
from typing import Optional, Dict, Any
import hashlib
import hmac
import secrets
from jose import JWTError, jwt
from app.core.config import settings


def get_password_hash(password: str) -> str:
    salt = secrets.token_hex(16)
    iters = 100000
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), iters)
    return f"pbkdf2_sha256${iters}${salt}${dk.hex()}"


def verify_password(plain_password: str, hashed_password: str) -> bool:
    if not hashed_password or not hashed_password.startswith("pbkdf2_sha256$"):
        return False
    try:
        _, iter_str, salt, hash_hex = hashed_password.split("$")
        iterations = int(iter_str)
        dk = hashlib.pbkdf2_hmac("sha256", plain_password.encode("utf-8"), salt.encode("utf-8"), iterations)
        return hmac.compare_digest(dk.hex(), hash_hex)
    except Exception:
        return False


def password_fingerprint(hashed_password: str) -> str:
    """Keyed fingerprint of the stored password hash. Embedded in tokens as `pv` so a
    password change makes older sessions fail. Never contains the raw hash."""
    return hmac.new(
        settings.SECRET_KEY.encode("utf-8"),
        ("pv:" + (hashed_password or "")).encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()[:32]


def create_access_token(data: Dict[str, Any], expires_delta: Optional[timedelta] = None) -> str:
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + (
        expires_delta or timedelta(minutes=settings.ACCESS_TOKEN_EXPIRE_MINUTES)
    )
    to_encode.update({"exp": expire, "type": "access"})
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def create_refresh_token(data: Dict[str, Any]) -> str:
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS)
    to_encode.update({"exp": expire, "type": "refresh"})
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def create_handoff_token(user_id: int, organization_id: int, campus_id: Optional[int] = None) -> str:
    """Short-lived single-use token to transition from main domain sign-up to <slug>.base_domain."""
    to_encode = {
        "sub": str(user_id),
        "org_id": organization_id,
        "campus_id": campus_id,
        "jti": secrets.token_hex(16),
        "type": "handoff",
        "exp": datetime.now(timezone.utc) + timedelta(minutes=2),
    }
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def decode_token(token: str) -> Optional[Dict[str, Any]]:
    try:
        return jwt.decode(token, settings.SECRET_KEY, algorithms=[settings.ALGORITHM])
    except JWTError:
        return None

def create_reset_token(user) -> str:
    """Short-lived single-use token for a password reset. Bound to the current
    password hash so it stops working the moment the password changes."""
    to_encode = {
        "sub": str(user.id),
        "org_id": user.organization_id,
        "pv": password_fingerprint(user.hashed_password),
        "exp": datetime.now(timezone.utc) + timedelta(minutes=30),
        "type": "reset",
    }
    return jwt.encode(to_encode, settings.SECRET_KEY, algorithm=settings.ALGORITHM)


def decode_reset_token(token: str) -> Optional[Dict[str, Any]]:
    payload = decode_token(token)
    if not payload or payload.get("type") != "reset":
        return None
    return payload
