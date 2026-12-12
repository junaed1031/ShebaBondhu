from datetime import date
import re
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.agents.medicine_reads import is_english, parse_times_list
from app.agents.safety_rules import convert_bangla_digits
from app.core.datetime_utils import validate_date_format, validate_time_format

MAX_PRESCRIPTION_ITEMS = 10
MAX_DOCTOR_NOTE_LENGTH = 500
MAX_MEDICINE_NAME_LENGTH = 200
MAX_DOSE_TEXT_LENGTH = 100
MAX_FREQUENCY_NOTE_LENGTH = 150
MAX_INSTRUCTIONS_LENGTH = 300
MAX_DURATION_DAYS = 365

VALID_PRESCRIPTION_STATUSES = frozenset({"sent", "confirmed", "declined"})

PRESCRIPTION_DISCLAIMER_EN = (
    "This is the medicine list shared by your doctor through ShebaBondhu. "
    "It is not an official prescription; keep your official prescription."
)
PRESCRIPTION_DISCLAIMER_BN = (
    "এটি সেবাবন্ধুর মাধ্যমে আপনার ডাক্তারের শেয়ার করা ওষুধের তালিকা। "
    "এটি কোনো অফিসিয়াল প্রেসক্রিপশন নয়; আপনার মূল প্রেসক্রিপশনটি সংরক্ষণ করুন।"
)

_FREQUENCY_PATTERNS: list[tuple[frozenset[str], list[str], str]] = [
    (
        frozenset(
            {
                "1+0+1",
                "1-0-1",
                "twice",
                "twice daily",
                "bd",
                "bid",
                "2 times",
                "2 times daily",
                "2 times a day",
                "দিনে ২ বার",
                "দিনে 2 বার",
                "সকাল ও রাত",
                "সকালে ও রাতে",
            }
        ),
        ["08:00", "20:00"],
        "twice",
    ),
    (
        frozenset(
            {
                "1+1+1",
                "1-1-1",
                "thrice",
                "thrice daily",
                "three times",
                "three times daily",
                "tds",
                "tid",
                "3 times",
                "3 times daily",
                "3 times a day",
                "দিনে ৩ বার",
                "দিনে 3 বার",
            }
        ),
        ["08:00", "14:00", "20:00"],
        "thrice",
    ),
    (
        frozenset(
            {
                "1+0+0",
                "1-0-0",
                "once",
                "once daily",
                "once a day",
                "od",
                "qd",
                "1 time",
                "1 time daily",
                "1 time a day",
                "দিনে ১ বার",
                "দিনে 1 বার",
            }
        ),
        ["08:00"],
        "once",
    ),
    (
        frozenset(
            {
                "0+0+1",
                "0-0-1",
                "at night",
                "night",
                "bedtime",
                "hs",
            }
        ),
        ["21:00"],
        "once",
    ),
    (
        frozenset({"0+1+0", "0-1-0"}),
        ["13:00"],
        "once",
    ),
    (
        frozenset({"1+1+0", "1-1-0"}),
        ["08:00", "13:00"],
        "twice",
    ),
    (
        frozenset({"0+1+1", "0-1-1"}),
        ["13:00", "20:00"],
        "twice",
    ),
    (
        frozenset(
            {
                "1+1+1+1",
                "1-1-1-1",
                "qid",
                "four times",
                "four times daily",
                "4 times",
                "4 times daily",
                "4 times a day",
                "দিনে ৪ বার",
                "দিনে 4 বার",
            }
        ),
        ["08:00", "12:00", "16:00", "20:00"],
        "custom",
    ),
]


def prescription_disclaimer(language: str | None = "en") -> str:
    """Return the fixed prescription disclaimer in English or Bangla."""
    return PRESCRIPTION_DISCLAIMER_EN if is_english(language) else PRESCRIPTION_DISCLAIMER_BN


def _derive_frequency(times: list[str]) -> str:
    count = len(times)
    if count == 1:
        return "once"
    if count == 2:
        return "twice"
    if count == 3:
        return "thrice"
    return "custom"


