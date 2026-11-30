import math
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator


class ReadingLocationInput(BaseModel):
    """Optional GPS coordinates validated and preserved for emergency reading alerts."""

    lat: float = Field(..., description="Latitude between -90 and 90")
    lng: float = Field(..., description="Longitude between -180 and 180")

    model_config = ConfigDict(extra="forbid")

    @field_validator("lat", "lng", mode="before")
    @classmethod
    def validate_coordinate_type(cls, v: Any) -> Any:
        if isinstance(v, bool):
            raise ValueError("Coordinate must be a number, not a boolean")
        if isinstance(v, (int, float)) and not math.isfinite(float(v)):
            raise ValueError("Coordinate must be a finite number")
        return v

    @field_validator("lat")
    @classmethod
    def validate_lat_range(cls, v: float) -> float:
        if v < -90.0 or v > 90.0:
            raise ValueError("lat must be between -90 and 90")
        return v

    @field_validator("lng")
    @classmethod
    def validate_lng_range(cls, v: float) -> float:
        if v < -180.0 or v > 180.0:
            raise ValueError("lng must be between -180 and 180")
        return v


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
    location: ReadingLocationInput | None = None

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
    """Serialized reading document returned by GET /readings."""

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


class ReadingCreateResponse(ReadingResponse):
    """Response payload for POST /readings including triage and guardian alert flags."""

    severity: Literal["green", "yellow", "red"] = "green"
    show_emergency_actions: bool = False
    guardian_notified: bool = False
    has_guardians: bool = False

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
