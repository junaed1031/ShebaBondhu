from typing import Any
from pydantic import BaseModel, Field


class FCMTokenUpdate(BaseModel):
    token: str = Field(..., min_length=1, description="FCM device push token")
    device_id: str = Field(..., min_length=1, description="Unique device identifier")
    platform: str = Field(default="android", description="Device platform (e.g. android, ios)")


class FCMTokenResponse(BaseModel):
    status: str = Field(default="ok", description="Operation status")


class NotificationMessage(BaseModel):
    title: str = Field(..., min_length=1, description="Notification title")
    body: str = Field(..., min_length=1, description="Notification body")
    type: str = Field(..., min_length=1, description="Notification type e.g. guardian_request")
    link_id: str | None = Field(default=None, description="Guardian link ID if applicable")
    data: dict[str, Any] = Field(default_factory=dict, description="Additional metadata payload")
