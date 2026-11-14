import logging
from typing import Any

from fastapi import Depends

from app.modules.notification.channels.base import NotificationChannel
from app.modules.notification.channels.fcm import FCMChannel
from app.modules.notification.repository import (
    FcmTokenRepository,
    get_fcm_token_repository,
)
from app.modules.notification.schemas import NotificationMessage

logger = logging.getLogger(__name__)


class NotificationService:
    def __init__(
        self,
        channels: list[NotificationChannel] | None = None,
        fcm_repo: FcmTokenRepository | None = None,
    ) -> None:
        self.fcm_repo = (
            get_fcm_token_repository()
            if fcm_repo is None or hasattr(fcm_repo, "dependency")
            else fcm_repo
        )
        if channels is None:
            self.channels: list[NotificationChannel] = [FCMChannel(fcm_repo=self.fcm_repo)]
        else:
            self.channels = channels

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

    async def notify(self, recipient_id: str, message: NotificationMessage) -> bool:
        """
        Send notification across all configured channels.
        A failed push must never fail the main request: catch and log the error without sensitive data.
        """
        sent_any = False
        for channel in self.channels:
            try:
                sent = await channel.send(recipient_id, message)
                if sent:
                    sent_any = True
            except Exception as e:
                # Log without sensitive data (no health data, no tokens)
                logger.error(
                    "Channel %s failed for recipient %s: %s",
                    channel.__class__.__name__,
                    recipient_id,
                    type(e).__name__,
                )
        return sent_any


_notification_service: NotificationService | None = None


def get_notification_service(
    fcm_repo: FcmTokenRepository = Depends(get_fcm_token_repository),
) -> NotificationService:
    """Dependency provider for NotificationService."""
    global _notification_service
    if _notification_service is None:
        actual_repo = get_fcm_token_repository() if hasattr(fcm_repo, "dependency") else fcm_repo
        _notification_service = NotificationService(fcm_repo=actual_repo)
    return _notification_service


def set_notification_service(svc: NotificationService | None) -> None:
    """Override NotificationService (e.g. for testing)."""
    global _notification_service
    _notification_service = svc
