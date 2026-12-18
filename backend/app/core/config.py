import json
from typing import List, Optional, Union
from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    PROJECT_NAME: str = "EduFlow"
    ENVIRONMENT: str = "production"  # kept so existing .env files still load
    HOST: str = "0.0.0.0"
    PORT: int = 8020
    SECRET_KEY: str = "eduflow-super-secret-jwt-key-2026-secure-random-32chars"
    ALGORITHM: str = "HS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 60 * 24  # 1 day
    REFRESH_TOKEN_EXPIRE_DAYS: int = 14
    # Required, PostgreSQL only (e.g. postgresql+asyncpg://user:pass@host:5432/db). No default on purpose.
    DATABASE_URL: str

    # Razorpay Payment Gateway Settings
    RAZORPAY_KEY_ID: str = "rzp_test_placeholder_key"
    RAZORPAY_KEY_SECRET: str = "rzp_test_placeholder_secret"
    RAZORPAY_WEBHOOK_SECRET: str = "rzp_test_placeholder_webhook"

    # Multi-tenancy / domains
    # Main portal lives on BASE_DOMAIN, each institution workspace on <slug>.BASE_DOMAIN
    BASE_DOMAIN: Optional[str] = None
    PUBLIC_SCHEME: Optional[str] = None
    PUBLIC_PORT: Optional[str] = None
    API_HOSTS: Union[List[str], str] = ["api.eduflow.logybyte.in"]

    # Internal platform admin: comma-separated emails allowed to use /api/platform.
    # Empty means nobody, whatever the is_platform_admin flag says in the database.
    PLATFORM_ADMIN_EMAILS: Union[List[str], str] = []
    # Optional shared service key for central AdminFlow control plane (X-Platform-Admin-Key)
    PLATFORM_ADMIN_API_KEY: str = ""

    # Frontend & CORS
    FRONTEND_URL: str = "http://localhost:5175"
    CORS_ORIGINS: Union[List[str], str] = [
        "http://localhost:5175",
        "http://127.0.0.1:5175",
        "http://localhost:3000",
        "http://localhost:5173",
        "http://localhost:5174",
        "http://localhost:8080",
    ]

    # Exact origins of internal browser panels (not wildcards) that may call this API
    # in addition to CORS_ORIGINS. The onboarding panel is a static site, so it is
    # not a tenant subdomain and the base-domain rule does not cover it.
    PANEL_ORIGINS: Union[List[str], str] = ["https://onboarding.logybyte.in"]

    @property
    def base_domain(self) -> str:
        raw = self.BASE_DOMAIN or "eduflow.logybyte.in"
        return raw.strip().lower().strip(".")

    @property
    def public_scheme(self) -> str:
        return self.PUBLIC_SCHEME or "https"

    @property
    def public_port(self) -> str:
        return self.PUBLIC_PORT or ""

    @property
    def platform_admin_emails(self) -> set:
        raw = self.PLATFORM_ADMIN_EMAILS or []
        if isinstance(raw, str):
            raw = [raw]
        return {str(e).strip().lower() for e in raw if str(e).strip()}

    def tenant_url(self, slug: str) -> str:
        port = f":{self.public_port}" if self.public_port else ""
        return f"{self.public_scheme}://{slug}.{self.base_domain}{port}"

    def main_url(self) -> str:
        port = f":{self.public_port}" if self.public_port else ""
        return f"{self.public_scheme}://{self.base_domain}{port}"

    @field_validator("BASE_DOMAIN", "PUBLIC_SCHEME", "PUBLIC_PORT", mode="before")
    @classmethod
    def empty_means_default(cls, v):
        if isinstance(v, str) and v.strip() == "":
            return None
        return v

    @field_validator("DATABASE_URL")
    @classmethod
    def require_postgresql(cls, v):
        if not (v or "").strip().lower().startswith("postgresql"):
            raise ValueError("DATABASE_URL must be a PostgreSQL URL (postgresql+asyncpg://...). SQLite is not supported.")
        return v

    @field_validator("CORS_ORIGINS", "API_HOSTS", "PLATFORM_ADMIN_EMAILS", "PANEL_ORIGINS", mode="before")
    @classmethod
    def parse_list_field(cls, v):
        if isinstance(v, str):
            v = v.strip()
            if v.startswith("[") and v.endswith("]"):
                try:
                    return json.loads(v)
                except Exception:
                    pass
            return [i.strip() for i in v.split(",") if i.strip()]
        return v

    @model_validator(mode="after")
    def require_real_secret_key(self):
        """Refuse to start with a missing or placeholder SECRET_KEY."""
        key = (self.SECRET_KEY or "").strip()
        placeholders = {"", "changeme", "change-me", "secret", "supersecretkey",
                        str(type(self).model_fields["SECRET_KEY"].default)}
        if key.lower() in {p.lower() for p in placeholders}:
            raise ValueError(
                "SECRET_KEY is missing or a placeholder. Set a unique SECRET_KEY in the environment "
                "before starting."
            )
        return self

    class Config:
        env_file = ".env"
        extra = "ignore"


settings = Settings()
