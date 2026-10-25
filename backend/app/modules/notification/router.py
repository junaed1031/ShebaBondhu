from typing import Any

from fastapi import APIRouter, Depends

from app.core.security import User, get_current_user
from app.modules.notification.repository import (
    FcmTokenRepository,
    get_fcm_token_repository,
)
from app.modules.notification.schemas import FCMTokenResponse, FCMTokenUpdate
from app.modules.notification.service import NotificationService

router = APIRouter(tags=["Notification"])


def get_notification_service(
    fcm_repo: FcmTokenRepository = Depends(get_fcm_token_repository),
) -> NotificationService:
    return NotificationService(fcm_repo=fcm_repo)


@router.put(
    "/notifications/fcm-token",
    response_model=FCMTokenResponse,
)
@router.put(
    "/notification/fcm-token",
    response_model=FCMTokenResponse,
    include_in_schema=False,
)
async def update_fcm_token(
    body: FCMTokenUpdate,
    current_user: User = Depends(get_current_user),
    notification_service: NotificationService = Depends(get_notification_service),
) -> dict[str, Any]:
    await notification_service.register_fcm_token(
        uid=current_user.uid,
        token=body.token,
        device_id=body.device_id,
        platform=body.platform,
    )
    return {"status": "ok"}
