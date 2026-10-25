from datetime import date, datetime, timezone
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator


class RegisterRequest(BaseModel):
    name: str = Field(..., min_length=1, description="User full display name")
    date_of_birth: date = Field(..., description="Date of birth in YYYY-MM-DD format (must be in the past)")
    gender: Literal["male", "female", "other"] = Field(..., description="User gender")
    role: Literal["patient", "guardian", "doctor"] = Field(..., description="User role (admin rejected)")
    language: Literal["bn", "en"] = Field(default="bn", description="Preferred language")
    phone: str | None = Field(default=None, description="Phone number")

    @field_validator("name")
    @classmethod
    def validate_name_not_blank(cls, v: str) -> str:
        stripped = v.strip()
        if not stripped:
            raise ValueError("name cannot be blank")
        return stripped

    @field_validator("date_of_birth")
    @classmethod
    def validate_dob_in_past(cls, v: date) -> date:
        today = datetime.now(timezone.utc).date()
        if v >= today:
            raise ValueError("date_of_birth must be in the past")
        return v


class RegisterResponse(BaseModel):
    uid: str
    name: str
    role: str
    language: str
    created_at: datetime | str
    verification_status: str | None = None

    model_config = ConfigDict(extra="ignore")
