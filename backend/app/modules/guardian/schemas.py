from typing import Literal
from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator


class InviteCodeResponse(BaseModel):
    code: str = Field(..., description="Random 8-character invite code")
    expires_at: str = Field(..., description="ISO 8601 expiry timestamp (48 hours)")

    model_config = ConfigDict(extra="ignore")


class ConnectRequest(BaseModel):
    invite_code: str | None = Field(default=None, description="8-character invite code")
    code: str | None = Field(default=None, description="Alias for invite_code")

    model_config = ConfigDict(extra="ignore")

    @model_validator(mode="after")
    def validate_code(self) -> "ConnectRequest":
        raw = self.invite_code or self.code
        if not raw or not str(raw).strip():
            raise ValueError("invite_code is required")
        cleaned = str(raw).strip().upper()
        self.invite_code = cleaned
        self.code = cleaned
        return self


class GuardianLinkResponse(BaseModel):
    id: str
    guardian_id: str
    patient_id: str
    guardian_name: str
    patient_name: str
    status: str
    requested_at: str
    created_at: str
    accepted_at: str | None = None
    revoked_at: str | None = None
    declined_at: str | None = None

    model_config = ConfigDict(extra="ignore")


class LinkActionRequest(BaseModel):
    action: str = Field(..., description="Action to perform: 'accept' or 'decline'")

    model_config = ConfigDict(extra="ignore")

    @field_validator("action")
    @classmethod
    def validate_action(cls, v: str) -> str:
        s = v.strip().lower()
        if s not in {"accept", "decline"}:
            raise ValueError("action must be either 'accept' or 'decline'")
        return s


class GuardianLinkItem(BaseModel):
    id: str
    name: str
    status: str
    created_at: str

    model_config = ConfigDict(extra="forbid")


class MyGuardiansResponse(BaseModel):
    guardians: list[GuardianLinkItem]

    model_config = ConfigDict(extra="forbid")


class MyPatientItem(BaseModel):
    id: str
    patient_id: str
    name: str
    status: str
    created_at: str
    today_status: Literal["green", "yellow", "red"] | None = None

    model_config = ConfigDict(extra="forbid")


class MyPatientsResponse(BaseModel):
    patients: list[MyPatientItem]

    model_config = ConfigDict(extra="forbid")


class GuardianDoseItem(BaseModel):
    medicine_name: str
    dose: str
    scheduled_time: str
    status: Literal["pending", "taken", "missed", "skipped"]
    taken_at: str | None = None
    recorded_at: str | None = None
    is_late: bool = False
    taken_late: bool = False
    recorded_after_alert: bool = False

    model_config = ConfigDict(extra="forbid")


class GuardianLatestSugar(BaseModel):
    value: float
    unit: str
    context: str | None = None
    measured_at: str

    model_config = ConfigDict(extra="forbid")


class GuardianLatestBp(BaseModel):
    systolic: int
    diastolic: int
    measured_at: str

    model_config = ConfigDict(extra="forbid")


class GuardianTodayStatus(BaseModel):
    adherence_status: Literal["green", "yellow", "red"]
    adherence_pct: int | None = None
    total_doses: int
    taken_doses: int
    missed_doses: int
    pending_doses: int
    doses: list[GuardianDoseItem]
    latest_sugar: GuardianLatestSugar | None = None
    latest_bp: GuardianLatestBp | None = None
    has_emergency: bool = False

    model_config = ConfigDict(extra="forbid")


class GuardianDayAdherence(BaseModel):
    date: str
    adherence_pct: int | None = None
    status: Literal["green", "yellow", "red"]

    model_config = ConfigDict(extra="forbid")


class GuardianPatientStatusResponse(BaseModel):
    patient_name: str
    today: GuardianTodayStatus
    weekly_adherence: list[GuardianDayAdherence]
    whatsapp_call_url: str | None = None

    model_config = ConfigDict(extra="forbid")


class GuardianReadingItem(BaseModel):
    id: str
    type: Literal["sugar", "bp"]
    value: float | None = None
    unit: str
    systolic: int | None = None
    diastolic: int | None = None
    context: str | None = None
    measured_at: str

    model_config = ConfigDict(extra="forbid")


class GuardianDiastolicStats(BaseModel):
    average: float
    min: float
    max: float

    model_config = ConfigDict(extra="forbid")


class GuardianReadingTrend(BaseModel):
    type: Literal["sugar", "bp"]
    unit: str | None = None
    count: int
    average: float | None = None
    min: float | None = None
    max: float | None = None
    diastolic: GuardianDiastolicStats | None = None
    direction: Literal["up", "down", "stable"] | None = None

    model_config = ConfigDict(extra="forbid")


class GuardianReadingsResponse(BaseModel):
    readings: list[GuardianReadingItem]
    trend: GuardianReadingTrend | None = None

    model_config = ConfigDict(extra="forbid")


class GuardianMissedDoseItem(BaseModel):
    medicine_name: str
    scheduled_time: str

    model_config = ConfigDict(extra="forbid")


class GuardianAlertLocation(BaseModel):
    lat: float
    lng: float

    model_config = ConfigDict(extra="forbid")


class GuardianAlertLatestReading(BaseModel):
    value: float | str
    unit: str
    measured_at: str

    model_config = ConfigDict(extra="forbid")


class GuardianAlertItem(BaseModel):
    id: str
    type: str
    created_at: str
    text: str
    patient_name: str
    missed_doses: list[GuardianMissedDoseItem] | None = None

    model_config = ConfigDict(extra="forbid")


class GuardianEmergencyAlertItem(GuardianAlertItem):
    type: Literal["emergency"] = "emergency"
    location: GuardianAlertLocation | None = None
    latest_reading: GuardianAlertLatestReading | None = None

    model_config = ConfigDict(extra="forbid")


class GuardianAlertsResponse(BaseModel):
    alerts: list[GuardianEmergencyAlertItem | GuardianAlertItem]
    next_cursor: str | None = None

    model_config = ConfigDict(extra="forbid")


class RevokeResponse(BaseModel):
    id: str
    status: str = "revoked"

    model_config = ConfigDict(extra="ignore")

