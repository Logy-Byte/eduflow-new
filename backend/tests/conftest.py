"""Backend tests run against PostgreSQL only, on a disposable database whose name contains "test"."""
import os

import pytest
import pytest_asyncio

_url = os.environ.get("DATABASE_URL", "")
if not _url.startswith("postgresql"):
    pytest.exit(
        "Backend tests need DATABASE_URL set to a PostgreSQL URL (postgresql+asyncpg://...). "
        "SQLite is not supported for tests.",
        returncode=2,
    )
_dbname = _url.rsplit("/", 1)[-1].split("?")[0]
if "test" not in _dbname.lower():
    pytest.exit(
        f"Refusing to run: database name '{_dbname}' does not contain 'test'. "
        "The tests drop and recreate every table, so use a disposable test database.",
        returncode=2,
    )


@pytest_asyncio.fixture(autouse=True)
async def _postgres_only_and_clean_pool():
    from sqlalchemy import text
    from app.core.db import engine

    assert engine.dialect.name == "postgresql", engine.dialect.name
    async with engine.connect() as conn:
        version = (await conn.execute(text("select version()"))).scalar_one()
    assert version.startswith("PostgreSQL"), version
    yield
    # Each test runs in its own event loop; close pooled connections before it ends.
    await engine.dispose()
