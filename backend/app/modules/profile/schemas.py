from datetime import date, datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


class UserProfileResponse(BaseModel):
    uid: str
    email: str | None = None
    name: str
    date_of_birth: datetime | date | str | None = None
    gender: str | None = None
    role: str
    language: str = "bn"
    phone: str | None = None
    consent_given: bool = False
    consent_given_at: datetime | str | None = None
    created_at: datetime | str | None = None
    updated_at: datetime | str | None = None
    is_active: bool = True

    # Patient-only fields
    conditions: list[str] | None = None
    allergies: list[str] | None = None
    blood_group: str | None = None
    height_cm: float | None = None
    weight_kg: float | None = None
    emergency_contact: str | None = None

    # Guardian-only fields
    whatsapp_number: str | None = None

    # Doctor-only fields
    specialty: str | None = None
    specialty_other: str | None = None
    bmdc_number: str | None = None
    verification_status: str | None = None
    verified_at: datetime | str | None = None
    verified_by: str | None = None
    city: str | None = None
    area: str | None = None
    chamber_address: str | None = None
    consultation_fee: str | None = None

    model_config = ConfigDict(extra="allow")


class ConsentRequest(BaseModel):
    consent_given: bool = Field(default=True, description="Data usage consent given status")


class ConsentResponse(BaseModel):
    consent_given: bool
    consent_given_at: datetime | str | None = None


VALID_BLOOD_GROUPS: set[str] = {"A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"}

COMMON_ALLOWED_FIELDS: set[str] = {"name", "language", "phone"}

ROLE_ALLOWED_FIELDS: dict[str, set[str]] = {
    "patient": COMMON_ALLOWED_FIELDS
    | {
        "conditions",
        "allergies",
        "blood_group",
        "height_cm",
        "weight_kg",
        "emergency_contact",
    },
    "guardian": COMMON_ALLOWED_FIELDS
    | {
        "whatsapp_number",
    },
    "doctor": COMMON_ALLOWED_FIELDS
    | {
        "specialty",
        "specialty_other",
        "bmdc_number",
        "city",
        "area",
        "chamber_address",
        "consultation_fee",
    },
}

FORBIDDEN_FIELDS: set[str] = {
    "role",
    "uid",
    "email",
    "name_lower",
    "verification_status",
    "consent_given",
    "consent_given_at",
    "created_at",
    "updated_at",
    "is_active",
    "verified_at",
    "verified_by",
}

