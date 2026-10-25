from datetime import datetime, timezone
from typing import Any

from app.core.errors import NotRegisteredError
from app.modules.auth.repository import UserRepository, get_user_repository


def to_iso_utc(dt: datetime) -> str:
    """Format datetime as ISO 8601 UTC string (e.g. 2026-10-22T10:00:00Z)."""
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class ProfileService:
    def __init__(self, user_repo: UserRepository | None = None) -> None:
        self.user_repo = user_repo or get_user_repository()

    async def get_profile(self, uid: str) -> dict[str, Any]:
        user_doc = await self.user_repo.get_by_uid(uid)
        if not user_doc:
            raise NotRegisteredError(
                message="User is not registered",
                error_code="NOT_REGISTERED",
            )
        return user_doc

    async def record_consent(
        self, uid: str, consent_given: bool
    ) -> dict[str, Any]:
        user_doc = await self.user_repo.get_by_uid(uid)
        if not user_doc:
            raise NotRegisteredError(
                message="User is not registered",
                error_code="NOT_REGISTERED",
            )

        now = datetime.now(timezone.utc)
        consent_given_at = to_iso_utc(now) if consent_given else None
        update_data = {
            "consent_given": consent_given,
            "consent_given_at": consent_given_at,
            "updated_at": to_iso_utc(now),
        }
        await self.user_repo.update(uid, update_data)
        return {
            "consent_given": consent_given,
            "consent_given_at": consent_given_at,
        }
