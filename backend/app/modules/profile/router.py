from typing import Any

from fastapi import APIRouter, Body, Depends

from app.core.security import User, get_current_user, get_firebase_user, require_role
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.profile.schemas import (
    ConsentRequest,
    ConsentResponse,
    UserProfileResponse,
)
from app.modules.profile.service import ProfileService

router = APIRouter(tags=["Profile"])


def get_profile_service(
    user_repo: UserRepository = Depends(get_user_repository),
) -> ProfileService:
    return ProfileService(user_repo=user_repo)


@router.get(
    "/me",
    response_model=UserProfileResponse,
    response_model_exclude_none=True,
)
async def get_my_profile(
    firebase_user: dict[str, Any] = Depends(get_firebase_user),
    profile_service: ProfileService = Depends(get_profile_service),
) -> dict[str, Any]:
    uid = firebase_user.get("uid", "")
    return await profile_service.get_profile(uid)


@router.patch(
    "/me",
    response_model=UserProfileResponse,
    response_model_exclude_none=True,
)
async def update_my_profile(
    body: dict[str, Any] = Body(...),
    current_user: User = Depends(require_role("patient", "guardian", "doctor")),
    profile_service: ProfileService = Depends(get_profile_service),
) -> dict[str, Any]:
    return await profile_service.update_profile(
        uid=current_user.uid,
        role=current_user.role or "",
        payload=body,
    )


@router.post(
    "/me/consent",
    response_model=ConsentResponse,
)
async def give_consent(
    body: ConsentRequest,
    current_user: User = Depends(get_current_user),
    profile_service: ProfileService = Depends(get_profile_service),
) -> dict[str, Any]:
    return await profile_service.record_consent(
        uid=current_user.uid,
        consent_given=body.consent_given,
    )

