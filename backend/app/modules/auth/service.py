from datetime import datetime, timezone
from typing import Any

from app.core.errors import AlreadyRegisteredError
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.auth.schemas import RegisterRequest


def to_iso_utc(dt: datetime) -> str:
    """Format datetime as ISO 8601 UTC string (e.g. 2026-10-22T10:00:00Z)."""
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class AuthService:
    def __init__(self, user_repo: UserRepository | None = None) -> None:
        self.user_repo = user_repo or get_user_repository()

    async def register_user(
        self,
        uid: str,
        email: str,
        data: RegisterRequest,
    ) -> dict[str, Any]:
        existing = await self.user_repo.get_by_uid(uid)
        if existing is not None:
            raise AlreadyRegisteredError(
                message="User document already exists",
                error_code="ALREADY_REGISTERED",
            )

        now = datetime.now(timezone.utc)
        dob_dt = datetime(
            data.date_of_birth.year,
            data.date_of_birth.month,
            data.date_of_birth.day,
            0,
            0,
            0,
            tzinfo=timezone.utc,
        )

        user_doc: dict[str, Any] = {
            "uid": uid,
            "email": email,
            "name": data.name,
            "name_lower": data.name.strip().lower(),
            "date_of_birth": to_iso_utc(dob_dt),
            "gender": data.gender,
            "role": data.role,
            "language": data.language,
            "phone": data.phone,
            "consent_given": False,
            "consent_given_at": None,
            "created_at": to_iso_utc(now),
            "updated_at": to_iso_utc(now),
            "is_active": True,
        }

        if data.role == "doctor":
            user_doc["verification_status"] = "pending"

        await self.user_repo.create(user_doc)
        return user_doc


def get_auth_service(
    user_repo: UserRepository = None,  # type: ignore[assignment]
) -> AuthService:
    if user_repo is None:
        user_repo = get_user_repository()
    return AuthService(user_repo=user_repo)
