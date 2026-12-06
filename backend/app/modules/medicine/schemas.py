from typing import Any
from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.core.datetime_utils import (
    today_dhaka_str,
    validate_date_format,
    validate_time_format,
)


class MedicineCreate(BaseModel):
    name: str = Field(..., min_length=1, description="Medicine name")
    dose: str = Field(
        default="",
        description="Dosage (e.g. 500mg); may be empty if not specified",
    )
    frequency: str = Field(..., min_length=1, description="Frequency (e.g. once, twice, thrice, custom)")
    times: list[str] = Field(..., min_length=1, description="Scheduled times in HH:MM format")
    instructions: str | None = Field(default=None, description="e.g. After meals")
    prescribed_by: str | None = Field(default=None, description="Doctor name or 'self'")
    start_date: str | None = Field(default=None, description="Start date YYYY-MM-DD")
    end_date: str | None = Field(default=None, description="End date YYYY-MM-DD")

    model_config = ConfigDict(extra="ignore")

    @field_validator("name", "frequency")
    @classmethod
    def validate_non_empty(cls, v: str) -> str:
        s = v.strip()
        if not s:
            raise ValueError("Field cannot be empty or blank")
        return s

    @field_validator("dose", mode="before")
    @classmethod
    def normalize_dose(cls, v: Any) -> str:
        if v is None:
            return ""
        if isinstance(v, str):
            return v.strip()
        return str(v).strip()

    @field_validator("times")
    @classmethod
    def validate_times(cls, v: list[str]) -> list[str]:
        if not v:
            raise ValueError("At least one scheduled time is required")
        cleaned: list[str] = []
        for t in v:
            t_str = t.strip()
            if not validate_time_format(t_str):
                raise ValueError(f"Invalid time format: '{t}'. Must be HH:MM in 24-hour format.")
            cleaned.append(t_str)
        # Deduplicate while preserving order
        seen = set()
        deduped = []
        for t in cleaned:
            if t not in seen:
                seen.add(t)
                deduped.append(t)
        return deduped

    @field_validator("start_date")
    @classmethod
    def validate_start_date(cls, v: str | None) -> str | None:
        if v is None:
            return None
        s = v.strip()
        if not validate_date_format(s):
            raise ValueError(f"Invalid start_date: '{v}'. Must be YYYY-MM-DD.")
        return s

    @field_validator("end_date")
    @classmethod
    def validate_end_date(cls, v: str | None) -> str | None:
        if v is None:
            return None
        s = v.strip()
        if not validate_date_format(s):
            raise ValueError(f"Invalid end_date: '{v}'. Must be YYYY-MM-DD.")
        return s


class MedicineUpdate(BaseModel):
    name: str | None = None
    dose: str | None = None
    frequency: str | None = None
    times: list[str] | None = None
    instructions: str | None = None
    prescribed_by: str | None = None
    start_date: str | None = None
    end_date: str | None = None
    is_active: bool | None = None

    model_config = ConfigDict(extra="ignore")

    @field_validator("name", "dose", "frequency")
    @classmethod
    def validate_optional_non_empty(cls, v: str | None) -> str | None:
        if v is None:
            return None
        s = v.strip()
        if not s:
            raise ValueError("Field cannot be blank")
        return s

    @field_validator("times")
    @classmethod
    def validate_optional_times(cls, v: list[str] | None) -> list[str] | None:
        if v is None:
            return None
        if not v:
            raise ValueError("Times list cannot be empty when provided")
        cleaned: list[str] = []
        for t in v:
            t_str = t.strip()
            if not validate_time_format(t_str):
                raise ValueError(f"Invalid time format: '{t}'. Must be HH:MM in 24-hour format.")
            cleaned.append(t_str)
        seen = set()
        deduped = []
        for t in cleaned:
            if t not in seen:
                seen.add(t)
                deduped.append(t)
        return deduped

    @field_validator("start_date")
    @classmethod
    def validate_optional_start_date(cls, v: str | None) -> str | None:
        if v is None:
            return None
        s = v.strip()
        if not validate_date_format(s):
            raise ValueError(f"Invalid start_date: '{v}'. Must be YYYY-MM-DD.")
        return s

    @field_validator("end_date")
    @classmethod
    def validate_optional_end_date(cls, v: str | None) -> str | None:
        if v is None:
            return None
        s = v.strip()
        if not validate_date_format(s):
            raise ValueError(f"Invalid end_date: '{v}'. Must be YYYY-MM-DD.")
        return s


class MedicineResponse(BaseModel):
    id: str
    name: str
    dose: str = ""
    frequency: str
    times: list[str]
    instructions: str | None = None
    prescribed_by: str | None = None
    start_date: str
    end_date: str | None = None
    is_active: bool
    created_at: str
    updated_at: str

    model_config = ConfigDict(extra="ignore")


class MedicineListResponse(BaseModel):
    medicines: list[MedicineResponse]


class DoseLogResponse(BaseModel):
    id: str
    medicine_id: str
    medicine_name: str
    scheduled_time: str
    status: str
    available_from: str
    can_undo: bool = False
    taken_at: str | None = None
    recorded_at: str | None = None
    is_late: bool = False
    taken_late: bool = False
    recorded_after_alert: bool = False
    scheduled_date: str | None = None
    scheduled_at: str | None = None

    model_config = ConfigDict(extra="ignore")


class DoseSummaryResponse(BaseModel):
    total: int
    taken: int
    missed: int
    pending: int
    due: int
    late_count: int = 0
    adherence_pct: int | None = None
    adherence_status: str

    model_config = ConfigDict(extra="ignore")


class TodayDosesResponse(BaseModel):
    date: str
    doses: list[DoseLogResponse]
    summary: DoseSummaryResponse

    model_config = ConfigDict(extra="ignore")


class RecordDoseRequest(BaseModel):
    dose_log_id: str = Field(..., min_length=1, description="Deterministic dose ID")
    taken_at: str | None = Field(default=None, description="Optional ISO timestamp when dose was taken")

    model_config = ConfigDict(extra="ignore")


class RecordDoseResponse(BaseModel):
    id: str
    status: str
    taken_at: str | None = None
    recorded_at: str | None = None
    is_late: bool = False
    taken_late: bool = False
    recorded_after_alert: bool = False
    can_undo: bool = False

    model_config = ConfigDict(extra="ignore")


class UndoDoseResponse(BaseModel):
    id: str
    status: str
    taken_at: str | None = None
    recorded_at: str | None = None
    is_late: bool = False
    taken_late: bool = False
    recorded_after_alert: bool = False
    can_undo: bool = False
    undo_count: int = 0

    model_config = ConfigDict(extra="ignore")


class DayAdherence(BaseModel):
    date: str
    adherence_pct: int | None = None
    status: str

    model_config = ConfigDict(extra="ignore")


class WeeklyAdherenceResponse(BaseModel):
    days: list[DayAdherence]
    average_pct: float | None = None

    model_config = ConfigDict(extra="ignore")
