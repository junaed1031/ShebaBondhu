from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, field_validator

from app.core.errors import ValidationError

ALLOWED_LANGUAGES: tuple[str, str] = ("bn", "en")
ALLOWED_DAYS: tuple[int, int, int] = (7, 14, 30)
DEFAULT_DAYS = 14
MAX_NOTE_LENGTH = 500


class PatientSummaryRequest(BaseModel):
    """Request body for POST /pdf/doctor-summary (patient only)."""

    language: Literal["bn", "en"] | None = None
    days: int = DEFAULT_DAYS
    note: str | None = None

    model_config = ConfigDict(extra="ignore")

    @field_validator("language", mode="before")
    @classmethod
    def normalize_language(cls, v: Any) -> Any:
        if v is None:
            return None
        if isinstance(v, str):
            cleaned = v.strip().lower()
            if not cleaned:
                return None
            return cleaned
        return v

    @field_validator("days", mode="before")
    @classmethod
    def validate_days(cls, v: Any) -> int:
        if isinstance(v, bool):
            raise ValueError("days must be 7, 14, or 30")
        try:
            int_val = int(v)
        except (TypeError, ValueError) as exc:
            raise ValueError("days must be 7, 14, or 30") from exc
        if isinstance(v, float) and not v.is_integer():
            raise ValueError("days must be 7, 14, or 30")
        if int_val not in ALLOWED_DAYS:
            raise ValueError("days must be 7, 14, or 30")
        return int_val

    @field_validator("note", mode="before")
    @classmethod
    def validate_note(cls, v: Any) -> str | None:
        if v is None:
            return None
        if not isinstance(v, str):
            raise ValueError("note must be a string")
        cleaned = v.strip()
        if not cleaned:
            return None
        if len(cleaned) > MAX_NOTE_LENGTH:
            raise ValueError(f"note must be at most {MAX_NOTE_LENGTH} characters")
        return cleaned


def validate_days_param(days: int) -> int:
    """Validate query param `days` for GET /appointments/{id}/summary.pdf."""
    if isinstance(days, bool) or not isinstance(days, int) or days not in ALLOWED_DAYS:
        raise ValidationError(
            message="days must be 7, 14, or 30",
            error_code="VALIDATION_ERROR",
            details={"field": "days"},
        )
    return days


def validate_language_param(language: str | None, fallback: str | None = "bn") -> str:
    """Validate optional query param `language` ('bn'|'en'), falling back to profile language."""
    if language is not None:
        cleaned = language.strip().lower()
        if cleaned:
            if cleaned not in ALLOWED_LANGUAGES:
                raise ValidationError(
                    message="language must be 'bn' or 'en'",
                    error_code="VALIDATION_ERROR",
                    details={"field": "language"},
                )
            return cleaned
    if isinstance(fallback, str) and fallback.strip().lower() in ALLOWED_LANGUAGES:
        return fallback.strip().lower()
    return "bn"
