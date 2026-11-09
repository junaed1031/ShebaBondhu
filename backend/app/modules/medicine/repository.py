from typing import Any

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
