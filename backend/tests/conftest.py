"""Backend tests run against a disposable PostgreSQL database only.

They drop and recreate every table, so the database must be chosen explicitly:
- TEST_DATABASE_URL must be set. The ambient DATABASE_URL is ignored, so a shell or .env
  pointing at a real database can never be picked up by accident.
- It must be PostgreSQL, on localhost, with a database name ending in "_test".
"""
import os
from urllib.parse import urlsplit

import pytest
import pytest_asyncio

_url = os.environ.get("TEST_DATABASE_URL", "")
if not _url.startswith("postgresql"):
    pytest.exit(
        "Set TEST_DATABASE_URL to a disposable PostgreSQL URL, e.g. "
        "postgresql+asyncpg://postgres:password@localhost:5432/eduflow_test",
        returncode=2,
    )
_parts = urlsplit(_url)
_dbname = _parts.path.lstrip("/")
if _parts.hostname not in ("localhost", "127.0.0.1", "::1"):
    pytest.exit(f"Refusing to run tests against host '{_parts.hostname}': only localhost is allowed.", returncode=2)
if not _dbname.endswith("_test"):
    pytest.exit(f"Refusing to run: database name '{_dbname}' must end with '_test'.", returncode=2)

os.environ["DATABASE_URL"] = _url


@pytest_asyncio.fixture(autouse=True)
async def _postgres_only_and_clean_pool():
    from sqlalchemy import text
    from app.core.db import engine

    assert engine.dialect.name == "postgresql", engine.dialect.name
    async with engine.connect() as conn:
        version = (await conn.execute(text("select version()"))).scalar_one()
        current = (await conn.execute(text("select current_database()"))).scalar_one()
    assert version.startswith("PostgreSQL"), version
    assert current == _dbname, current
    yield
    # Each test runs in its own event loop; close pooled connections before it ends.
    await engine.dispose()
