from typing import Any

from app.core.errors import NotFoundError, ValidationError
from app.modules.doctor.repository import DoctorRepository, get_doctor_repository
from app.modules.doctor.schemas import to_public_doctor_profile

DEFAULT_SEARCH_LIMIT = 20
MAX_SEARCH_LIMIT = 50


class DoctorService:
    """Business logic for doctor search and public doctor profiles."""

    def __init__(self, doctor_repo: DoctorRepository | None = None) -> None:
        self.doctor_repo = (
            get_doctor_repository()
            if doctor_repo is None or hasattr(doctor_repo, "dependency")
            else doctor_repo
        )

    async def search_doctors(
        self,
        *,
        specialty: str | None = None,
        city: str | None = None,
        area: str | None = None,
        name: str | None = None,
        limit: int = DEFAULT_SEARCH_LIMIT,
        cursor: str | None = None,
        language: str | None = "en",
    ) -> dict[str, Any]:
        if isinstance(limit, bool) or not isinstance(limit, int) or limit < 1 or limit > MAX_SEARCH_LIMIT:
            raise ValidationError(
                message=f"limit must be between 1 and {MAX_SEARCH_LIMIT}",
                details={"field": "limit"},
            )

        docs, next_cursor = await self.doctor_repo.search_approved_doctors(
            specialty=specialty,
            city=city,
            area=area,
            name=name,
            limit=limit,
            cursor=cursor,
        )
        return {
            "doctors": [
                to_public_doctor_profile(doc, language=language) for doc in docs
            ],
            "next_cursor": next_cursor,
        }

    async def get_public_profile(
        self,
        doctor_id: str,
        *,
        language: str | None = "en",
    ) -> dict[str, Any]:
        cleaned_id = doctor_id.strip() if isinstance(doctor_id, str) else ""
        if not cleaned_id:
            raise NotFoundError(
                message="Doctor not found",
                error_code="NOT_FOUND",
            )
        doc = await self.doctor_repo.get_approved_doctor_by_id(cleaned_id)
        if doc is None:
            raise NotFoundError(
                message="Doctor not found",
                error_code="NOT_FOUND",
            )
        return to_public_doctor_profile(doc, language=language)


_doctor_service: DoctorService | None = None


def get_doctor_service() -> DoctorService:
    """Dependency provider for DoctorService."""
    global _doctor_service
    if _doctor_service is None:
        _doctor_service = DoctorService()
    return _doctor_service


def set_doctor_service(service: DoctorService | None) -> None:
    """Override DoctorService (e.g. for testing)."""
    global _doctor_service
    _doctor_service = service
