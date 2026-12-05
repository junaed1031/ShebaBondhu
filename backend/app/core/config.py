from functools import lru_cache
from pathlib import Path
from pydantic_settings import BaseSettings, SettingsConfigDict

_BACKEND_DIR = Path(__file__).resolve().parent.parent.parent
_ENV_FILE = _BACKEND_DIR / ".env"


class Settings(BaseSettings):
    FIREBASE_PROJECT_ID: str = ""
    GOOGLE_APPLICATION_CREDENTIALS: str = ""
    APP_ENV: str = "development"
    CRON_SECRET: str = ""
    MISSED_GRACE_MINUTES: int = 30
    DOSE_EARLY_WINDOW_MINUTES: int = 60
    PRE_ALERT_MINUTES: int = 10
    EMERGENCY_ALERT_COOLDOWN_MINUTES: int = 10
    LLM_PROVIDER: str = ""
    LLM_API_KEY: str = ""
    LLM_MODEL: str = ""
    LLM_MAX_TOKENS_PER_REQUEST: int = 500
    LLM_DAILY_LIMIT_PER_USER: int = 50

    model_config = SettingsConfigDict(
        env_file=(_ENV_FILE, ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
    )


@lru_cache
def get_settings() -> Settings:
    return Settings()
