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
