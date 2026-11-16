"""Backend tests run on a database that this test run creates and drops itself.

Why: the tests drop and recreate every table, so they must never touch a database someone else owns.

Guards (all must hold, otherwise pytest exits before the app is imported):
- TEST_DATABASE_URL must be set explicitly. It names the PostgreSQL SERVER to use (any database on it,
  usually "postgres"); the ambient DATABASE_URL is ignored.
- The server must be localhost, 127.0.0.1 or ::1.
- The run creates its own database "eduflow_test_<random>", points the app at it, and drops only that
  database when the session ends. No existing database is ever opened by the tests.
"""
import asyncio
import os
import re
import uuid
from urllib.parse import urlsplit, urlunsplit

import pytest
import pytest_asyncio

_url = os.environ.get("TEST_DATABASE_URL", "")
if not _url.startswith("postgresql"):
    pytest.exit(
        "Set TEST_DATABASE_URL to a local PostgreSQL server URL, e.g. "
        "postgresql+asyncpg://postgres:password@localhost:5432/postgres. "
        "The tests create and drop their own database on that server.",
        returncode=2,
    )
_parts = urlsplit(_url)
if _parts.hostname not in ("localhost", "127.0.0.1", "::1"):
    pytest.exit(f"Refusing to run tests against host '{_parts.hostname}': only localhost is allowed.", returncode=2)

_TEST_DB = "eduflow_test_" + uuid.uuid4().hex[:12]
assert re.fullmatch(r"eduflow_test_[0-9a-f]{12}", _TEST_DB)
_ADMIN_DSN = urlunsplit(("postgresql", _parts.netloc, _parts.path or "/postgres", "", ""))
_APP_URL = urlunsplit((_parts.scheme if "+" in _parts.scheme else "postgresql+asyncpg", _parts.netloc, "/" + _TEST_DB, "", ""))


async def _admin(sql):
    import asyncpg

    conn = await asyncpg.connect(_ADMIN_DSN)
    try:
        await conn.execute(sql)
    finally:
        await conn.close()


asyncio.run(_admin(f'CREATE DATABASE "{_TEST_DB}"'))
os.environ["DATABASE_URL"] = _APP_URL


def pytest_sessionfinish(session, exitstatus):
    try:
        asyncio.run(_admin(f'DROP DATABASE IF EXISTS "{_TEST_DB}" WITH (FORCE)'))
    except Exception as exc:  # leave a clear trace, never fail the run because of cleanup
        print(f"WARNING: could not drop test database {_TEST_DB}: {exc}")


@pytest_asyncio.fixture(autouse=True)
async def _postgres_only_and_clean_pool():
    from sqlalchemy import text
    from app.core.db import engine

    assert engine.dialect.name == "postgresql", engine.dialect.name
    async with engine.connect() as conn:
        version = (await conn.execute(text("select version()"))).scalar_one()
        current = (await conn.execute(text("select current_database()"))).scalar_one()
    assert version.startswith("PostgreSQL"), version
    assert current == _TEST_DB, current
    yield
    # Each test runs in its own event loop; close pooled connections before it ends.
    await engine.dispose()
