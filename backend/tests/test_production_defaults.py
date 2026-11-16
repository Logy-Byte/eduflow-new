"""Settings must behave like production, with no development switches.

Nothing here touches the database.
"""
import pytest

from app.core.config import Settings

STRONG_KEY = "x" * 40


def _clean(monkeypatch):
    for name in ("ENVIRONMENT", "BASE_DOMAIN", "PUBLIC_SCHEME", "PUBLIC_PORT"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("SECRET_KEY", STRONG_KEY)


def test_environment_defaults_to_production(monkeypatch):
    _clean(monkeypatch)
    assert Settings(_env_file=None).ENVIRONMENT == "production"


def test_there_are_no_demo_or_simulation_switches():
    s = Settings(_env_file=None, SECRET_KEY=STRONG_KEY)
    assert not hasattr(s, "seed_demo_enabled")
    assert not hasattr(s, "payment_simulation_enabled")
    assert "SEED_DEMO_DATA" not in Settings.model_fields
    assert "PAYMENT_SIMULATION" not in Settings.model_fields


def test_urls_use_https_and_no_port_even_if_development_is_set(monkeypatch):
    _clean(monkeypatch)
    monkeypatch.setenv("ENVIRONMENT", "development")
    s = Settings(_env_file=None)
    assert s.public_scheme == "https"
    assert s.public_port == ""
    assert s.base_domain != "localhost"
    assert s.tenant_url("acme").startswith("https://acme.")


def test_placeholder_secret_key_is_always_refused(monkeypatch):
    _clean(monkeypatch)
    monkeypatch.setenv("SECRET_KEY", "changeme")
    with pytest.raises(ValueError):
        Settings(_env_file=None)
    monkeypatch.setenv("ENVIRONMENT", "development")
    with pytest.raises(ValueError):
        Settings(_env_file=None)


def test_database_url_is_required(monkeypatch):
    _clean(monkeypatch)
    monkeypatch.delenv("DATABASE_URL", raising=False)
    with pytest.raises(ValueError):
        Settings(_env_file=None)


def test_sqlite_database_url_is_refused(monkeypatch):
    _clean(monkeypatch)
    monkeypatch.setenv("DATABASE_URL", "sqlite+aiosqlite:///./x.db")
    with pytest.raises(ValueError):
        Settings(_env_file=None)


def test_postgresql_database_url_is_accepted(monkeypatch):
    _clean(monkeypatch)
    monkeypatch.setenv("DATABASE_URL", "postgresql+asyncpg://u:p@localhost:5432/db_test")
    assert Settings(_env_file=None).DATABASE_URL.startswith("postgresql")
