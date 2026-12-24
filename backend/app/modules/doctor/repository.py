from typing import Any

from google.cloud.firestore_v1.base_query import FieldFilter

from app.core.errors import ValidationError
from app.core.firebase import get_firestore_client


def _clean_optional_filter(value: str | None) -> str | None:
    if not isinstance(value, str):
        return None
    cleaned = value.strip().lower()
    return cleaned or None


def is_publicly_visible_doctor(doc: dict[str, Any]) -> bool:
    """Only active doctors with verification_status == 'approved' are publicly visible."""
    return (
        doc.get("role") == "doctor"
        and doc.get("verification_status") == "approved"
        and doc.get("is_active") is True
    )


class DoctorRepository:
    """Repository for querying approved doctor documents in the users collection."""

    def __init__(self, db: Any = None) -> None:
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    async def search_approved_doctors(
        self,
        *,
        specialty: str | None = None,
        city: str | None = None,
        area: str | None = None,
        name: str | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> tuple[list[dict[str, Any]], str | None]:
        """
        Query active, approved doctors ordered by lower-case name with optional
        specialty (id), city, area, and name prefix filters plus cursor pagination.
        """
        query = (
            self.db.collection("users")
            .where(filter=FieldFilter("role", "==", "doctor"))
            .where(filter=FieldFilter("verification_status", "==", "approved"))
            .where(filter=FieldFilter("is_active", "==", True))
        )
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        specialty_norm = _clean_optional_filter(specialty)
        city_norm = _clean_optional_filter(city)
        area_norm = _clean_optional_filter(area)
        name_norm = _clean_optional_filter(name)

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            if not is_publicly_visible_doctor(data):
                continue

            if specialty_norm is not None:
                doc_spec = str(data.get("specialty") or "").strip().lower()
                if doc_spec != specialty_norm:
                    continue

            if city_norm is not None:
                doc_city = str(data.get("city") or "").strip().lower()
                if doc_city != city_norm:
                    continue

            if area_norm is not None:
                doc_area = str(data.get("area") or "").strip().lower()
                if doc_area != area_norm:
                    continue

            doc_name_lower = str(
                data.get("name_lower") or data.get("name") or ""
            ).strip().lower()
            if name_norm is not None and not doc_name_lower.startswith(name_norm):
                continue

            items.append(data)

        items.sort(
            key=lambda d: (
                str(d.get("name_lower") or d.get("name") or "").strip().lower(),
                str(d.get("id") or ""),
            )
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

    async def list_approved_doctors_by_specialties(
        self,
        specialty_ids: list[str],
    ) -> list[dict[str, Any]]:
        """
        Return all active, approved doctors whose specialty id is in specialty_ids.
        Reuses the existing 3-equality query shape indexed in firestore.indexes.json.
        """
        specialty_set = {
            s.strip().lower()
            for s in specialty_ids
            if isinstance(s, str) and s.strip()
        }
        if not specialty_set:
            return []

        query = (
            self.db.collection("users")
            .where(filter=FieldFilter("role", "==", "doctor"))
            .where(filter=FieldFilter("verification_status", "==", "approved"))
            .where(filter=FieldFilter("is_active", "==", True))
        )
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            if not is_publicly_visible_doctor(data):
                continue
            doc_spec = str(data.get("specialty") or "").strip().lower()
            if doc_spec in specialty_set:
                items.append(data)
        return items

    async def get_approved_doctor_by_id(self, doctor_id: str) -> dict[str, Any] | None:
        """Fetch a single doctor document by ID only if active and approved."""
        doc_ref = self.db.collection("users").document(doctor_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        if not is_publicly_visible_doctor(data):
            return None
        return data


_doctor_repository: DoctorRepository | None = None


def get_doctor_repository() -> DoctorRepository:
    """Dependency provider for DoctorRepository."""
    global _doctor_repository
    if _doctor_repository is None:
        _doctor_repository = DoctorRepository()
    return _doctor_repository


def set_doctor_repository(repo: DoctorRepository | None) -> None:
    """Override DoctorRepository (e.g. for testing)."""
    global _doctor_repository
    _doctor_repository = repo
