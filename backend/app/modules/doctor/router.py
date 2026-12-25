from typing import Any

from fastapi import APIRouter, Depends, Query

from app.agents.doctor_match import (
    DEFAULT_SUGGESTION_LIMIT,
    DoctorMatchService,
    get_doctor_match_service,
)
from app.core.security import User, require_role
from app.modules.doctor.schemas import (
    DoctorSearchResponse,
    DoctorSuggestionsResponse,
    PublicDoctorProfile,
)
from app.modules.doctor.service import DoctorService, get_doctor_service

router = APIRouter(prefix="/doctors", tags=["Doctors"])


@router.get(
    "/search",
    response_model=DoctorSearchResponse,
    summary="Search verified, active doctors",
)
async def search_doctors(
    specialty: str | None = Query(default=None, description="Specialty id filter"),
    city: str | None = Query(default=None, description="City filter (case-insensitive)"),
    area: str | None = Query(default=None, description="Area/locality filter (case-insensitive)"),
    name: str | None = Query(default=None, description="Doctor name prefix filter (case-insensitive)"),
    limit: int = Query(default=20, ge=1, le=50, description="Max doctors per page (1-50)"),
    cursor: str | None = Query(default=None, description="Pagination cursor (last doctor ID)"),
    current_user: User = Depends(require_role("patient", "guardian", "doctor")),
    doctor_service: DoctorService = Depends(get_doctor_service),
) -> Any:
    """Search active, approved doctors ordered alphabetically by name."""
    language = getattr(current_user, "language", "en") or "en"
    return await doctor_service.search_doctors(
        specialty=specialty,
        city=city,
        area=area,
        name=name,
        limit=limit,
        cursor=cursor,
        language=language,
    )


@router.get(
    "/suggestions",
    response_model=DoctorSuggestionsResponse,
    summary="Get deterministic doctor suggestions for the authenticated patient (no LLM)",
)
async def get_doctor_suggestions(
    current_user: User = Depends(require_role("patient")),
    doctor_match_service: DoctorMatchService = Depends(get_doctor_match_service),
) -> Any:
    """
    Return up to 5 approved, active doctors matched deterministically from the
    patient's latest yellow/green triage reason code, recorded conditions, and city.
    No LLM call is made.
    """
    language = getattr(current_user, "language", "en") or "en"
    return await doctor_match_service.suggest_for_patient(
        user_id=current_user.uid,
        user_doc=current_user.__dict__,
        limit=DEFAULT_SUGGESTION_LIMIT,
        language=language,
    )


@router.get(
    "/{doctor_id}",
    response_model=PublicDoctorProfile,
    summary="Get public profile of an approved, active doctor",
)
async def get_doctor_profile(
    doctor_id: str,
    current_user: User = Depends(require_role("patient", "guardian", "doctor")),
    doctor_service: DoctorService = Depends(get_doctor_service),
) -> Any:
    """Return the public allowlisted profile for an approved, active doctor; 404 otherwise."""
    language = getattr(current_user, "language", "en") or "en"
    return await doctor_service.get_public_profile(doctor_id, language=language)
