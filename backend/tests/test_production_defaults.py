"""Settings must default to production behaviour.

Nothing here touches the database or the seed.
"""
import pytest

from app.core.config import Settings

STRONG_KEY = "x" * 40


def _clean(monkeypatch):
    for name in ("ENVIRONMENT", "SEED_DEMO_DATA", "PAYMENT_SIMULATION", "BASE_DOMAIN", "PUBLIC_SCHEME", "PUBLIC_PORT"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("SECRET_KEY", STRONG_KEY)


def test_environment_defaults_to_production(monkeypatch):
    _clean(monkeypatch)
    s = Settings(_env_file=None)
    assert s.ENVIRONMENT == "production"


def test_demo_seed_and_simulated_payments_are_off_by_default(monkeypatch):
    _clean(monkeypatch)
    s = Settings(_env_file=None)
    assert s.seed_demo_enabled is False
    assert s.payment_simulation_enabled is False


def test_default_urls_use_https_and_no_port(monkeypatch):
    _clean(monkeypatch)
    s = Settings(_env_file=None)
    assert s.public_scheme == "https"
    assert s.public_port == ""
    assert s.tenant_url("demo").startswith("https://demo.")


def test_placeholder_secret_key_is_refused_by_default(monkeypatch):
    _clean(monkeypatch)
    monkeypatch.setenv("SECRET_KEY", "changeme")
    with pytest.raises(ValueError):
        Settings(_env_file=None)
