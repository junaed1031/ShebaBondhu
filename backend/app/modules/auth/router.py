from typing import Any

from fastapi import APIRouter, Depends, status

from app.core.security import get_firebase_user
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.auth.schemas import RegisterRequest, RegisterResponse
from app.modules.auth.service import AuthService

router = APIRouter(prefix="/auth", tags=["Auth"])


def get_auth_service(
    user_repo: UserRepository = Depends(get_user_repository),
) -> AuthService:
    return AuthService(user_repo=user_repo)


@router.post(
    "/register",
    status_code=status.HTTP_201_CREATED,
    response_model=RegisterResponse,
    response_model_exclude_none=True,
)
async def register(
    body: RegisterRequest,
    firebase_user: dict[str, Any] = Depends(get_firebase_user),
    auth_service: AuthService = Depends(get_auth_service),
) -> dict[str, Any]:
    uid = firebase_user.get("uid", "")
    email = firebase_user.get("email", "")
    user_doc = await auth_service.register_user(uid=uid, email=email, data=body)
    return user_doc
