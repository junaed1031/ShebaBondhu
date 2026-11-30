from datetime import datetime
from typing import Any

from firebase_admin import firestore

from app.core.datetime_utils import DHAKA_TZ, parse_datetime_dhaka
from app.core.errors import NotFoundError, RateLimitError, ValidationError
from app.core.firebase import get_firestore_client


def _sort_messages_chronological(items: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Sort messages oldest-first with deterministic sequence/role tie-breakers."""
    epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)
    return sorted(
        items,
        key=lambda d: (
            parse_datetime_dhaka(d.get("created_at")) or epoch_min,
            d.get("seq") if isinstance(d.get("seq"), int) else 10**9,
            0 if d.get("role") == "user" else 1,
            str(d.get("id") or ""),
        ),
    )


class ChatRepository:
    """Repository for chat_sessions, messages, and daily usage counters."""

    def __init__(self, db: Any = None) -> None:
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    def run_in_transaction(self, func: Any, *args: Any, **kwargs: Any) -> Any:
        transaction = self.db.transaction()
        if hasattr(transaction, "_clean_up"):
            return firestore.transactional(func)(transaction, *args, **kwargs)
        return func(transaction, *args, **kwargs)

    async def get_session(self, user_id: str, session_id: str) -> dict[str, Any] | None:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
            .document(session_id)
        )
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def get_recent_messages(
        self, user_id: str, session_id: str, limit: int = 10
    ) -> list[dict[str, Any]]:
        col_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
            .document(session_id)
            .collection("messages")
        )
        docs = col_ref.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            items.append(data)

        ordered = _sort_messages_chronological(items)
        return ordered[-limit:] if limit > 0 else []

    async def increment_daily_usage(
        self,
        user_id: str,
        date_str: str,
        daily_limit: int,
        now_iso: str,
        retry_after_seconds: int,
    ) -> int:
        """
        Atomically increment users/{uid}/usage/{date}.chat_messages in a Firestore transaction.
        Raises RateLimitError (429) if already at or above daily_limit.
        """
        usage_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("usage")
            .document(date_str)
        )

        def _tx_callback(transaction: Any) -> int:
            snap = usage_ref.get(transaction=transaction)
            current = (
                int((snap.to_dict() or {}).get("chat_messages", 0))
                if snap.exists
                else 0
            )
            if current >= daily_limit:
                raise RateLimitError(
                    message=(
                        f"Daily limit of {daily_limit} chat messages reached. "
                        "Please try again tomorrow."
                    ),
                    error_code="RATE_LIMITED",
                    headers={"Retry-After": str(retry_after_seconds)},
                )
            new_count = current + 1
            transaction.set(
                usage_ref,
                {
                    "date": date_str,
                    "chat_messages": new_count,
                    "updated_at": now_iso,
                },
                merge=True,
            )
            return new_count

        return self.run_in_transaction(_tx_callback)

    async def refund_daily_usage(
        self,
        user_id: str,
        date_str: str,
        now_iso: str,
    ) -> None:
        """Atomically decrement users/{uid}/usage/{date}.chat_messages on LLM failure."""
        usage_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("usage")
            .document(date_str)
        )

        def _tx_callback(transaction: Any) -> None:
            snap = usage_ref.get(transaction=transaction)
            if not snap.exists:
                return
            current = int((snap.to_dict() or {}).get("chat_messages", 0))
            transaction.set(
                usage_ref,
                {
                    "date": date_str,
                    "chat_messages": max(0, current - 1),
                    "updated_at": now_iso,
                },
                merge=True,
            )

        self.run_in_transaction(_tx_callback)

    async def save_turn(
        self,
        user_id: str,
        session_id: str,
        is_new_session: bool,
        title: str | None,
        user_msg_doc: dict[str, Any],
        assistant_msg_doc: dict[str, Any],
        now_iso: str,
    ) -> dict[str, Any]:
        """
        Atomically create/update the chat session and store both user and assistant messages.
        """
        session_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
            .document(session_id)
        )
        messages_col = session_ref.collection("messages")
        user_msg_ref = messages_col.document(user_msg_doc["id"])
        assistant_msg_ref = messages_col.document(assistant_msg_doc["id"])

        def _tx_callback(transaction: Any) -> dict[str, Any]:
            # 1. READS FIRST
            if is_new_session:
                base_seq = 0
                session_doc: dict[str, Any] = {
                    "id": session_id,
                    "title": title or "",
                    "created_at": now_iso,
                    "updated_at": now_iso,
                    "is_active": True,
                    "last_severity": assistant_msg_doc.get("severity"),
                    "message_count": 2,
                }
            else:
                snap = session_ref.get(transaction=transaction)
                if not snap.exists:
                    raise NotFoundError(
                        message="Chat session not found",
                        error_code="NOT_FOUND",
                    )
                existing = snap.to_dict() or {}
                base_seq = int(existing.get("message_count", 0))
                session_doc = {
                    "id": session_id,
                    "title": existing.get("title", ""),
                    "created_at": existing.get("created_at", now_iso),
                    "updated_at": now_iso,
                    "is_active": existing.get("is_active", True),
                    "last_severity": assistant_msg_doc.get("severity"),
                    "message_count": base_seq + 2,
                }

            user_payload = dict(user_msg_doc)
            user_payload["seq"] = base_seq + 1
            assistant_payload = dict(assistant_msg_doc)
            assistant_payload["seq"] = base_seq + 2

            # 2. WRITES
            transaction.set(session_ref, session_doc, merge=True)
            transaction.set(user_msg_ref, user_payload)
            transaction.set(assistant_msg_ref, assistant_payload)
            return session_doc

        return self.run_in_transaction(_tx_callback)

    async def list_sessions(
        self,
        user_id: str,
        limit: int = 10,
        cursor: str | None = None,
    ) -> tuple[list[dict[str, Any]], str | None]:
        col_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
        )
        docs = col_ref.get()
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
                parse_datetime_dhaka(d.get("updated_at")) or epoch_min,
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

    async def list_messages(
        self,
        user_id: str,
        session_id: str,
        limit: int = 50,
        cursor: str | None = None,
    ) -> tuple[list[dict[str, Any]], str | None]:
        col_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
            .document(session_id)
            .collection("messages")
        )
        docs = col_ref.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            items.append(data)

        ordered = _sort_messages_chronological(items)

        cursor_clean = cursor.strip() if isinstance(cursor, str) and cursor.strip() else None
        if cursor_clean is not None:
            idx = next(
                (i for i, item in enumerate(ordered) if item.get("id") == cursor_clean),
                None,
            )
            if idx is None:
                raise ValidationError(
                    message="Invalid pagination cursor",
                    error_code="VALIDATION_ERROR",
                    details={"field": "cursor"},
                    status_code=422,
                )
            remaining = ordered[idx + 1 :]
        else:
            remaining = ordered

        page = remaining[:limit]
        next_cursor = page[-1]["id"] if (len(remaining) > limit and page) else None
        return page, next_cursor


_chat_repository: ChatRepository | None = None


def get_chat_repository() -> ChatRepository:
    """Dependency provider for ChatRepository."""
    global _chat_repository
    if _chat_repository is None:
        _chat_repository = ChatRepository()
    return _chat_repository


def set_chat_repository(repo: ChatRepository | None) -> None:
    """Override ChatRepository (e.g. for testing)."""
    global _chat_repository
    _chat_repository = repo