def resolve_schedule_from_item(
    times: list[str] | str | None,
    frequency_note: str | None = None,
) -> tuple[list[str], str, str | None]:
    """
    Resolve a prescription item's schedule (`times` list of HH:MM or frequency note)
    into (resolved_hhmm_times, MedicineCreate.frequency, optional_extra_instruction_note).
    """
    clean_freq_note = (
        frequency_note.strip()
        if isinstance(frequency_note, str) and frequency_note.strip()
        else None
    )

    if isinstance(times, list) and times:
        cleaned: list[str] = []
        seen: set[str] = set()
        for raw_t in times:
            t_str = str(raw_t).strip()
            if validate_time_format(t_str) and t_str not in seen:
                seen.add(t_str)
                cleaned.append(t_str)
        if cleaned:
            return cleaned, _derive_frequency(cleaned), clean_freq_note

    raw_note = (
        times.strip()
        if isinstance(times, str) and times.strip()
        else clean_freq_note
    )
    if not raw_note:
        return ["08:00"], "once", None

    normalized_note = re.sub(r"\s+", " ", convert_bangla_digits(raw_note).strip().lower())
    for aliases, mapped_times, mapped_freq in _FREQUENCY_PATTERNS:
        if normalized_note in aliases:
            return list(mapped_times), mapped_freq, raw_note

    parts = [
        p.strip()
        for p in re.split(r"\s*(?:,|and|ও)\s*", raw_note, flags=re.IGNORECASE)
        if p.strip()
    ]
    if parts:
        parsed_times, _, invalid = parse_times_list(parts)
        if parsed_times and not invalid:
            return parsed_times, _derive_frequency(parsed_times), clean_freq_note

    return ["08:00"], "custom", raw_note


