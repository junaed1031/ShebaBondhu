import math
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

MAX_MESSAGE_LENGTH = 1000


class LocationInput(BaseModel):
    """Optional GPS coordinates validated and accepted for future triage use."""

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


class SendMessageRequest(BaseModel):
    """Request payload for POST /chat/messages."""

    message: str | None = Field(default=None, description="Patient chat message (max 1000 chars)")
    content: str | None = Field(default=None, description="Optional alias for message")
    session_id: str | None = Field(default=None, description="Existing chat session ID")
    location: LocationInput | None = Field(default=None, description="Optional GPS coordinates")

    model_config = ConfigDict(extra="ignore")

    @model_validator(mode="after")
    def validate_payload(self) -> "SendMessageRequest":
        raw = self.message if self.message is not None else self.content
        if raw is None or not isinstance(raw, str) or not raw.strip():
            raise ValueError("message is required and cannot be blank")
        if len(raw) > MAX_MESSAGE_LENGTH:
            raise ValueError(f"message must be at most {MAX_MESSAGE_LENGTH} characters")
        self.message = raw

        if self.session_id is not None:
            cleaned_sid = self.session_id.strip()
            if not cleaned_sid:
                raise ValueError("session_id cannot be blank")
            self.session_id = cleaned_sid
        return self


class UserMessageOut(BaseModel):
    id: str
    role: Literal["user"]
    content: str
    created_at: str

    model_config = ConfigDict(extra="ignore")


class AssistantMessageOut(BaseModel):
    id: str
    role: Literal["assistant"]
    content: str
    severity: Literal["green", "yellow", "red"] | None = None
    metadata: dict[str, Any] = Field(default_factory=dict)
    created_at: str

    model_config = ConfigDict(extra="ignore")


class PendingActionFieldOut(BaseModel):
    label: str
    value: str

    model_config = ConfigDict(extra="ignore")


class PendingActionCardOut(BaseModel):
    id: str
    title: str
    fields: list[PendingActionFieldOut] = Field(default_factory=list)
    warnings: list[str] = Field(default_factory=list)
    expires_at: str

    model_config = ConfigDict(extra="ignore")


class DoctorCardResultOut(BaseModel):
    """Compact verified doctor card returned in chat responses."""

    id: str
    name: str
    specialty: str | None = None
    specialty_id: str | None = None
    area: str | None = None
    city: str | None = None
    fee: str | None = None
    reason: str | None = None

    model_config = ConfigDict(extra="ignore")


class ChatActionOut(BaseModel):
    """Client-side action hint returned by read-only agent tools (e.g. open_summary_pdf)."""

    type: Literal["open_summary_pdf"]
    days: int = 14
    note: str | None = None

    model_config = ConfigDict(extra="ignore")


class SendMessageResponse(BaseModel):
    session_id: str
    user_message: UserMessageOut
    assistant_message: AssistantMessageOut
    severity: Literal["green", "yellow", "red"]
    reason_code: str
    agent: Literal["medicine", "doctor", "general", "triage"] = "general"
    suggested_action: Literal["open_medicine_tab"] | None = None
    show_emergency_actions: bool = False
    suggest_doctor: bool = False
    guardian_notified: bool = False
    has_guardians: bool = False
    pending_action: PendingActionCardOut | None = None
    doctor_results: list[DoctorCardResultOut] | None = None
    doctor_suggestions: list[DoctorCardResultOut] | None = None
    action: ChatActionOut | None = None

    model_config = ConfigDict(extra="ignore")


class ActionResultOut(BaseModel):
    message: str
    items: list[dict[str, Any]] = Field(default_factory=list)

    model_config = ConfigDict(extra="ignore")


class ConfirmActionResponse(BaseModel):
    action_id: str
    status: Literal["confirmed"]
    session_id: str
    result: ActionResultOut
    assistant_message: AssistantMessageOut
    severity: Literal["green", "yellow", "red"] = "green"
    show_emergency_actions: bool = False
    guardian_notified: bool = False
    has_guardians: bool = False

    model_config = ConfigDict(extra="ignore")


class CancelActionResponse(BaseModel):
    action_id: str
    status: Literal["cancelled"]
    session_id: str
    assistant_message: AssistantMessageOut

    model_config = ConfigDict(extra="ignore")


class ChatSessionItem(BaseModel):
    id: str
    title: str
    last_severity: str | None = None
    message_count: int
    created_at: str | None = None
    updated_at: str

    model_config = ConfigDict(extra="ignore")


class ChatSessionListResponse(BaseModel):
    sessions: list[ChatSessionItem]
    next_cursor: str | None = None

    model_config = ConfigDict(extra="ignore")


class ChatMessageItem(BaseModel):
    id: str
    role: Literal["user", "assistant"]
    content: str
    language: str | None = None
    severity: str | None = None
    metadata: dict[str, Any] = Field(default_factory=dict)
    created_at: str

    model_config = ConfigDict(extra="ignore")


class ChatMessageListResponse(BaseModel):
    session_id: str
    messages: list[ChatMessageItem]
    next_cursor: str | None = None

    model_config = ConfigDict(extra="ignore")
