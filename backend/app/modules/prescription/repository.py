from typing import Any

from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

from app.core.errors import (
    AuthorizationError,
    ConflictError,
    NotFoundError,
    ValidationError,
)
from app.core.firebase import get_firestore_client


class PrescriptionRepository:
    """Repository for top-level prescriptions collection in Firestore."""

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

    async def create(self, doc: dict[str, Any]) -> dict[str, Any]:
        doc_ref = self.db.collection("prescriptions").document(str(doc["id"]))
        res = doc_ref.set(dict(doc))
        if hasattr(res, "__await__"):
            await res
        return dict(doc)

    async def get_by_id(self, prescription_id: str) -> dict[str, Any] | None:
        doc_ref = self.db.collection("prescriptions").document(prescription_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def list_for_user(
        self,
        *,
        role: str,
        user_id: str,
        status_filter: str | None,
        limit: int,
        cursor: str | None,
    ) -> tuple[list[dict[str, Any]], str | None]:
        owner_field = "patient_id" if role == "patient" else "doctor_id"
        query = self.db.collection("prescriptions").where(
            filter=FieldFilter(owner_field, "==", user_id)
        )
        if status_filter is not None:
            query = query.where(filter=FieldFilter("status", "==", status_filter))
        query = query.order_by("created_at", direction=firestore.Query.DESCENDING)

        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            if status_filter is not None and data.get("status") != status_filter:
                continue
            items.append(data)

        items.sort(
            key=lambda d: (str(d.get("created_at") or ""), str(d.get("id") or "")),
            reverse=True,
        )

        cursor_clean = (
            cursor.strip() if isinstance(cursor, str) and cursor.strip() else None
        )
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

    async def claim_for_confirm_in_transaction(
        self,
        *,
        prescription_id: str,
        patient_id: str,
        selected_item_ids: list[str] | None,
        now_iso: str,
    ) -> tuple[str, dict[str, Any], list[str]]:
        """
        Atomically verify ownership and state, validate selected_item_ids, and claim
        a prescription for confirmation (sent -> confirming).
        Returns ("already_confirmed", doc, selected_ids) if already confirmed.
        """
        rx_ref = self.db.collection("prescriptions").document(prescription_id)

        def _tx(transaction: Any) -> tuple[str, dict[str, Any], list[str]]:
            snap = rx_ref.get(transaction=transaction)
            if not snap.exists:
                raise NotFoundError(
                    message="Prescription not found",
                    error_code="NOT_FOUND",
                )
            doc = snap.to_dict() or {}
            doc["id"] = snap.id

            if doc.get("patient_id") != patient_id:
                raise AuthorizationError(
                    message="Forbidden: you do not own this prescription",
                    error_code="FORBIDDEN",
                )

            status = str(doc.get("status") or "")
            if status == "confirmed":
                return "already_confirmed", doc, list(doc.get("selected_item_ids") or [])
            if status != "sent":
                raise ConflictError(
                    message=f"Cannot confirm prescription in '{status}' status",
                    error_code="INVALID_TRANSITION",
                    details={"current_status": status},
                )

            items = list(doc.get("items") or [])
            valid_ids_in_order = [str(it.get("id") or "") for it in items if it.get("id")]
            valid_set = set(valid_ids_in_order)

            if selected_item_ids is None:
                resolved_ids = valid_ids_in_order
            else:
                requested_set: set[str] = set()
                for item_id in selected_item_ids:
                    if item_id not in valid_set:
                        raise ValidationError(
                            message=f"Unknown prescription item id: '{item_id}'",
                            error_code="VALIDATION_ERROR",
                            details={"field": "selected_item_ids", "item_id": item_id},
                        )
                    requested_set.add(item_id)
                resolved_ids = [iid for iid in valid_ids_in_order if iid in requested_set]
                if not resolved_ids:
                    raise ValidationError(
                        message="At least one item must be selected",
                        error_code="VALIDATION_ERROR",
                        details={"field": "selected_item_ids"},
                    )

            transaction.update(
                rx_ref,
                {"status": "confirming", "updated_at": now_iso},
            )
            doc["status"] = "confirming"
            return "claimed", doc, resolved_ids

        return self.run_in_transaction(_tx)

    async def finalize_confirm(
        self,
        *,
        prescription_id: str,
        selected_item_ids: list[str],
        confirm_result: dict[str, Any],
        now_iso: str,
    ) -> dict[str, Any]:
        rx_ref = self.db.collection("prescriptions").document(prescription_id)
        updates = {
            "status": "confirmed",
            "selected_item_ids": list(selected_item_ids),
            "confirm_result": dict(confirm_result),
            "confirmed_at": now_iso,
            "updated_at": now_iso,
        }
        res = rx_ref.update(updates)
        if hasattr(res, "__await__"):
            await res
        return updates

    async def revert_confirm_claim(
        self,
        *,
        prescription_id: str,
        now_iso: str,
    ) -> None:
        rx_ref = self.db.collection("prescriptions").document(prescription_id)
        res = rx_ref.update({"status": "sent", "updated_at": now_iso})
        if hasattr(res, "__await__"):
            await res

    async def decline_in_transaction(
        self,
        *,
        prescription_id: str,
        patient_id: str,
        now_iso: str,
    ) -> tuple[str, dict[str, Any]]:
        rx_ref = self.db.collection("prescriptions").document(prescription_id)

        def _tx(transaction: Any) -> tuple[str, dict[str, Any]]:
            snap = rx_ref.get(transaction=transaction)
            if not snap.exists:
                raise NotFoundError(
                    message="Prescription not found",
                    error_code="NOT_FOUND",
                )
            doc = snap.to_dict() or {}
            doc["id"] = snap.id

            if doc.get("patient_id") != patient_id:
                raise AuthorizationError(
                    message="Forbidden: you do not own this prescription",
                    error_code="FORBIDDEN",
                )

            status = str(doc.get("status") or "")
            if status == "declined":
                return "already_declined", doc
            if status != "sent":
                raise ConflictError(
                    message=f"Cannot decline prescription in '{status}' status",
                    error_code="INVALID_TRANSITION",
                    details={"current_status": status},
                )

            updates = {
                "status": "declined",
                "declined_at": now_iso,
                "updated_at": now_iso,
            }
            transaction.update(rx_ref, updates)
            merged = dict(doc)
            merged.update(updates)
            return "declined", merged

        return self.run_in_transaction(_tx)


_prescription_repository: PrescriptionRepository | None = None


def get_prescription_repository() -> PrescriptionRepository:
    """Dependency provider for PrescriptionRepository."""
    global _prescription_repository
    if _prescription_repository is None:
        _prescription_repository = PrescriptionRepository()
    return _prescription_repository


def set_prescription_repository(repo: PrescriptionRepository | None) -> None:
    """Override PrescriptionRepository (e.g. for testing)."""
    global _prescription_repository
    _prescription_repository = repo
