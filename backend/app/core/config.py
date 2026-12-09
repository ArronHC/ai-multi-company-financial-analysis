import os
import secrets
import shutil
from dataclasses import dataclass, field
from pathlib import Path

from sqlalchemy import URL


def default_database_url() -> str | URL:
    env_url = os.getenv("DATABASE_URL")
    if env_url:
        return env_url
    root = Path(__file__).resolve().parents[3]
    real_seed = root / "data" / "ai_fas_real.db"
    runtime_db = root / "backend" / ".runtime" / "ai_fas.local.db"
    if real_seed.exists():
        if not runtime_db.exists():
            runtime_db.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(real_seed, runtime_db)
        return URL.create("sqlite", database=str(runtime_db))
    return URL.create("sqlite", database=str(root / "docs" / "db_design" / "db" / "ai_fas.db"))


@dataclass(frozen=True)
class Settings:
    database_url: str | URL = field(default_factory=default_database_url)
    jwt_secret: str = field(default_factory=lambda: os.getenv("JWT_SECRET") or secrets.token_urlsafe(48))
    credential_secret: str | None = field(default_factory=lambda: os.getenv("CREDENTIAL_SECRET"))
    demo_captcha: bool = field(default_factory=lambda: os.getenv("DEMO_CAPTCHA", "1") == "1")
    allowed_hosts: frozenset[str] = field(default_factory=lambda: frozenset(
        host.strip().lower() for host in os.getenv("OUTBOUND_HOSTS", "").split(",") if host.strip()
    ))
    cors_origins: tuple[str, ...] = ("http://127.0.0.1:5173", "http://localhost:5173")
    idle_seconds: int = 1800
    token_seconds: int = 28800
    captcha_seconds: int = 120
    scheduler_seconds: int = field(default_factory=lambda: int(os.getenv("ETL_SCHEDULER_SECONDS", "0")))
