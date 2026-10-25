from typing import Any

from app.core.firebase import get_firestore_client


class UserRepository:
    """Repository for user document CRUD in Firestore."""

    def __init__(self, db: Any = None) -> None:
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    async def get_by_uid(self, uid: str) -> dict[str, Any] | None:
        doc_ref = self.db.collection("users").document(uid)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["uid"] = doc.id
        return data

    async def create(self, user_data: dict[str, Any]) -> dict[str, Any]:
        uid = user_data["uid"]
        doc_ref = self.db.collection("users").document(uid)
        res = doc_ref.set(user_data)
        if hasattr(res, "__await__"):
            await res
        return user_data

    async def update(self, uid: str, update_data: dict[str, Any]) -> dict[str, Any] | None:
        doc_ref = self.db.collection("users").document(uid)
        res = doc_ref.update(update_data)
        if hasattr(res, "__await__"):
            await res
        return await self.get_by_uid(uid)


_user_repository: UserRepository | None = None


def get_user_repository() -> UserRepository:
    """Dependency provider for UserRepository."""
    global _user_repository
    if _user_repository is None:
        _user_repository = UserRepository()
    return _user_repository


def set_user_repository(repo: UserRepository | None) -> None:
    """Override UserRepository (e.g. for testing)."""
    global _user_repository
    _user_repository = repo
