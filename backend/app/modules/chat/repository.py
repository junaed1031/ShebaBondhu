from datetime import datetime
from typing import Any

from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

from app.core.datetime_utils import DHAKA_TZ, parse_datetime_dhaka
from app.core.errors import ConflictError, NotFoundError, RateLimitError, ValidationError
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
    """Repository for chat_sessions, messages, pending_actions, and daily usage counters."""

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
        last_doctor_results: list[dict[str, Any]] | None = None,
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

            if last_doctor_results is not None:
                doctor_cards = [dict(d) for d in last_doctor_results if isinstance(d, dict)]
                session_doc["last_doctor_results"] = doctor_cards
                session_doc["last_doctor_ids"] = [
                    str(d["id"]) for d in doctor_cards if d.get("id")
                ]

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

    def _pending_actions_col(self, user_id: str) -> Any:
        return (
            self.db.collection("users")
            .document(user_id)
            .collection("pending_actions")
        )

    async def create_pending_action(
        self,
        user_id: str,
        session_id: str,
        action_doc: dict[str, Any],
        now_iso: str,
    ) -> dict[str, Any]:
        """
        Atomically cancel any older pending actions in the same session and store
        the new pending_actions/{action_id} document.
        """
        col_ref = self._pending_actions_col(user_id)
        existing_query = col_ref.where(
            filter=FieldFilter("session_id", "==", session_id)
        ).where(filter=FieldFilter("status", "==", "pending"))
        existing_snaps = existing_query.get()
        if hasattr(existing_snaps, "__await__"):
            existing_snaps = await existing_snaps

        candidate_refs = [col_ref.document(snap.id) for snap in existing_snaps]
        new_ref = col_ref.document(action_doc["id"])

        def _tx_callback(transaction: Any) -> dict[str, Any]:
            # 1. READS FIRST
            snaps_to_cancel: list[Any] = []
            for ref in candidate_refs:
                snap = ref.get(transaction=transaction)
                if snap.exists and (snap.to_dict() or {}).get("status") == "pending":
                    snaps_to_cancel.append(ref)

            # 2. WRITES
            for ref in snaps_to_cancel:
                transaction.update(
                    ref,
                    {"status": "cancelled", "cancelled_at": now_iso},
                )
            transaction.set(new_ref, dict(action_doc))
            return dict(action_doc)

        return self.run_in_transaction(_tx_callback)

    async def get_pending_action(
        self, user_id: str, action_id: str
    ) -> dict[str, Any] | None:
        doc_ref = self._pending_actions_col(user_id).document(action_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def get_active_pending_action(
        self, user_id: str, session_id: str, now_dt: datetime
    ) -> dict[str, Any] | None:
        """
        Return the active unexpired pending action for this session, if any.
        If the newest pending action is past expires_at, mark it expired and return None.
        """
        col_ref = self._pending_actions_col(user_id)
        query = col_ref.where(
            filter=FieldFilter("session_id", "==", session_id)
        ).where(filter=FieldFilter("status", "==", "pending"))
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            items.append(data)

        if not items:
            return None

        epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)
        items.sort(
            key=lambda d: (
                parse_datetime_dhaka(d.get("created_at")) or epoch_min,
                str(d.get("id") or ""),
            ),
            reverse=True,
        )
        newest = items[0]
        expires_dt = parse_datetime_dhaka(newest.get("expires_at"))
        if expires_dt is not None and now_dt > expires_dt:
            action_ref = col_ref.document(newest["id"])
            res = action_ref.update({"status": "expired"})
            if hasattr(res, "__await__"):
                await res
            return None
        return newest

    async def claim_pending_action_for_confirm(
        self,
        user_id: str,
        action_id: str,
        now_dt: datetime,
        now_iso: str,
    ) -> tuple[str, dict[str, Any]]:
        """
        Atomically inspect and claim a pending action for execution.
        Returns:
          - ("already_confirmed", doc) for idempotent replay
          - ("expired", doc) after persisting status="expired" (caller raises 409)
          - ("claimed", doc) after transitioning status pending -> executing
        """
        action_ref = self._pending_actions_col(user_id).document(action_id)

        def _tx_callback(transaction: Any) -> tuple[str, dict[str, Any]]:
            snap = action_ref.get(transaction=transaction)
            if not snap.exists:
                raise NotFoundError(
                    message="Pending action not found",
                    error_code="NOT_FOUND",
                )
            doc = snap.to_dict() or {}
            doc["id"] = snap.id
            status = doc.get("status")

            if status == "confirmed":
                return "already_confirmed", doc
            if status == "expired":
                raise ConflictError(
                    message="Action has expired",
                    error_code="ACTION_EXPIRED",
                )
            if status in ("cancelled", "failed", "executing"):
                raise ConflictError(
                    message="Action has already been completed or cancelled",
                    error_code="ACTION_ALREADY_DONE",
                )
            if status != "pending":
                raise ConflictError(
                    message="Action cannot be confirmed in its current state",
                    error_code="ACTION_ALREADY_DONE",
                )

            expires_dt = parse_datetime_dhaka(doc.get("expires_at"))
            if expires_dt is not None and now_dt > expires_dt:
                transaction.update(action_ref, {"status": "expired"})
                doc["status"] = "expired"
                return "expired", doc

            transaction.update(
                action_ref,
                {"status": "executing", "confirm_started_at": now_iso},
            )
            return "claimed", doc

        return self.run_in_transaction(_tx_callback)

    async def complete_pending_action_confirm(
        self,
        user_id: str,
        action_id: str,
        session_id: str,
        result_doc: dict[str, Any],
        assistant_msg_doc: dict[str, Any],
        confirmed_meta: dict[str, Any],
        now_iso: str,
        user_msg_doc: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """
        Finalize a claimed pending action as confirmed and append the result message(s)
        into chat_sessions/{session_id}/messages in one transaction.
        """
        action_ref = self._pending_actions_col(user_id).document(action_id)
        session_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
            .document(session_id)
        )
        messages_col = session_ref.collection("messages")

        def _tx_callback(transaction: Any) -> dict[str, Any]:
            # 1. READS FIRST
            action_snap = action_ref.get(transaction=transaction)
            session_snap = session_ref.get(transaction=transaction)

            if not action_snap.exists:
                raise NotFoundError(
                    message="Pending action not found",
                    error_code="NOT_FOUND",
                )

            action_update: dict[str, Any] = {
                "status": "confirmed",
                "result": result_doc,
                "confirmed_at": now_iso,
                "assistant_message": assistant_msg_doc,
                "severity": confirmed_meta.get("severity", "green"),
                "show_emergency_actions": bool(
                    confirmed_meta.get("show_emergency_actions", False)
                ),
                "guardian_notified": bool(
                    confirmed_meta.get("guardian_notified", False)
                ),
                "has_guardians": bool(
                    confirmed_meta.get("has_guardians", False)
                ),
            }

            # 2. WRITES
            transaction.update(action_ref, action_update)

            if session_snap.exists:
                existing_session = session_snap.to_dict() or {}
                base_seq = int(existing_session.get("message_count", 0))
                added = 0
                if user_msg_doc is not None:
                    added += 1
                    u_payload = dict(user_msg_doc)
                    u_payload["seq"] = base_seq + added
                    transaction.set(messages_col.document(u_payload["id"]), u_payload)

                added += 1
                a_payload = dict(assistant_msg_doc)
                a_payload["seq"] = base_seq + added
                transaction.set(messages_col.document(a_payload["id"]), a_payload)

                transaction.set(
                    session_ref,
                    {
                        "updated_at": now_iso,
                        "last_severity": assistant_msg_doc.get("severity"),
                        "message_count": base_seq + added,
                    },
                    merge=True,
                )

            merged = dict(action_snap.to_dict() or {})
            merged["id"] = action_snap.id
            merged.update(action_update)
            return merged

        return self.run_in_transaction(_tx_callback)

    async def fail_pending_action(
        self, user_id: str, action_id: str, now_iso: str
    ) -> None:
        action_ref = self._pending_actions_col(user_id).document(action_id)
        res = action_ref.update({"status": "failed", "failed_at": now_iso})
        if hasattr(res, "__await__"):
            await res

    async def cancel_pending_action(
        self,
        user_id: str,
        action_id: str,
        now_dt: datetime,
        now_iso: str,
        assistant_msg_doc: dict[str, Any],
        user_msg_doc: dict[str, Any] | None = None,
    ) -> tuple[str, dict[str, Any]]:
        """
        Atomically cancel a pending action and store the cancellation message in the session.
        Idempotent when already cancelled.
        """
        action_ref = self._pending_actions_col(user_id).document(action_id)

        def _tx_callback(transaction: Any) -> tuple[str, dict[str, Any]]:
            # 1. READS FIRST
            action_snap = action_ref.get(transaction=transaction)
            if not action_snap.exists:
                raise NotFoundError(
                    message="Pending action not found",
                    error_code="NOT_FOUND",
                )
            doc = action_snap.to_dict() or {}
            doc["id"] = action_snap.id
            status = doc.get("status")

            if status == "cancelled":
                return "already_cancelled", doc
            if status == "expired":
                raise ConflictError(
                    message="Action has expired",
                    error_code="ACTION_EXPIRED",
                )
            if status in ("confirmed", "failed", "executing"):
                raise ConflictError(
                    message="Action has already been completed or cancelled",
                    error_code="ACTION_ALREADY_DONE",
                )
            if status != "pending":
                raise ConflictError(
                    message="Action cannot be cancelled in its current state",
                    error_code="ACTION_ALREADY_DONE",
                )

            expires_dt = parse_datetime_dhaka(doc.get("expires_at"))
            if expires_dt is not None and now_dt > expires_dt:
                # 2. WRITES (expiry)
                transaction.update(action_ref, {"status": "expired"})
                doc["status"] = "expired"
                return "expired", doc

            session_id = str(doc.get("session_id") or "")
            session_ref = (
                self.db.collection("users")
                .document(user_id)
                .collection("chat_sessions")
                .document(session_id)
            )
            session_snap = session_ref.get(transaction=transaction) if session_id else None

            # 2. WRITES (cancel + session message)
            cancel_update = {
                "status": "cancelled",
                "cancelled_at": now_iso,
                "assistant_message": assistant_msg_doc,
            }
            transaction.update(action_ref, cancel_update)

            if session_snap is not None and session_snap.exists:
                messages_col = session_ref.collection("messages")
                existing_session = session_snap.to_dict() or {}
                base_seq = int(existing_session.get("message_count", 0))
                added = 0
                if user_msg_doc is not None:
                    added += 1
                    u_payload = dict(user_msg_doc)
                    u_payload["seq"] = base_seq + added
                    transaction.set(messages_col.document(u_payload["id"]), u_payload)

                added += 1
                a_payload = dict(assistant_msg_doc)
                a_payload["seq"] = base_seq + added
                transaction.set(messages_col.document(a_payload["id"]), a_payload)

                transaction.set(
                    session_ref,
                    {
                        "updated_at": now_iso,
                        "message_count": base_seq + added,
                    },
                    merge=True,
                )

            doc.update(cancel_update)
            return "cancelled", doc

        return self.run_in_transaction(_tx_callback)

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

    def _pending_actions_col(self, user_id: str) -> Any:
        return (
            self.db.collection("users")
            .document(user_id)
            .collection("pending_actions")
        )

    async def create_pending_action(
        self,
        user_id: str,
        session_id: str,
        action_doc: dict[str, Any],
        now_iso: str,
    ) -> dict[str, Any]:
        """
        Atomically cancel any older pending actions in the same session and store
        the new pending_actions/{action_id} document.
        """
        col_ref = self._pending_actions_col(user_id)
        existing_query = col_ref.where(
            filter=FieldFilter("session_id", "==", session_id)
        ).where(filter=FieldFilter("status", "==", "pending"))
        existing_snaps = existing_query.get()
        if hasattr(existing_snaps, "__await__"):
            existing_snaps = await existing_snaps

        candidate_refs = [col_ref.document(snap.id) for snap in existing_snaps]
        new_ref = col_ref.document(action_doc["id"])

        def _tx_callback(transaction: Any) -> dict[str, Any]:
            # 1. READS FIRST
            snaps_to_cancel: list[Any] = []
            for ref in candidate_refs:
                snap = ref.get(transaction=transaction)
                if snap.exists and (snap.to_dict() or {}).get("status") == "pending":
                    snaps_to_cancel.append(ref)

            # 2. WRITES
            for ref in snaps_to_cancel:
                transaction.update(
                    ref,
                    {"status": "cancelled", "cancelled_at": now_iso},
                )
            transaction.set(new_ref, dict(action_doc))
            return dict(action_doc)

        return self.run_in_transaction(_tx_callback)

    async def get_pending_action(
        self, user_id: str, action_id: str
    ) -> dict[str, Any] | None:
        doc_ref = self._pending_actions_col(user_id).document(action_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def get_active_pending_action(
        self, user_id: str, session_id: str, now_dt: datetime
    ) -> dict[str, Any] | None:
        """
        Return the active unexpired pending action for this session, if any.
        If the newest pending action is past expires_at, mark it expired and return None.
        """
        col_ref = self._pending_actions_col(user_id)
        query = col_ref.where(
            filter=FieldFilter("session_id", "==", session_id)
        ).where(filter=FieldFilter("status", "==", "pending"))
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            items.append(data)

        if not items:
            return None

        epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)
        items.sort(
            key=lambda d: (
                parse_datetime_dhaka(d.get("created_at")) or epoch_min,
                str(d.get("id") or ""),
            ),
            reverse=True,
        )
        newest = items[0]
        expires_dt = parse_datetime_dhaka(newest.get("expires_at"))
        if expires_dt is not None and now_dt > expires_dt:
            action_ref = col_ref.document(newest["id"])
            res = action_ref.update({"status": "expired"})
            if hasattr(res, "__await__"):
                await res
            return None
        return newest

    async def claim_pending_action_for_confirm(
        self,
        user_id: str,
        action_id: str,
        now_dt: datetime,
        now_iso: str,
    ) -> tuple[str, dict[str, Any]]:
        """
        Atomically inspect and claim a pending action for execution.
        Returns:
          - ("already_confirmed", doc) for idempotent replay
          - ("expired", doc) after persisting status="expired" (caller raises 409)
          - ("claimed", doc) after transitioning status pending -> executing
        """
        action_ref = self._pending_actions_col(user_id).document(action_id)

        def _tx_callback(transaction: Any) -> tuple[str, dict[str, Any]]:
            snap = action_ref.get(transaction=transaction)
            if not snap.exists:
                raise NotFoundError(
                    message="Pending action not found",
                    error_code="NOT_FOUND",
                )
            doc = snap.to_dict() or {}
            doc["id"] = snap.id
            status = doc.get("status")

            if status == "confirmed":
                return "already_confirmed", doc
            if status == "expired":
                raise ConflictError(
                    message="Action has expired",
                    error_code="ACTION_EXPIRED",
                )
            if status in ("cancelled", "failed", "executing"):
                raise ConflictError(
                    message="Action has already been completed or cancelled",
                    error_code="ACTION_ALREADY_DONE",
                )
            if status != "pending":
                raise ConflictError(
                    message="Action cannot be confirmed in its current state",
                    error_code="ACTION_ALREADY_DONE",
                )

            expires_dt = parse_datetime_dhaka(doc.get("expires_at"))
            if expires_dt is not None and now_dt > expires_dt:
                transaction.update(action_ref, {"status": "expired"})
                doc["status"] = "expired"
                return "expired", doc

            transaction.update(
                action_ref,
                {"status": "executing", "confirm_started_at": now_iso},
            )
            return "claimed", doc

        return self.run_in_transaction(_tx_callback)

    async def complete_pending_action_confirm(
        self,
        user_id: str,
        action_id: str,
        session_id: str,
        result_doc: dict[str, Any],
        assistant_msg_doc: dict[str, Any],
        confirmed_meta: dict[str, Any],
        now_iso: str,
        user_msg_doc: dict[str, Any] | None = None,
    ) -> dict[str, Any]:
        """
        Finalize a claimed pending action as confirmed and append the result message(s)
        into chat_sessions/{session_id}/messages in one transaction.
        """
        action_ref = self._pending_actions_col(user_id).document(action_id)
        session_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
            .document(session_id)
        )
        messages_col = session_ref.collection("messages")

        def _tx_callback(transaction: Any) -> dict[str, Any]:
            # 1. READS FIRST
            action_snap = action_ref.get(transaction=transaction)
            session_snap = session_ref.get(transaction=transaction)

            if not action_snap.exists:
                raise NotFoundError(
                    message="Pending action not found",
                    error_code="NOT_FOUND",
                )

            action_update: dict[str, Any] = {
                "status": "confirmed",
                "result": result_doc,
                "confirmed_at": now_iso,
                "assistant_message": assistant_msg_doc,
                "severity": confirmed_meta.get("severity", "green"),
                "show_emergency_actions": bool(
                    confirmed_meta.get("show_emergency_actions", False)
                ),
                "guardian_notified": bool(
                    confirmed_meta.get("guardian_notified", False)
                ),
                "has_guardians": bool(
                    confirmed_meta.get("has_guardians", False)
                ),
            }

            # 2. WRITES
            transaction.update(action_ref, action_update)

            if session_snap.exists:
                existing_session = session_snap.to_dict() or {}
                base_seq = int(existing_session.get("message_count", 0))
                added = 0
                if user_msg_doc is not None:
                    added += 1
                    u_payload = dict(user_msg_doc)
                    u_payload["seq"] = base_seq + added
                    transaction.set(messages_col.document(u_payload["id"]), u_payload)

                added += 1
                a_payload = dict(assistant_msg_doc)
                a_payload["seq"] = base_seq + added
                transaction.set(messages_col.document(a_payload["id"]), a_payload)

                transaction.set(
                    session_ref,
                    {
                        "updated_at": now_iso,
                        "last_severity": assistant_msg_doc.get("severity"),
                        "message_count": base_seq + added,
                    },
                    merge=True,
                )

            merged = dict(action_snap.to_dict() or {})
            merged["id"] = action_snap.id
            merged.update(action_update)
            return merged

        return self.run_in_transaction(_tx_callback)

    async def fail_pending_action(
        self, user_id: str, action_id: str, now_iso: str
    ) -> None:
        action_ref = self._pending_actions_col(user_id).document(action_id)
        res = action_ref.update({"status": "failed", "failed_at": now_iso})
        if hasattr(res, "__await__"):
            await res

    async def cancel_pending_action(
        self,
        user_id: str,
        action_id: str,
        now_dt: datetime,
        now_iso: str,
        assistant_msg_doc: dict[str, Any],
        user_msg_doc: dict[str, Any] | None = None,
    ) -> tuple[str, dict[str, Any]]:
        """
        Atomically cancel a pending action and store the cancellation message in the session.
        Idempotent when already cancelled.
        """
        action_ref = self._pending_actions_col(user_id).document(action_id)

        def _tx_callback(transaction: Any) -> tuple[str, dict[str, Any]]:
            # 1. READS FIRST
            action_snap = action_ref.get(transaction=transaction)
            if not action_snap.exists:
                raise NotFoundError(
                    message="Pending action not found",
                    error_code="NOT_FOUND",
                )
            doc = action_snap.to_dict() or {}
            doc["id"] = action_snap.id
            status = doc.get("status")

            if status == "cancelled":
                return "already_cancelled", doc
            if status == "expired":
                raise ConflictError(
                    message="Action has expired",
                    error_code="ACTION_EXPIRED",
                )
            if status in ("confirmed", "failed", "executing"):
                raise ConflictError(
                    message="Action has already been completed or cancelled",
                    error_code="ACTION_ALREADY_DONE",
                )
            if status != "pending":
                raise ConflictError(
                    message="Action cannot be cancelled in its current state",
                    error_code="ACTION_ALREADY_DONE",
                )

            expires_dt = parse_datetime_dhaka(doc.get("expires_at"))
            if expires_dt is not None and now_dt > expires_dt:
                # 2. WRITES (expiry)
                transaction.update(action_ref, {"status": "expired"})
                doc["status"] = "expired"
                return "expired", doc

            session_id = str(doc.get("session_id") or "")
            session_ref = (
                self.db.collection("users")
                .document(user_id)
                .collection("chat_sessions")
                .document(session_id)
            )
            session_snap = session_ref.get(transaction=transaction) if session_id else None

            # 2. WRITES (cancel + session message)
            cancel_update = {
                "status": "cancelled",
                "cancelled_at": now_iso,
                "assistant_message": assistant_msg_doc,
            }
            transaction.update(action_ref, cancel_update)

            if session_snap is not None and session_snap.exists:
                messages_col = session_ref.collection("messages")
                existing_session = session_snap.to_dict() or {}
                base_seq = int(existing_session.get("message_count", 0))
                added = 0
                if user_msg_doc is not None:
                    added += 1
                    u_payload = dict(user_msg_doc)
                    u_payload["seq"] = base_seq + added
                    transaction.set(messages_col.document(u_payload["id"]), u_payload)

                added += 1
                a_payload = dict(assistant_msg_doc)
                a_payload["seq"] = base_seq + added
                transaction.set(messages_col.document(a_payload["id"]), a_payload)

                transaction.set(
                    session_ref,
                    {
                        "updated_at": now_iso,
                        "message_count": base_seq + added,
                    },
                    merge=True,
                )

            doc.update(cancel_update)
            return "cancelled", doc

        return self.run_in_transaction(_tx_callback)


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
