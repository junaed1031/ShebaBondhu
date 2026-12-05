from datetime import datetime
from typing import Any

from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

from app.core.datetime_utils import parse_datetime_dhaka
from app.core.firebase import get_firestore_client


class ReadingRepository:
    """Repository for patient readings and reading-related daily_summaries updates."""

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

    async def create_reading_with_summary(
        self,
        user_id: str,
        reading_doc: dict[str, Any],
        reading_date_str: str,
        measured_at_dt: datetime,
        now_iso: str,
    ) -> dict[str, Any]:
        """
        Atomically store a reading document and update the corresponding
        daily_summaries/{date} document in one Firestore transaction.
        Backdated readings never overwrite a newer latest_sugar or latest_bp.
        """
        reading_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("readings")
            .document(reading_doc["id"])
        )
        summary_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("daily_summaries")
            .document(reading_date_str)
        )

        def _tx_callback(transaction: Any) -> dict[str, Any]:
            # 1. READS FIRST (Firestore transaction requirement)
            summary_snap = summary_ref.get(transaction=transaction)
            summary_data = summary_snap.to_dict() if summary_snap.exists else {}

            if not summary_snap.exists:
                summary_update: dict[str, Any] = {
                    "date": reading_date_str,
                    "total_doses": 0,
                    "taken_doses": 0,
                    "missed_doses": 0,
                    "pending_doses": 0,
                    "due_doses": 0,
                    "late_count": 0,
                    "adherence_pct": None,
                    "adherence_status": "green",
                    "latest_sugar": None,
                    "latest_bp": None,
                    "has_emergency": False,
                    "updated_at": now_iso,
                }
            else:
                summary_update = {
                    "date": reading_date_str,
                    "updated_at": now_iso,
                }

            if reading_doc["type"] == "sugar":
                field_name = "latest_sugar"
                candidate_latest: dict[str, Any] = {
                    "value": reading_doc["value"],
                    "unit": reading_doc["unit"],
                    "context": reading_doc.get("context"),
                    "measured_at": reading_doc["measured_at"],
                }
            else:
                field_name = "latest_bp"
                candidate_latest = {
                    "systolic": reading_doc["systolic"],
                    "diastolic": reading_doc["diastolic"],
                    "measured_at": reading_doc["measured_at"],
                }

            existing_latest = summary_data.get(field_name)
            existing_dt = (
                parse_datetime_dhaka(existing_latest.get("measured_at"))
                if isinstance(existing_latest, dict)
                else None
            )

            if existing_dt is None or measured_at_dt >= existing_dt:
                summary_update[field_name] = candidate_latest

            # 2. WRITES
            transaction.set(reading_ref, reading_doc)
            transaction.set(summary_ref, summary_update, merge=True)
            return reading_doc

        return self.run_in_transaction(_tx_callback)

    async def list_readings(
        self,
        user_id: str,
        reading_type: str | None,
        cutoff_iso: str,
    ) -> list[dict[str, Any]]:
        """Query readings for a user since cutoff_iso, ordered newest first."""
        col_ref = self.db.collection("users").document(user_id).collection("readings")
        query: Any = col_ref
        if reading_type:
            query = query.where(filter=FieldFilter("type", "==", reading_type))
        query = query.where(filter=FieldFilter("measured_at", ">=", cutoff_iso)).order_by(
            "measured_at", direction=firestore.Query.DESCENDING
        )

        docs = query.stream()
        results: list[dict[str, Any]] = []
        if hasattr(docs, "__aiter__"):
            async for doc in docs:
                data = doc.to_dict()
                if data:
                    data["id"] = doc.id
                    results.append(data)
        else:
            for doc in docs:
                data = doc.to_dict()
                if data:
                    data["id"] = doc.id
                    results.append(data)
        return results


_reading_repository: ReadingRepository | None = None


def get_reading_repository() -> ReadingRepository:
    """Dependency provider for ReadingRepository."""
    global _reading_repository
    if _reading_repository is None:
        _reading_repository = ReadingRepository()
    return _reading_repository


def set_reading_repository(repo: ReadingRepository | None) -> None:
    """Override ReadingRepository (e.g. for testing)."""
    global _reading_repository
    _reading_repository = repo
