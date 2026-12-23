"""Uploads: off by default with a clear message, working against a directory when configured."""
import io
import os

import pytest
import pytest_asyncio
from httpx import AsyncClient, ASGITransport

from main import app
from app.core.db import Base, engine
from app.seed import ensure_default_plans

SLUG = "uploads"
EMAIL = f"admin@{SLUG}.example.com"
PASSWORD = "a-long-enough-pass"

PNG = (b"\x89PNG\r\n\x1a\n" + b"0" * 200)


@pytest_asyncio.fixture(autouse=True)
async def tables():
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)
        await conn.run_sync(Base.metadata.create_all)
    await ensure_default_plans()
    yield
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.drop_all)


def _client():
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://localhost:8020")


async def _setup(ac):
    assert (await ac.post("/api/auth/register-school", json={
        "school_name": "Upload School", "admin_name": "Up Admin",
        "admin_email": EMAIL, "admin_password": PASSWORD, "desired_subdomain": SLUG,
    })).status_code == 200
    login = await ac.post("/api/auth/login", json={"email": EMAIL, "password": PASSWORD},
                          headers={"X-Tenant-Slug": SLUG})
    h = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": SLUG}
    made = await ac.post("/api/students", json={
        "full_name": "Photo Child", "email": f"child@{SLUG}.example.com",
        "password": "another-long-pass"}, headers=h)
    return h, made.json()["id"]


@pytest.mark.asyncio
async def test_uploads_are_off_until_storage_is_configured(monkeypatch):
    monkeypatch.setenv("STORAGE_BACKEND", "none")
    async with _client() as ac:
        h, sid = await _setup(ac)
        status = (await ac.get("/api/uploads/status", headers=h)).json()
        assert status["configured"] is False
        assert "STORAGE_BACKEND" in status["message"]

        sent = await ac.post("/api/uploads", headers=h,
                             files={"file": ("a.png", io.BytesIO(PNG), "image/png")},
                             data={"purpose": "student_photo"})
        assert sent.status_code == 503
        assert "switched off" in sent.json()["detail"]


@pytest.mark.asyncio
async def test_a_configured_directory_takes_photos_with_limits(tmp_path, monkeypatch):
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("STORAGE_LOCAL_PATH", str(tmp_path))
    async with _client() as ac:
        h, sid = await _setup(ac)

        assert (await ac.get("/api/uploads/status", headers=h)).json()["configured"] is True

        photo = await ac.post(f"/api/uploads/students/{sid}/photo", headers=h,
                              files={"file": ("face.png", io.BytesIO(PNG), "image/png")})
        assert photo.status_code == 200, photo.text
        body = photo.json()
        assert body["photo"].startswith("/api/uploads/")
        assert body["upload"]["size"] == len(PNG)

        # It reads back, and it is on disk under the school's folder.
        back = await ac.get(body["photo"], headers=h)
        assert back.status_code == 200 and back.content == PNG
        # The key is <org>/<purpose>/<year>/<month>/<token>-<name>, so the original
        # name is a suffix of the stored file, not the whole file name.
        stored = [p for p in tmp_path.rglob("*") if p.is_file()]
        assert len(stored) == 1, f"expected one stored file, found {stored}"
        assert stored[0].name.endswith("-face.png"), stored[0].name
        assert stored[0].read_bytes() == PNG

        # A type the purpose does not accept is refused.
        bad_type = await ac.post("/api/uploads", headers=h,
                                 files={"file": ("evil.exe", io.BytesIO(b"MZ"), "application/x-msdownload")},
                                 data={"purpose": "student_photo"})
        assert bad_type.status_code == 422

        # A file over the photo limit is refused before anything is written.
        big = b"\x89PNG\r\n\x1a\n" + b"0" * (3 * 1024 * 1024)
        too_big = await ac.post("/api/uploads", headers=h,
                                files={"file": ("big.png", io.BytesIO(big), "image/png")},
                                data={"purpose": "student_photo"})
        assert too_big.status_code == 413

        # An unknown purpose is refused rather than guessed.
        assert (await ac.post("/api/uploads", headers=h,
                              files={"file": ("a.pdf", io.BytesIO(b"%PDF-1.4"), "application/pdf")},
                              data={"purpose": "random"})).status_code == 422

        assert (await ac.delete(f"/api/uploads/{body['upload']['id']}", headers=h)).status_code == 200
        assert (await ac.get(body["photo"], headers=h)).status_code == 404


@pytest.mark.asyncio
async def test_another_school_cannot_read_or_delete_the_file(tmp_path, monkeypatch):
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("STORAGE_LOCAL_PATH", str(tmp_path))
    async with _client() as ac:
        h, sid = await _setup(ac)
        made = await ac.post("/api/uploads", headers=h,
                             files={"file": ("note.pdf", io.BytesIO(b"%PDF-1.4 hello"), "application/pdf")},
                             data={"purpose": "document"})
        assert made.status_code == 200, made.text
        file_id = made.json()["id"]

        assert (await ac.post("/api/auth/register-school", json={
            "school_name": "Other Upload School", "admin_name": "Other Admin",
            "admin_email": "admin@uploads2.example.com", "admin_password": PASSWORD,
            "desired_subdomain": "uploads2"})).status_code == 200
        login = await ac.post("/api/auth/login",
                              json={"email": "admin@uploads2.example.com", "password": PASSWORD},
                              headers={"X-Tenant-Slug": "uploads2"})
        h2 = {"Authorization": f"Bearer {login.json()['access_token']}", "X-Tenant-Slug": "uploads2"}
        assert (await ac.get(f"/api/uploads/{file_id}", headers=h2)).status_code == 404
        assert (await ac.delete(f"/api/uploads/{file_id}", headers=h2)).status_code == 404
