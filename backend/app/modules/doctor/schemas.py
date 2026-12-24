from typing import Any

from pydantic import BaseModel, ConfigDict, Field

from app.modules.doctor.specialties import resolve_specialty_display


class PublicDoctorProfile(BaseModel):
    """Strict allowlist model for public doctor profiles and search results."""

    id: str
    name: str
    specialty: str | None = None
    specialty_name: str | None = None
    specialty_en: str | None = None
    specialty_bn: str | None = None
    city: str | None = None
    area: str | None = None
    chamber_address: str | None = None
    consultation_fee: str | None = None

    model_config = ConfigDict(extra="ignore")


class DoctorSearchResponse(BaseModel):
    """Paginated response for GET /doctors/search."""

    doctors: list[PublicDoctorProfile] = Field(default_factory=list)
    next_cursor: str | None = None

    model_config = ConfigDict(extra="ignore")


class DoctorSuggestionItem(PublicDoctorProfile):
    """Public doctor allowlist entry with a plain localized match reason."""

    reason: str

    model_config = ConfigDict(extra="ignore")


class DoctorSuggestionsResponse(BaseModel):
    """Response for GET /doctors/suggestions (deterministic, no LLM)."""

    suggestions: list[DoctorSuggestionItem] = Field(default_factory=list)
    specialties: list[str] = Field(default_factory=list)

    model_config = ConfigDict(extra="ignore")


def to_public_doctor_profile(
    doc: dict[str, Any],
    language: str | None = "en",
) -> dict[str, Any]:
    """
    Build a strict public doctor profile dictionary from a user document.
    Never exposes email, phone, date_of_birth, uid internals, bmdc_number,
    verification documents, or FCM tokens.
    """
    raw_specialty = doc.get("specialty")
    specialty_id = (
        raw_specialty.strip()
        if isinstance(raw_specialty, str) and raw_specialty.strip()
        else None
    )
    specialty_name, specialty_en, specialty_bn = resolve_specialty_display(
        specialty_id=specialty_id,
        specialty_other=doc.get("specialty_other"),
        language=language,
    )
    return {
        "id": str(doc.get("id") or doc.get("uid") or ""),
        "name": str(doc.get("name") or ""),
        "specialty": specialty_id,
        "specialty_name": specialty_name,
        "specialty_en": specialty_en,
        "specialty_bn": specialty_bn,
        "city": doc.get("city"),
        "area": doc.get("area"),
        "chamber_address": doc.get("chamber_address"),
        "consultation_fee": doc.get("consultation_fee"),
    }
