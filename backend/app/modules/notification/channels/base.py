from abc import ABC, abstractmethod

from app.modules.notification.schemas import NotificationMessage


class NotificationChannel(ABC):
    """Abstract base class for notification channels."""

    @abstractmethod
    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        """
        Send a notification to recipient_id.
        Returns True if delivery succeeded on this channel, False otherwise.
        """
        pass

