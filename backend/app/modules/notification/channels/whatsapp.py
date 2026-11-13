from app.modules.notification.channels.base import NotificationChannel
from app.modules.notification.schemas import NotificationMessage


class WhatsAppChannel(NotificationChannel):
    """WhatsApp Business API. Phase 2 channel."""

    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        raise NotImplementedError("WhatsApp channel: needs Business account + card")

