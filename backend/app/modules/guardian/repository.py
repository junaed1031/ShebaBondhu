from datetime import datetime, timedelta, timezone
import logging
from typing import Any

from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.errors import ValidationError
from app.core.firebase import get_firestore_client

logger = logging.getLogger(__name__)


def parse_iso_ts(s: str) -> datetime | None:
    try:
        dt = datetime.fromisoformat(s.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            return dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except Exception:
        return None


class GuardianRepository:
    """Repository for invite codes, guardian links, and connect rate limits."""

    def __init__(self, db: Any = None) -> None:
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    # --- Invite Codes ---

    async def get_invite_code(self, code: str) -> dict[str, Any] | None:
        normalized = code.strip().upper()
        doc_ref = self.db.collection("invite_codes").document(normalized)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["code"] = doc.id
        return data

    async def create_invite_code(
        self,
        code: str,
        patient_id: str,
        patient_name: str,
        expires_at: str,
    ) -> dict[str, Any]:
        normalized = code.strip().upper()
        now_iso = to_iso_dhaka(now_dhaka())
        doc_data = {
            "code": normalized,
            "patient_id": patient_id,
            "patient_name": patient_name,
            "expires_at": expires_at,
            "used": False,
            "used_by": None,
            "created_at": now_iso,
        }
        doc_ref = self.db.collection("invite_codes").document(normalized)
        res = doc_ref.set(doc_data)
        if hasattr(res, "__await__"):
            await res
        return doc_data

    async def invalidate_patient_codes(self, patient_id: str) -> None:
        query = (
            self.db.collection("invite_codes")
            .where("patient_id", "==", patient_id)
            .where("used", "==", False)
        )
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        for doc in docs:
            ref = self.db.collection("invite_codes").document(doc.id)
            res = ref.set({"used": True, "invalidated": True}, merge=True)
            if hasattr(res, "__await__"):
                await res

    async def mark_code_used(self, code: str, used_by: str) -> None:
        normalized = code.strip().upper()
        doc_ref = self.db.collection("invite_codes").document(normalized)
        res = doc_ref.set({"used": True, "used_by": used_by}, merge=True)
        if hasattr(res, "__await__"):
            await res

    # --- Guardian Links ---

    async def create_link(self, data: dict[str, Any]) -> dict[str, Any]:
        link_id = data["id"]
        doc_ref = self.db.collection("guardian_links").document(link_id)
        res = doc_ref.set(data)
        if hasattr(res, "__await__"):
            await res
        return data

    async def get_by_id(self, link_id: str) -> dict[str, Any] | None:
        doc_ref = self.db.collection("guardian_links").document(link_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def update_link(self, link_id: str, updates: dict[str, Any]) -> dict[str, Any]:
        doc_ref = self.db.collection("guardian_links").document(link_id)
        res = doc_ref.set(updates, merge=True)
        if hasattr(res, "__await__"):
            await res
        updated = await self.get_by_id(link_id)
        return updated or {}

    async def find_existing_active_or_pending_link(
        self, guardian_id: str, patient_id: str
    ) -> dict[str, Any] | None:
        query = self.db.collection("guardian_links").where("guardian_id", "==", guardian_id)
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        for doc in docs:
            data = doc.to_dict() or {}
            if data.get("patient_id") == patient_id and data.get("status") in {"pending", "active"}:
                data["id"] = doc.id
                return data
        return None

    async def list_for_patient(self, patient_id: str) -> list[dict[str, Any]]:
        query = self.db.collection("guardian_links").where("patient_id", "==", patient_id)
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        results: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            if data.get("status") in {"pending", "active"}:
                data["id"] = doc.id
                results.append(data)
        return results

    async def list_for_guardian(self, guardian_id: str) -> list[dict[str, Any]]:
        query = self.db.collection("guardian_links").where("guardian_id", "==", guardian_id)
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        results: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            if data.get("status") in {"pending", "active"}:
                data["id"] = doc.id
                results.append(data)
        return results

    async def get_active_link(
        self, guardian_id: str, patient_id: str
    ) -> dict[str, Any] | None:
        """
        Return the active guardian_link document between guardian_id and patient_id,
        or None if no active link exists. Never cached so revocation is immediate.
        """
        if not guardian_id or not patient_id:
            return None
        query = self.db.collection("guardian_links").where("guardian_id", "==", guardian_id)
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        for doc in docs:
            data = doc.to_dict() or {}
            if data.get("patient_id") == patient_id and data.get("status") == "active":
                data["id"] = doc.id
                return data
        return None

    async def get_patient_contact(self, patient_id: str) -> dict[str, str | None]:
        """
        Read ONLY display name and phone from users/{patient_id}.
        Never returns email, health profile, or internal fields.
        """
        doc_ref = self.db.collection("users").document(patient_id)
        doc = doc_ref.get(field_paths=["name", "phone"])
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return {"name": None, "phone": None}
        data = doc.to_dict() or {}
        return {
            "name": data.get("name"),
            "phone": data.get("phone"),
        }

    async def list_alerts_for_patient(
        self,
        patient_id: str,
        limit: int = 20,
        cursor: str | None = None,
    ) -> tuple[list[dict[str, Any]], str | None]:
        """
        List alerts for a specific patient, ordered newest first, with cursor pagination.
        Returns (page_items, next_cursor).
        """
        query = self.db.collection("alerts").where("patient_id", "==", patient_id)
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            items.append(data)

        epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)
        items.sort(
            key=lambda d: (
                parse_datetime_dhaka(d.get("created_at")) or epoch_min,
                str(d.get("id") or ""),
            ),
            reverse=True,
        )

        cursor_clean = cursor.strip() if isinstance(cursor, str) and cursor.strip() else None
        if cursor_clean is not None:
            idx = next(
                (i for i, item in enumerate(items) if item.get("id") == cursor_clean),
                None,
            )
            if idx is None:
                raise ValidationError(
                    message="Invalid pagination cursor",
                    error_code="VALIDATION_ERROR",
                    details={"field": "cursor"},
                    status_code=422,
                )
            remaining = items[idx + 1 :]
        else:
            remaining = items

        page = remaining[:limit]
        next_cursor = page[-1]["id"] if (len(remaining) > limit and page) else None
        return page, next_cursor

    # --- Rate Limiting (stored in Firestore) ---

    async def check_connect_rate_limit(self, guardian_id: str) -> bool:
        """
        Check whether guardian has made fewer than 5 failed attempts in the last hour.
        Returns True if allowed, False if rate limited.
        """
        doc_ref = self.db.collection("guardian_connect_attempts").document(guardian_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return True

        data = doc.to_dict() or {}
        failed_attempts = data.get("failed_attempts", [])
        cutoff = datetime.now(timezone.utc) - timedelta(hours=1)

        recent_failures = [
            ts for ts in failed_attempts
            if (dt := parse_iso_ts(ts)) and dt > cutoff
        ]
        return len(recent_failures) < 5

    async def record_failed_connect_attempt(self, guardian_id: str) -> None:
        """
        Record a failed connection attempt in Firestore.
        Maintains failed attempts within the 1-hour window.
        """
        now_iso = to_iso_dhaka(now_dhaka())
        doc_ref = self.db.collection("guardian_connect_attempts").document(guardian_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc

        cutoff = datetime.now(timezone.utc) - timedelta(hours=1)
        recent_failures: list[str] = []
        if doc.exists:
            data = doc.to_dict() or {}
            for ts in data.get("failed_attempts", []):
                dt = parse_iso_ts(ts)
                if dt and dt > cutoff:
                    recent_failures.append(ts)

        recent_failures.append(now_iso)
        res = doc_ref.set({
            "guardian_id": guardian_id,
            "failed_attempts": recent_failures,
            "updated_at": now_iso,
        })
        if hasattr(res, "__await__"):
            await res


_guardian_repository: GuardianRepository | None = None


def get_guardian_repository() -> GuardianRepository:
    """Dependency provider for GuardianRepository."""
    global _guardian_repository
    if _guardian_repository is None:
        _guardian_repository = GuardianRepository()
    return _guardian_repository


def set_guardian_repository(repo: GuardianRepository | None) -> None:
    """Override GuardianRepository (e.g. for testing)."""
    global _guardian_repository
    _guardian_repository = repo

