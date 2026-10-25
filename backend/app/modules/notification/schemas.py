from pydantic import BaseModel, Field


class FCMTokenUpdate(BaseModel):
    token: str = Field(..., min_length=1, description="FCM device push token")
    device_id: str = Field(..., min_length=1, description="Unique device identifier")
    platform: str = Field(default="android", description="Device platform (e.g. android, ios)")


class FCMTokenResponse(BaseModel):
    status: str = Field(default="ok", description="Operation status")
