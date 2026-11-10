import logging
from typing import Any

import firebase_admin
from firebase_admin import messaging
from firebase_admin.exceptions import FirebaseError, InvalidArgumentError, NotFoundError

from app.modules.notification.channels.base import NotificationChannel
from app.modules.notification.repository import (
    FcmTokenRepository,
    get_fcm_token_repository,
)
from app.modules.notification.schemas import NotificationMessage

logger = logging.getLogger(__name__)


class FCMChannel(NotificationChannel):
    """Push notification via Firebase Cloud Messaging."""

    def __init__(self, fcm_repo: FcmTokenRepository | None = None) -> None:
        self.fcm_repo = fcm_repo or get_fcm_token_repository()

    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        """
        Send FCM push to all registered tokens for recipient_id.
        Removes invalid or unregistered tokens from Firestore.
        Never raises: catches all errors and logs without sensitive data.
        """
        try:
            token_doc = await self.fcm_repo.get_by_uid(recipient_id)
        except Exception as exc:
            logger.warning("Failed to fetch FCM tokens for recipient %s: %s", recipient_id, type(exc).__name__)
            return False

        if not token_doc:
            logger.info("No FCM tokens registered for recipient %s", recipient_id)
            return False

        tokens_list = token_doc.get("tokens", [])
        if not tokens_list:
            logger.info("Empty FCM tokens list for recipient %s", recipient_id)
            return False

        # Prepare string data dictionary (all FCM data values must be strings)
        payload_data: dict[str, str] = {
            "type": str(message.type),
        }
        if message.link_id:
            payload_data["link_id"] = str(message.link_id)
        for k, v in message.data.items():
            if v is not None:
                payload_data[str(k)] = str(v)

        sent_any = False
        for token_entry in list(tokens_list):
            token_str = token_entry.get("token")
            if not token_str:
                continue

            try:
                fcm_msg = messaging.Message(
                    notification=messaging.Notification(
                        title=message.title,
                        body=message.body,
                    ),
                    data=payload_data,
                    token=token_str,
                )
                messaging.send(fcm_msg)
                sent_any = True
            except Exception as exc:
                if self._is_invalid_or_unregistered(exc):
                    logger.warning(
                        "FCM token invalid or unregistered for recipient %s, removing token: %s",
                        recipient_id,
                        type(exc).__name__,
                    )
                    try:
                        await self.fcm_repo.remove_token(recipient_id, token_str)
                    except Exception as rm_exc:
                        logger.error(
                            "Failed to remove invalid FCM token for %s: %s",
                            recipient_id,
                            type(rm_exc).__name__,
                        )
                else:
                    logger.warning(
                        "FCM send failed for token of recipient %s: %s",
                        recipient_id,
                        type(exc).__name__,
                    )

        return sent_any

    def _is_invalid_or_unregistered(self, exc: Exception) -> bool:
        """Determine if an FCM exception indicates an invalid or unregistered token."""
        if hasattr(messaging, "UnregisteredError") and isinstance(exc, messaging.UnregisteredError):
            return True
        if hasattr(messaging, "SenderIdMismatchError") and isinstance(exc, messaging.SenderIdMismatchError):
            return True
        if isinstance(exc, (NotFoundError, InvalidArgumentError)):
            return True

        err_str = str(exc).lower()
        unregistered_keywords = [
            "unregistered",
            "registration-token-not-registered",
            "invalid-argument",
            "invalid registration token",
            "invalid_argument",
            "not_found",
            "not registered",
            "bad_registration",
        ]
        return any(keyword in err_str for keyword in unregistered_keywords)

