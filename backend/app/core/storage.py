"""Where uploaded files live, chosen by environment.

Nothing is hardcoded: the backend is "local" (a directory on a mounted volume) or "s3"
(any S3-compatible store), and anything else means uploads are switched off and say so.
"""
import os
from pathlib import Path
from typing import Optional


class StorageNotConfigured(Exception):
    """Raised when uploads are asked for but this server has no place to put them."""


def backend() -> str:
    return (os.getenv("STORAGE_BACKEND") or "none").strip().lower()


def describe() -> dict:
    name = backend()
    if name == "local":
        return {"backend": "local", "configured": True, "path": local_root()}
    if name == "s3":
        bucket = (os.getenv("S3_BUCKET") or "").strip()
        return {
            "backend": "s3",
            "configured": bool(bucket),
            "bucket": bucket or None,
            "endpoint": (os.getenv("S3_ENDPOINT") or "").strip() or None,
        }
    return {"backend": name or "none", "configured": False}


def local_root() -> str:
    return os.getenv("STORAGE_LOCAL_PATH") or "/tmp/eduflow-uploads"


def _local_path(key: str) -> Path:
    root = Path(local_root()).resolve()
    target = (root / key).resolve()
    if root not in target.parents and target != root:
        raise StorageNotConfigured("refusing a path outside the upload directory")
    return target


def save(key: str, data: bytes, content_type: str) -> str:
    """Stores the bytes and returns a locator to read them back with."""
    name = backend()
    if name == "local":
        path = _local_path(key)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
        return f"local:{key}"
    if name == "s3":
        bucket = (os.getenv("S3_BUCKET") or "").strip()
        if not bucket:
            raise StorageNotConfigured("S3_BACKEND is set but S3_BUCKET is empty")
        try:
            import boto3  # noqa: F401
        except ImportError:
            raise StorageNotConfigured(
                "The S3 backend needs the boto3 library, which is not installed. Add boto3 to "
                "backend/requirements.txt, or set STORAGE_BACKEND=local to use a directory."
            )
        import boto3

        client = boto3.client(
            "s3",
            region_name=(os.getenv("S3_REGION") or "").strip() or None,
            endpoint_url=(os.getenv("S3_ENDPOINT") or "").strip() or None,
            aws_access_key_id=(os.getenv("S3_ACCESS_KEY") or "").strip() or None,
            aws_secret_access_key=(os.getenv("S3_SECRET_KEY") or "").strip() or None,
        )
        client.put_object(Bucket=bucket, Key=key, Body=data, ContentType=content_type)
        return f"s3:{bucket}/{key}"
    raise StorageNotConfigured(
        "Uploads are switched off on this server. Set STORAGE_BACKEND=local with "
        "STORAGE_LOCAL_PATH, or STORAGE_BACKEND=s3 with S3_BUCKET and credentials."
    )


def read(locator: str) -> Optional[bytes]:
    kind, _, rest = locator.partition(":")
    if kind == "local":
        path = _local_path(rest)
        if not path.exists():
            return None
        return path.read_bytes()
    if kind == "s3":
        bucket, _, key = rest.partition("/")
        try:
            import boto3
        except ImportError:
            raise StorageNotConfigured("The S3 backend needs the boto3 library")
        client = boto3.client(
            "s3",
            region_name=(os.getenv("S3_REGION") or "").strip() or None,
            endpoint_url=(os.getenv("S3_ENDPOINT") or "").strip() or None,
            aws_access_key_id=(os.getenv("S3_ACCESS_KEY") or "").strip() or None,
            aws_secret_access_key=(os.getenv("S3_SECRET_KEY") or "").strip() or None,
        )
        try:
            obj = client.get_object(Bucket=bucket, Key=key)
        except Exception:
            return None
        return obj["Body"].read()
    return None


def delete(locator: str) -> bool:
    kind, _, rest = locator.partition(":")
    if kind == "local":
        path = _local_path(rest)
        if path.exists():
            path.unlink()
            return True
        return False
    if kind == "s3":
        bucket, _, key = rest.partition("/")
        try:
            import boto3
        except ImportError:
            raise StorageNotConfigured("The S3 backend needs the boto3 library")
        client = boto3.client(
            "s3",
            region_name=(os.getenv("S3_REGION") or "").strip() or None,
            endpoint_url=(os.getenv("S3_ENDPOINT") or "").strip() or None,
            aws_access_key_id=(os.getenv("S3_ACCESS_KEY") or "").strip() or None,
            aws_secret_access_key=(os.getenv("S3_SECRET_KEY") or "").strip() or None,
        )
        client.delete_object(Bucket=bucket, Key=key)
        return True
    return False
