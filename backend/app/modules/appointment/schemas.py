from datetime import date, datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, StrictBool, field_validator

from app.core.datetime_utils import (
    DHAKA_TZ,
    parse_datetime_dhaka,
    validate_date_format,
    validate_time_format,
)
from app.modules.doctor.specialties import resolve_specialty_display

PREFERRED_TIME_WINDOWS = frozenset({"morning", "afternoon", "evening"})
DEFAULT_WINDOW_TIMES: dict[str, str] = {
    "morning": "09:00",
    "afternoon": "15:00",
    "evening": "18:00",
}
DEFAULT_UNSPECIFIED_TIME = "10:00"

STORED_STATUSES = frozenset(
    {"requested", "confirmed", "rejected", "cancelled", "completed"}
)
VALID_FILTER_STATUSES = frozenset(
    {"requested", "confirmed", "rejected", "cancelled", "completed", "expired"}
)
TERMINAL_STATUSES = frozenset({"rejected", "cancelled", "completed", "expired"})
MAX_REASON_LENGTH = 300


class AppointmentCreateRequest(BaseModel):
    """Request payload for POST /appointments."""

    doctor_id: str
    preferred_date: str
    preferred_time: str | None = None
    reason: str
    allow_summary: StrictBool = False

    @field_validator("doctor_id")
    @classmethod
    def validate_doctor_id(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("doctor_id is required")
        return cleaned

    @field_validator("preferred_date")
    @classmethod
    def validate_preferred_date(cls, v: str) -> str:
        cleaned = v.strip()
        if not validate_date_format(cleaned):
            raise ValueError("preferred_date must be in YYYY-MM-DD format")
        try:
            date.fromisoformat(cleaned)
        except ValueError as exc:
            raise ValueError("preferred_date is not a valid calendar date") from exc
        return cleaned

    @field_validator("preferred_time")
    @classmethod
    def validate_preferred_time(cls, v: str | None) -> str | None:
        if v is None:
            return None
        cleaned = v.strip()
        if not cleaned:
            return None
        low = cleaned.lower()
        if low in PREFERRED_TIME_WINDOWS:
            return low
        if validate_time_format(cleaned):
            return cleaned
        raise ValueError(
            "preferred_time must be 'morning', 'afternoon', 'evening', or 'HH:MM'"
        )

    @field_validator("reason")
    @classmethod
    def validate_reason(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("reason is required")
        if len(cleaned) > MAX_REASON_LENGTH:
            raise ValueError(f"reason must be at most {MAX_REASON_LENGTH} characters")
        return cleaned


class ConfirmAppointmentRequest(BaseModel):
    """Optional request payload for POST /appointments/{id}/confirm."""

    scheduled_at: str | None = None

    @field_validator("scheduled_at")
    @classmethod
    def clean_scheduled_at(cls, v: str | None) -> str | None:
        if v is None:
            return None
        cleaned = v.strip()
        return cleaned or None


class ReasonOptionalRequest(BaseModel):
    """Optional reason payload for reject or cancel endpoints."""

    reason: str | None = None

    @field_validator("reason")
    @classmethod
    def validate_optional_reason(cls, v: str | None) -> str | None:
        if v is None:
            return None
        cleaned = v.strip()
        if not cleaned:
            return None
        if len(cleaned) > MAX_REASON_LENGTH:
            raise ValueError(f"reason must be at most {MAX_REASON_LENGTH} characters")
        return cleaned


class SummaryPermissionRequest(BaseModel):
    """Request payload for PATCH /appointments/{id}/summary-permission."""

    allow_summary: StrictBool


class PatientAppointmentView(BaseModel):
    """Appointment view returned to the owning patient."""

    id: str
    doctor_id: str
    doctor_name: str
    specialty: str | None = None
    specialty_name: str | None = None
    status: str
    preferred_date: str
    preferred_time: str | None = None
    scheduled_at: str | None = None
    reason: str
    allow_summary: bool
    status_reason: str | None = None
    cancelled_by: str | None = None
    summary_last_viewed_at: str | None = None
    created_at: str
    updated_at: str

    model_config = ConfigDict(extra="ignore")


class DoctorAppointmentView(BaseModel):
    """
    Explicit allowlist view returned to the appointment's doctor.
    Never exposes patient email, phone, date_of_birth, health profile,
    readings, medicines, chats, or FCM tokens.
    """

    id: str
    patient_id: str
    patient_name: str
    patient_age: int | None = None
    patient_gender: str | None = None
    reason: str
    preferred_date: str
    preferred_time: str | None = None
    scheduled_at: str | None = None
    status: str
    allow_summary: bool
    status_reason: str | None = None
    cancelled_by: str | None = None
    created_at: str
    updated_at: str

    model_config = ConfigDict(extra="ignore")


class AppointmentListResponse(BaseModel):
    """Paginated response for GET /appointments."""

    appointments: list[PatientAppointmentView | DoctorAppointmentView] = Field(
        default_factory=list
    )
    next_cursor: str | None = None

    model_config = ConfigDict(extra="ignore")


def compute_effective_status(doc: dict[str, Any], now: datetime) -> str:
    """
    Compute the effective appointment status on read.
    Requests ('requested') whose preferred_date is earlier than today in Asia/Dhaka
    are presented as 'expired' without needing a cron job.
    """
    raw_status = str(doc.get("status") or "")
    if raw_status == "requested":
        pref_date_str = doc.get("preferred_date")
        if isinstance(pref_date_str, str) and validate_date_format(pref_date_str):
            try:
                pref_date = date.fromisoformat(pref_date_str.strip())
                today_dhaka = (
                    now.replace(tzinfo=DHAKA_TZ)
                    if now.tzinfo is None
                    else now.astimezone(DHAKA_TZ)
                ).date()
                if pref_date < today_dhaka:
                    return "expired"
            except ValueError:
                pass
    return raw_status


def compute_age_from_dob(dob_val: Any, today: date) -> int | None:
    """Compute whole-year age from a date_of_birth value as of `today`."""
    if dob_val is None:
        return None

    dob_date: date | None = None
    if isinstance(dob_val, datetime):
        dob_date = dob_val.date()
    elif isinstance(dob_val, date):
        dob_date = dob_val
    elif isinstance(dob_val, str):
        cleaned = dob_val.strip()
        if len(cleaned) >= 10 and validate_date_format(cleaned[:10]):
            try:
                dob_date = date.fromisoformat(cleaned[:10])
            except ValueError:
                dob_date = None
        if dob_date is None:
            parsed = parse_datetime_dhaka(cleaned)
            if parsed is not None:
                dob_date = parsed.date()

    if dob_date is None:
        return None

    age = (
        today.year
        - dob_date.year
        - ((today.month, today.day) < (dob_date.month, dob_date.day))
    )
    return age if age >= 0 else None


def to_patient_appointment_view(
    doc: dict[str, Any],
    now: datetime,
    language: str | None = "en",
    summary_last_viewed_at: str | None = None,
) -> dict[str, Any]:
    """Serialize an appointment document for the owning patient."""
    raw_specialty = doc.get("specialty")
    specialty_id = (
        raw_specialty.strip()
        if isinstance(raw_specialty, str) and raw_specialty.strip()
        else None
    )
    specialty_name, _, _ = resolve_specialty_display(
        specialty_id=specialty_id,
        specialty_other=doc.get("specialty_other"),
        language=language,
    )
    return {
        "id": str(doc.get("id") or ""),
        "doctor_id": str(doc.get("doctor_id") or ""),
        "doctor_name": str(doc.get("doctor_name") or ""),
        "specialty": specialty_id,
        "specialty_name": specialty_name,
        "status": compute_effective_status(doc, now),
        "preferred_date": str(doc.get("preferred_date") or ""),
        "preferred_time": doc.get("preferred_time"),
        "scheduled_at": doc.get("scheduled_at"),
        "reason": str(doc.get("reason") or ""),
        "allow_summary": bool(doc.get("allow_summary", False)),
        "status_reason": doc.get("status_reason"),
        "cancelled_by": doc.get("cancelled_by"),
        "summary_last_viewed_at": summary_last_viewed_at,
        "created_at": str(doc.get("created_at") or ""),
        "updated_at": str(doc.get("updated_at") or ""),
    }


def to_doctor_appointment_view(
    doc: dict[str, Any],
    patient_doc: dict[str, Any] | None,
    now: datetime,
) -> dict[str, Any]:
    """
    Serialize an appointment document for the assigned doctor using an explicit allowlist.
    Never exposes patient email, phone, date_of_birth, health profile, readings,
    medicines, chats, or FCM tokens.
    """
    today_dhaka = (
        now.replace(tzinfo=DHAKA_TZ)
        if now.tzinfo is None
        else now.astimezone(DHAKA_TZ)
    ).date()

    p_doc = patient_doc if isinstance(patient_doc, dict) else {}
    patient_name = str(p_doc.get("name") or doc.get("patient_name") or "")
    patient_age = compute_age_from_dob(p_doc.get("date_of_birth"), today_dhaka)
    raw_gender = p_doc.get("gender")
    patient_gender = str(raw_gender) if isinstance(raw_gender, str) and raw_gender.strip() else None

    return {
        "id": str(doc.get("id") or ""),
        "patient_id": str(doc.get("patient_id") or ""),
        "patient_name": patient_name,
        "patient_age": patient_age,
        "patient_gender": patient_gender,
        "reason": str(doc.get("reason") or ""),
        "preferred_date": str(doc.get("preferred_date") or ""),
        "preferred_time": doc.get("preferred_time"),
        "scheduled_at": doc.get("scheduled_at"),
        "status": compute_effective_status(doc, now),
        "allow_summary": bool(doc.get("allow_summary", False)),
        "status_reason": doc.get("status_reason"),
        "cancelled_by": doc.get("cancelled_by"),
        "created_at": str(doc.get("created_at") or ""),
        "updated_at": str(doc.get("updated_at") or ""),
    }
