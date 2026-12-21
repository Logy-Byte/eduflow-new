"""Time-based one-time codes for two-factor sign-in, without a third-party dependency.

A TOTP secret is base32, the code is HMAC-SHA1 over the 30-second step, and a code is
accepted one step either side of now to allow for a slow phone clock. Recovery codes
are handed out once, stored as SHA-256 hashes, and each works once.
"""
import base64
import hashlib
import hmac
import secrets
import struct
import time
from typing import List, Optional, Tuple

STEP_SECONDS = 30
DIGITS = 6


def generate_secret() -> str:
    return base64.b32encode(secrets.token_bytes(20)).decode("ascii").rstrip("=")


def _normalise(secret: str) -> bytes:
    padded = secret.strip().upper()
    padded += "=" * (-len(padded) % 8)
    return base64.b32decode(padded, casefold=True)


def code_at(secret: str, for_time: Optional[float] = None) -> str:
    counter = int((for_time if for_time is not None else time.time()) // STEP_SECONDS)
    digest = hmac.new(_normalise(secret), struct.pack(">Q", counter), hashlib.sha1).digest()
    offset = digest[-1] & 0x0F
    chunk = digest[offset:offset + 4]
    number = struct.unpack(">I", chunk)[0] & 0x7FFFFFFF
    return str(number % (10 ** DIGITS)).zfill(DIGITS)


def verify_code(secret: str, code: str, window: int = 1) -> bool:
    """True when the code matches now, or one step either side."""
    if not secret or not code:
        return False
    candidate = str(code).strip().replace(" ", "")
    if not candidate.isdigit() or len(candidate) != DIGITS:
        return False
    now = time.time()
    for offset in range(-window, window + 1):
        if hmac.compare_digest(code_at(secret, now + offset * STEP_SECONDS), candidate):
            return True
    return False


def provisioning_uri(secret: str, account: str, issuer: str = "EduFlow") -> str:
    from urllib.parse import quote

    label = quote(f"{issuer}:{account}")
    return (
        f"otpauth://totp/{label}?secret={secret}&issuer={quote(issuer)}"
        f"&algorithm=SHA1&digits={DIGITS}&period={STEP_SECONDS}"
    )


def _hash_recovery(code: str) -> str:
    return hashlib.sha256(code.strip().upper().encode("utf-8")).hexdigest()


def new_recovery_codes(count: int = 8) -> Tuple[List[str], List[str]]:
    """Plain codes to show once, and the hashes to keep."""
    plain = ["-".join(secrets.token_hex(2).upper() for _ in range(2)) for _ in range(count)]
    return plain, [_hash_recovery(c) for c in plain]


def use_recovery_code(code: str, stored_hashes: Optional[List[str]]) -> Tuple[bool, List[str]]:
    """Returns whether the code was one of the stored ones, and what is left."""
    hashes = list(stored_hashes or [])
    target = _hash_recovery(code)
    for index, stored in enumerate(hashes):
        if hmac.compare_digest(stored, target):
            return True, hashes[:index] + hashes[index + 1:]
    return False, hashes