class PrescriptionItemInput(BaseModel):
    """Single medicine item inside a doctor-shared text prescription."""

    medicine_name: str
    dose_text: str | None = None
    times: list[str] | str | None = None
    frequency_note: str | None = None
    instructions: str | None = None
    duration_days: int | None = None
    end_date: str | None = None

    model_config = ConfigDict(extra="ignore")

    @field_validator("medicine_name")
    @classmethod
    def validate_medicine_name(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("medicine_name is required")
        if len(cleaned) > MAX_MEDICINE_NAME_LENGTH:
            raise ValueError(
                f"medicine_name must be at most {MAX_MEDICINE_NAME_LENGTH} characters"
            )
        return cleaned

    @field_validator("dose_text", mode="before")
    @classmethod
    def validate_dose_text(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        if not cleaned:
            return None
        if len(cleaned) > MAX_DOSE_TEXT_LENGTH:
            raise ValueError(
                f"dose_text must be at most {MAX_DOSE_TEXT_LENGTH} characters"
            )
        return cleaned

    @field_validator("frequency_note", mode="before")
    @classmethod
    def validate_frequency_note(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        if not cleaned:
            return None
        if len(cleaned) > MAX_FREQUENCY_NOTE_LENGTH:
            raise ValueError(
                f"frequency_note must be at most {MAX_FREQUENCY_NOTE_LENGTH} characters"
            )
        return cleaned

    @field_validator("instructions", mode="before")
    @classmethod
    def validate_instructions(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        if not cleaned:
            return None
        if len(cleaned) > MAX_INSTRUCTIONS_LENGTH:
            raise ValueError(
                f"instructions must be at most {MAX_INSTRUCTIONS_LENGTH} characters"
            )
        return cleaned

    @field_validator("duration_days", mode="before")
    @classmethod
    def validate_duration_days(cls, v: Any) -> int | None:
        if v is None:
            return None
        if isinstance(v, bool) or not isinstance(v, int):
            raise ValueError("duration_days must be a positive integer")
        if v < 1 or v > MAX_DURATION_DAYS:
            raise ValueError(f"duration_days must be between 1 and {MAX_DURATION_DAYS}")
        return v

    @field_validator("end_date", mode="before")
    @classmethod
    def validate_end_date(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        if not cleaned:
            return None
        if not validate_date_format(cleaned):
            raise ValueError("end_date must be in YYYY-MM-DD format")
        try:
            date.fromisoformat(cleaned)
        except ValueError as exc:
            raise ValueError("end_date is not a valid calendar date") from exc
        return cleaned

    @model_validator(mode="after")
    def validate_schedule_and_duration(self) -> "PrescriptionItemInput":
        if self.duration_days is not None and self.end_date is not None:
            raise ValueError("Provide either duration_days or end_date, not both")

        if isinstance(self.times, list):
            if not self.times:
                raise ValueError("times list cannot be empty")
            cleaned_times: list[str] = []
            seen: set[str] = set()
            for raw_t in self.times:
                if not isinstance(raw_t, str):
                    raise ValueError("Each time in times must be an 'HH:MM' string")
                t_str = raw_t.strip()
                if not validate_time_format(t_str):
                    raise ValueError(
                        f"Invalid time format '{raw_t}'. Must be 24-hour 'HH:MM'."
                    )
                if t_str not in seen:
                    seen.add(t_str)
                    cleaned_times.append(t_str)
            self.times = cleaned_times
        elif isinstance(self.times, str):
            cleaned = self.times.strip()
            if not cleaned:
                raise ValueError("times frequency note cannot be blank")
            if len(cleaned) > MAX_FREQUENCY_NOTE_LENGTH:
                raise ValueError(
                    f"times frequency note must be at most {MAX_FREQUENCY_NOTE_LENGTH} characters"
                )
            self.times = cleaned
        elif self.times is None:
            if not self.frequency_note:
                raise ValueError("times or frequency_note is required")
            self.times = self.frequency_note

        return self


class PrescriptionCreateRequest(BaseModel):
    """Request payload for POST /appointments/{appointment_id}/prescriptions."""

    items: list[PrescriptionItemInput]
    doctor_note: str | None = None

    model_config = ConfigDict(extra="ignore")

    @field_validator("items")
    @classmethod
    def validate_items_count(
        cls, v: list[PrescriptionItemInput]
    ) -> list[PrescriptionItemInput]:
        if not v:
            raise ValueError("At least 1 prescription item is required")
        if len(v) > MAX_PRESCRIPTION_ITEMS:
            raise ValueError(
                f"At most {MAX_PRESCRIPTION_ITEMS} prescription items are allowed"
            )
        return v

    @field_validator("doctor_note", mode="before")
    @classmethod
    def validate_doctor_note(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        if not cleaned:
            return None
        if len(cleaned) > MAX_DOCTOR_NOTE_LENGTH:
            raise ValueError(
                f"doctor_note must be at most {MAX_DOCTOR_NOTE_LENGTH} characters"
            )
        return cleaned


class PrescriptionConfirmRequest(BaseModel):
    """Optional request payload for POST /prescriptions/{prescription_id}/confirm."""

    selected_item_ids: list[str] | None = None

    model_config = ConfigDict(extra="ignore")

    @field_validator("selected_item_ids")
    @classmethod
    def validate_selected_item_ids(cls, v: list[str] | None) -> list[str] | None:
        if v is None:
            return None
        if not v:
            raise ValueError("selected_item_ids cannot be empty when provided")
        cleaned: list[str] = []
        for item_id in v:
            if not isinstance(item_id, str) or not item_id.strip():
                raise ValueError("selected_item_ids must contain non-empty strings")
            cleaned.append(item_id.strip())
        return cleaned


class PrescriptionItemOut(BaseModel):
    id: str
    medicine_name: str
    dose_text: str | None = None
    times: list[str] | str
    frequency_note: str | None = None
    resolved_times: list[str] = Field(default_factory=list)
    instructions: str | None = None
    duration_days: int | None = None
    end_date: str | None = None

    model_config = ConfigDict(extra="ignore")


class InteractionNoteOut(BaseModel):
    item_id: str
    medicine_name: str
    active_medicine_name: str
    severity: Literal["info", "caution", "avoid"]
    note: str
    source: str = ""

    model_config = ConfigDict(extra="ignore")


class ConfirmAddedItemOut(BaseModel):
    item_id: str
    medicine_id: str
    medicine_name: str
    dose: str = ""
    frequency: str
    times: list[str]
    instructions: str | None = None
    start_date: str
    end_date: str | None = None
    medicine: dict[str, Any] = Field(default_factory=dict)

    model_config = ConfigDict(extra="ignore")


class ConfirmSkippedItemOut(BaseModel):
    item_id: str
    medicine_name: str
    status: Literal["skipped_duplicate"] = "skipped_duplicate"
    reason: str

    model_config = ConfigDict(extra="ignore")


class PrescriptionConfirmResponse(BaseModel):
    prescription_id: str
    status: Literal["confirmed"] = "confirmed"
    confirmed_at: str
    selected_item_ids: list[str] = Field(default_factory=list)
    added: list[ConfirmAddedItemOut] = Field(default_factory=list)
    skipped: list[ConfirmSkippedItemOut] = Field(default_factory=list)

    model_config = ConfigDict(extra="ignore")


class PrescriptionDeclineResponse(BaseModel):
    prescription_id: str
    status: Literal["declined"] = "declined"
    declined_at: str

    model_config = ConfigDict(extra="ignore")


class PrescriptionResponse(BaseModel):
    id: str
    appointment_id: str
    patient_id: str
    doctor_id: str
    doctor_name: str
    patient_name: str
    appointment_date: str
    items: list[PrescriptionItemOut] = Field(default_factory=list)
    doctor_note: str | None = None
    status: str
    selected_item_ids: list[str] | None = None
    confirm_result: PrescriptionConfirmResponse | None = None
    confirmed_at: str | None = None
    declined_at: str | None = None
    created_at: str
    updated_at: str
    interaction_notes: list[InteractionNoteOut] | None = None
    interaction_advice: str | None = None
    disclaimer: str

    model_config = ConfigDict(extra="ignore")


class PrescriptionListResponse(BaseModel):
    prescriptions: list[PrescriptionResponse] = Field(default_factory=list)
    next_cursor: str | None = None

    model_config = ConfigDict(extra="ignore")
