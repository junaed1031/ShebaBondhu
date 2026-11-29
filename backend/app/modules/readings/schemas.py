import math
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, field_validator


class ReadingCreate(BaseModel):
    """Request payload for recording a sugar or blood pressure reading."""

    type: str
    value: float | None = None
    unit: str | None = None
    systolic: int | None = None
    diastolic: int | None = None
    context: str | None = None
    measured_at: str | None = None
    notes: str | None = None

    model_config = ConfigDict(extra="ignore")

    @field_validator("value", mode="before")
    @classmethod
    def validate_numeric_value(cls, v: Any) -> Any:
        if v is None:
            return None
        if isinstance(v, bool):
            raise ValueError("Sugar value must be a number, not a boolean")
        if isinstance(v, (int, float)) and not math.isfinite(float(v)):
            raise ValueError("Sugar value must be a finite number")
        return v

    @field_validator("systolic", "diastolic", mode="before")
    @classmethod
    def validate_bp_integer(cls, v: Any) -> Any:
        if v is None:
            return None
        if isinstance(v, bool):
            raise ValueError("Blood pressure value must be an integer, not a boolean")
        if isinstance(v, float):
            if not math.isfinite(v) or not v.is_integer():
                raise ValueError("Blood pressure value must be a whole number")
            return int(v)
        return v


class ReadingResponse(BaseModel):
    """Serialized reading document returned by POST /readings and GET /readings."""

    id: str
    type: Literal["sugar", "bp"]
    value: float | None = None
    unit: str
    systolic: int | None = None
    diastolic: int | None = None
    context: str | None = None
    measured_at: str
    notes: str | None = None
    created_at: str

    model_config = ConfigDict(extra="ignore")


class DiastolicStats(BaseModel):
    """Summary statistics for diastolic blood pressure readings."""

    average: float
    min: float
    max: float

    model_config = ConfigDict(extra="ignore")


class ReadingTrendResponse(BaseModel):
    """Trend summary over the filtered reading window."""

    type: Literal["sugar", "bp"]
    unit: str | None = None
    count: int
    average: float | None = None
    min: float | None = None
    max: float | None = None
    diastolic: DiastolicStats | None = None
    direction: Literal["up", "down", "stable"] | None = None

    model_config = ConfigDict(extra="ignore")


class ReadingListResponse(BaseModel):
    """Response payload for GET /readings."""

    readings: list[ReadingResponse]
    trend: ReadingTrendResponse | None = None

    model_config = ConfigDict(extra="ignore")
