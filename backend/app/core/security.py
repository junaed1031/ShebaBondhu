import logging
from typing import Any, Callable

from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
import firebase_admin
from firebase_admin import auth as firebase_auth

from app.core.errors import AuthenticationError, AuthorizationError, NotRegisteredError
from app.core.firebase import get_firestore_client, initialize_firebase

logger = logging.getLogger(__name__)


class User:
    """Lightweight representation of an authenticated application user."""

    def __init__(self, **kwargs: Any) -> None:
        self.__dict__.update(kwargs)
        self.uid: str = kwargs.get("uid", "")
        self.email: str | None = kwargs.get("email")
        self.role: str | None = kwargs.get("role")
        self.name: str | None = kwargs.get("name")

    def __repr__(self) -> str:
        return f"<User uid={self.uid} role={self.role}>"


from app.modules.auth.repository import (
    UserRepository,
    get_user_repository,
    set_user_repository,
)

bearer_scheme = HTTPBearer(auto_error=False)


async def get_firebase_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
) -> dict[str, Any]:
    """
    Verifies Firebase ID token only. Returns decoded token.
    Used by /auth/register and endpoints where no user doc may exist yet.
    """
    if credentials is None or not credentials.credentials:
        raise AuthenticationError(
            message="Authorization credentials are required",
            error_code="AUTH_REQUIRED",
        )

    token = credentials.credentials.strip()
    if not token:
        raise AuthenticationError(
            message="Token is missing from Authorization header",
            error_code="AUTH_REQUIRED",
        )

    try:
        if not firebase_admin._apps:
            initialize_firebase()
        decoded = firebase_auth.verify_id_token(token, clock_skew_seconds=10)
        return decoded
    except Exception as e:
        logger.warning("Firebase ID token verification failed: %s", e)
        raise AuthenticationError(
            message=f"Invalid or expired token: {e}",
            error_code="AUTH_ERROR",
        )


async def get_current_user(
    decoded: dict[str, Any] = Depends(get_firebase_user),
    user_repo: UserRepository = Depends(get_user_repository),
) -> User:
    """
    Verifies token AND loads user doc. Returns full user object.
    Used by all endpoints that require an existing user.
    If the user doc does not exist, raises 404 NOT_REGISTERED (not 401).
    """
    uid = decoded.get("uid")
    if not uid:
        raise AuthenticationError(
            message="Token does not contain a valid user ID",
            error_code="AUTH_ERROR",
        )

    user_doc = await user_repo.get_by_uid(uid)
    if not user_doc:
        raise NotRegisteredError(
            message="User is not registered",
            error_code="NOT_REGISTERED",
        )

    if isinstance(user_doc, User):
        return user_doc
    return User(**user_doc)


def require_role(*allowed_roles: str) -> Callable[..., Any]:
    """Dependency factory checking that current user has one of the allowed roles."""

    async def role_checker(user: User = Depends(get_current_user)) -> User:
        if user.role not in allowed_roles:
            raise AuthorizationError(
                message=f"Forbidden: role '{user.role}' cannot access this resource",
                error_code="FORBIDDEN",
            )
        return user

    return role_checker
