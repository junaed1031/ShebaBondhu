from typing import Any

from app.modules.notification.repository import (
    FcmTokenRepository,
    get_fcm_token_repository,
)


class NotificationService:
    def __init__(self, fcm_repo: FcmTokenRepository | None = None) -> None:
        self.fcm_repo = fcm_repo or get_fcm_token_repository()

    async def register_fcm_token(
        self,
        uid: str,
        token: str,
        device_id: str,
        platform: str,
    ) -> dict[str, Any]:
        return await self.fcm_repo.upsert_token(
            uid=uid,
            token=token,
            device_id=device_id,
            platform=platform,
        )
