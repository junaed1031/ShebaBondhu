from datetime import datetime, timezone
from typing import Any

from app.core.firebase import get_firestore_client


def to_iso_utc(dt: datetime) -> str:
    """Format datetime as ISO 8601 UTC string (e.g. 2026-10-22T10:00:00Z)."""
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class FcmTokenRepository:
    """Repository for FCM tokens stored in fcm_tokens/{uid}."""

    def __init__(self, db: Any = None) -> None:
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    async def get_by_uid(self, uid: str) -> dict[str, Any] | None:
        doc_ref = self.db.collection("fcm_tokens").document(uid)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["user_id"] = doc.id
        return data

    async def upsert_token(
        self,
        uid: str,
        token: str,
        device_id: str,
        platform: str,
    ) -> dict[str, Any]:
        now = to_iso_utc(datetime.now(timezone.utc))
        doc_ref = self.db.collection("fcm_tokens").document(uid)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc

        new_entry = {
            "token": token,
            "device_id": device_id,
            "platform": platform,
            "updated_at": now,
        }

        if doc.exists:
            data = doc.to_dict() or {}
            tokens = list(data.get("tokens", []))
            updated = False
            for i, item in enumerate(tokens):
                if item.get("device_id") == device_id:
                    tokens[i] = new_entry
                    updated = True
                    break
            if not updated:
                tokens.append(new_entry)

            doc_data = {
                "user_id": uid,
                "tokens": tokens,
                "updated_at": now,
            }
            res = doc_ref.set(doc_data)
            if hasattr(res, "__await__"):
                await res
            return doc_data
        else:
            doc_data = {
                "user_id": uid,
                "tokens": [new_entry],
                "updated_at": now,
            }
            res = doc_ref.set(doc_data)
            if hasattr(res, "__await__"):
                await res
            return doc_data

    async def remove_token(self, uid: str, token: str) -> None:
        """Remove a specific device token for a user from fcm_tokens."""
        doc_ref = self.db.collection("fcm_tokens").document(uid)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return
        data = doc.to_dict() or {}
        tokens = list(data.get("tokens", []))
        remaining = [t for t in tokens if t.get("token") != token]
        now = to_iso_utc(datetime.now(timezone.utc))
        res = doc_ref.set({"user_id": uid, "tokens": remaining, "updated_at": now})
        if hasattr(res, "__await__"):
            await res


_fcm_token_repository: FcmTokenRepository | None = None


def get_fcm_token_repository() -> FcmTokenRepository:
    """Dependency provider for FcmTokenRepository."""
    global _fcm_token_repository
    if _fcm_token_repository is None:
        _fcm_token_repository = FcmTokenRepository()
    return _fcm_token_repository


def set_fcm_token_repository(repo: FcmTokenRepository | None) -> None:
    """Override FcmTokenRepository (e.g. for testing)."""
    global _fcm_token_repository
    _fcm_token_repository = repo
