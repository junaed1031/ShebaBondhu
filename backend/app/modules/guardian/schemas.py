from typing import Any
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


class MyPatientsResponse(BaseModel):
    patients: list[GuardianLinkItem]

    model_config = ConfigDict(extra="forbid")


class RevokeResponse(BaseModel):
    id: str
    status: str = "revoked"

    model_config = ConfigDict(extra="ignore")

