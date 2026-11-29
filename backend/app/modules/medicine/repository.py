from datetime import timedelta
from typing import Any
import uuid

from app.core.datetime_utils import (
    build_scheduled_at,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.errors import NotFoundError, ValidationError
from app.core.firebase import get_firestore_client


class MedicineRepository:
    """Repository for medicine, dose_log, and daily_summary Firestore operations."""

    def __init__(self, db: Any = None) -> None:
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    async def list_medicines(
        self, user_id: str, active_only: bool = True
    ) -> list[dict[str, Any]]:
        col_ref = self.db.collection("users").document(user_id).collection("medicines")
        if active_only:
            query = col_ref.where("is_active", "==", True)
        else:
            query = col_ref

        docs = query.stream()
        if hasattr(docs, "__aiter__"):
            results = [doc.to_dict() async for doc in docs if doc.to_dict()]
        else:
            results = [doc.to_dict() for doc in docs if doc.to_dict()]
        return results

    async def get_medicine(
        self, user_id: str, medicine_id: str
    ) -> dict[str, Any] | None:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("medicines")
            .document(medicine_id)
        )
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def create_medicine(
        self, user_id: str, medicine_data: dict[str, Any]
    ) -> dict[str, Any]:
        med_id = medicine_data["id"]
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("medicines")
            .document(med_id)
        )
        res = doc_ref.set(medicine_data)
        if hasattr(res, "__await__"):
            await res
        return medicine_data

    async def update_medicine(
        self, user_id: str, medicine_id: str, update_data: dict[str, Any]
    ) -> dict[str, Any] | None:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("medicines")
            .document(medicine_id)
        )
        res = doc_ref.update(update_data)
        if hasattr(res, "__await__"):
            await res
        return await self.get_medicine(user_id, medicine_id)

    async def list_dose_logs_for_date(
        self, user_id: str, date_str: str
    ) -> list[dict[str, Any]]:
        col_ref = self.db.collection("users").document(user_id).collection("dose_logs")
        query = col_ref.where("scheduled_date", "==", date_str)
        docs = query.stream()
        if hasattr(docs, "__aiter__"):
            results = [doc.to_dict() async for doc in docs if doc.to_dict()]
        else:
            results = [doc.to_dict() for doc in docs if doc.to_dict()]
        return results

    async def get_dose_log(
        self, user_id: str, dose_id: str
    ) -> dict[str, Any] | None:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("dose_logs")
            .document(dose_id)
        )
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def create_dose_log(
        self, user_id: str, dose_data: dict[str, Any]
    ) -> dict[str, Any]:
        dose_id = dose_data["id"]
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("dose_logs")
            .document(dose_id)
        )
        res = doc_ref.set(dose_data)
        if hasattr(res, "__await__"):
            await res
        return dose_data

    async def update_dose_log(
        self, user_id: str, dose_id: str, update_data: dict[str, Any]
    ) -> dict[str, Any] | None:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("dose_logs")
            .document(dose_id)
        )
        res = doc_ref.update(update_data)
        if hasattr(res, "__await__"):
            await res
        return await self.get_dose_log(user_id, dose_id)

    async def delete_dose_log(self, user_id: str, dose_id: str) -> None:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("dose_logs")
            .document(dose_id)
        )
        res = doc_ref.delete()
        if hasattr(res, "__await__"):
            await res

    async def get_daily_summary(
        self, user_id: str, date_str: str
    ) -> dict[str, Any] | None:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("daily_summaries")
            .document(date_str)
        )
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["date"] = doc.id
        return data

    async def save_daily_summary(
        self, user_id: str, date_str: str, summary_data: dict[str, Any]
    ) -> dict[str, Any]:
        doc_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("daily_summaries")
            .document(date_str)
        )
        res = doc_ref.set(summary_data, merge=True)
        if hasattr(res, "__await__"):
            await res
        return summary_data

    async def list_all_patients(self) -> list[dict[str, Any]]:
        col_ref = self.db.collection("users")
        query = col_ref.where("role", "==", "patient")
        docs = query.stream()
        if hasattr(docs, "__aiter__"):
            results = [doc.to_dict() async for doc in docs if doc.to_dict()]
        else:
            results = [doc.to_dict() for doc in docs if doc.to_dict()]
        return results

    def run_in_transaction(self, func: Any, *args: Any, **kwargs: Any) -> Any:
        transaction = self.db.transaction()
        if hasattr(transaction, "_clean_up"):
            from firebase_admin import firestore
            return firestore.transactional(func)(transaction, *args, **kwargs)
        return func(transaction, *args, **kwargs)

    async def record_dose_in_transaction(
        self,
        user_id: str,
        dose_log_id: str,
        taken_at_str: str,
        taken_at_dt: Any,
        today_str: str,
        now: Any,
        grace_minutes: int = 30,
    ) -> tuple[dict[str, Any], bool]:
        dose_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("dose_logs")
            .document(dose_log_id)
        )
        summary_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("daily_summaries")
            .document(today_str)
        )

        def _tx_callback(transaction: Any) -> tuple[dict[str, Any], bool]:
            # 1. READS
            dose_snap = dose_ref.get(transaction=transaction)
            if not dose_snap.exists:
                raise NotFoundError(message="Dose log not found", error_code="NOT_FOUND")

            summary_snap = summary_ref.get(transaction=transaction)

            dose_data = dose_snap.to_dict() or {}

            # 2. VALIDATIONS
            dose_date = dose_data.get("scheduled_date")
            if not dose_date:
                parts = dose_log_id.split("_")
                if len(parts) >= 2 and len(parts[0]) == 8:
                    dose_date = f"{parts[0][:4]}-{parts[0][4:6]}-{parts[0][6:]}"

            if dose_date != today_str:
                raise ValidationError(
                    message="Only doses scheduled for today can be recorded",
                    status_code=422,
                    error_code="VALIDATION_ERROR",
                )

            current_status = dose_data.get("status")
            if current_status == "taken":
                # Idempotent: return existing data, no writes, no double counting
                return dose_data, False

            if current_status not in ("pending", "missed"):
                raise ValidationError(
                    message=f"Cannot record dose with status: {current_status}",
                    status_code=422,
                    error_code="VALIDATION_ERROR",
                )

            was_missed = (current_status == "missed")

            # 3. Determine taken_late
            sched_at_dt = parse_datetime_dhaka(dose_data.get("scheduled_at"))
            if not sched_at_dt:
                sched_at_dt = build_scheduled_at(today_str, dose_data.get("scheduled_time", "00:00"))

            if was_missed:
                taken_late = True
            elif sched_at_dt and taken_at_dt > sched_at_dt + timedelta(minutes=grace_minutes):
                taken_late = True
            else:
                taken_late = False

            # 4. WRITES
            dose_update = {
                "status": "taken",
                "taken_at": taken_at_str,
                "taken_late": taken_late,
            }
            transaction.update(dose_ref, dose_update)

            # Daily summary update
            summary_data = summary_snap.to_dict() if summary_snap.exists else {}
            old_taken = summary_data.get("taken_doses", 0)
            old_missed = summary_data.get("missed_doses", 0)
            old_pending = summary_data.get("pending_doses", 0)

            new_taken = old_taken + 1
            if was_missed:
                new_missed = max(0, old_missed - 1)
                new_pending = old_pending
            else:
                new_missed = old_missed
                new_pending = max(0, old_pending - 1)

            new_due = max(summary_data.get("due_doses", 0), new_taken + new_missed)
            if new_due == 0:
                new_pct = None
                new_status = "green"
            else:
                new_pct = round((new_taken / new_due) * 100)
                if new_pct < 50 or new_missed >= 2:
                    new_status = "red"
                elif 50 <= new_pct <= 79:
                    new_status = "yellow"
                else:
                    new_status = "green"

            summary_update = {
                "date": today_str,
                "taken_doses": new_taken,
                "missed_doses": new_missed,
                "pending_doses": new_pending,
                "due_doses": new_due,
                "adherence_pct": new_pct,
                "adherence_status": new_status,
                "updated_at": to_iso_dhaka(now),
            }
            transaction.set(summary_ref, summary_update, merge=True)

            if was_missed:
                alert_id = f"alert-{uuid.uuid4().hex[:12]}"
                alert_data = {
                    "id": alert_id,
                    "type": "dose_taken_late",
                    "severity": "info",
                    "sender_id": user_id,
                    "recipient_id": user_id,
                    "patient_id": user_id,
                    "title": "Dose Taken Late",
                    "body": f"Missed dose for {dose_data.get('medicine_name', 'medicine')} was taken late.",
                    "data": {
                        "dose_log_id": dose_log_id,
                        "medicine_id": dose_data.get("medicine_id", ""),
                        "medicine_name": dose_data.get("medicine_name", ""),
                        "scheduled_time": dose_data.get("scheduled_time", ""),
                        "taken_at": taken_at_str,
                    },
                    "channel": "fcm",
                    "delivered": False,
                    "read": False,
                    "created_at": to_iso_dhaka(now),
                }
                alert_ref = self.db.collection("alerts").document(alert_id)
                transaction.set(alert_ref, alert_data)
                dose_update["late_alert_id"] = alert_id

            updated_dose = {**dose_data, **dose_update}
            return updated_dose, was_missed

        return self.run_in_transaction(_tx_callback)

    async def mark_dose_missed_in_transaction(
        self,
        user_id: str,
        dose_log_id: str,
        now: Any | None = None,
    ) -> tuple[dict[str, Any] | None, bool]:
        """
        Re-read dose in transaction and mark as missed if still pending.
        Updates daily summary (missed +1, pending -1).
        Returns (updated_dose, True) if marked, or (None, False) if skipped.
        """
        now_dt = now or now_dhaka()
        now_iso = to_iso_dhaka(now_dt)

        dose_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("dose_logs")
            .document(dose_log_id)
        )

        def _tx_callback(transaction: Any) -> tuple[dict[str, Any] | None, bool]:
            # 1. READS
            dose_snap = dose_ref.get(transaction=transaction)
            if not dose_snap.exists:
                return None, False

            dose_data = dose_snap.to_dict() or {}
            # Only if it is still pending mark it missed
            if dose_data.get("status") != "pending":
                return None, False

            dose_date = dose_data.get("scheduled_date")
            if not dose_date:
                parts = dose_log_id.split("_")
                if len(parts) >= 2 and len(parts[0]) == 8:
                    dose_date = f"{parts[0][:4]}-{parts[0][4:6]}-{parts[0][6:]}"
                else:
                    dose_date = now_dt.strftime("%Y-%m-%d")

            summary_ref = (
                self.db.collection("users")
                .document(user_id)
                .collection("daily_summaries")
                .document(dose_date)
            )
            summary_snap = summary_ref.get(transaction=transaction)

            # 2. WRITES
            dose_update = {
                "status": "missed",
                "marked_missed_at": now_iso,
            }
            transaction.update(dose_ref, dose_update)

            summary_data = summary_snap.to_dict() if summary_snap.exists else {}
            old_taken = summary_data.get("taken_doses", 0)
            old_missed = summary_data.get("missed_doses", 0)
            old_pending = summary_data.get("pending_doses", 0)

            new_missed = old_missed + 1
            new_pending = max(0, old_pending - 1)
            new_taken = old_taken

            new_due = max(summary_data.get("due_doses", 0), new_taken + new_missed)
            if new_due == 0:
                new_pct = None
                new_status = "green"
            else:
                new_pct = round((new_taken / new_due) * 100)
                if new_pct < 50 or new_missed >= 2:
                    new_status = "red"
                elif 50 <= new_pct <= 79:
                    new_status = "yellow"
                else:
                    new_status = "green"

            summary_update = {
                "date": dose_date,
                "taken_doses": new_taken,
                "missed_doses": new_missed,
                "pending_doses": new_pending,
                "due_doses": new_due,
                "adherence_pct": new_pct,
                "adherence_status": new_status,
                "updated_at": now_iso,
            }
            transaction.set(summary_ref, summary_update, merge=True)

            updated_dose = {**dose_data, **dose_update}
            return updated_dose, True

        return self.run_in_transaction(_tx_callback)

    async def query_overdue_pending_doses(
        self,
        cutoff_iso: str,
        limit: int = 500,
    ) -> list[Any]:
        """
        Query dose_logs using collection group query:
        status == "pending" AND scheduled_at < cutoff_iso.
        Limited to at most `limit` doses per run.
        """
        query = (
            self.db.collection_group("dose_logs")
            .where("status", "==", "pending")
            .where("scheduled_at", "<", cutoff_iso)
            .order_by("scheduled_at")
            .limit(limit)
        )
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        return list(docs)

    @staticmethod
    def extract_patient_id(doc: Any) -> str:
        """Extract user_id / patient_id from document snapshot or reference."""
        data = doc.to_dict() or {}
        if "patient_id" in data and data["patient_id"]:
            return str(data["patient_id"])
        if hasattr(doc, "reference") and doc.reference is not None:
            ref = doc.reference
            if hasattr(ref, "parent") and ref.parent is not None:
                parent_col = ref.parent
                if hasattr(parent_col, "parent") and parent_col.parent is not None:
                    return str(parent_col.parent.id)
            if hasattr(ref, "path") and ref.path:
                parts = ref.path.split("/")
                if len(parts) >= 2 and parts[0] == "users":
                    return str(parts[1])
        if hasattr(doc, "path") and doc.path:
            parts = doc.path.split("/")
            if len(parts) >= 2 and parts[0] == "users":
                return str(parts[1])
        return ""

    async def get_alert(self, alert_id: str) -> dict[str, Any] | None:
        doc_ref = self.db.collection("alerts").document(alert_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data


_medicine_repository: MedicineRepository | None = None


def get_medicine_repository() -> MedicineRepository:
    """Dependency provider for MedicineRepository."""
    global _medicine_repository
    if _medicine_repository is None:
        _medicine_repository = MedicineRepository()
    return _medicine_repository


def set_medicine_repository(repo: MedicineRepository | None) -> None:
    """Override MedicineRepository (e.g. for testing)."""
    global _medicine_repository
    _medicine_repository = repo
