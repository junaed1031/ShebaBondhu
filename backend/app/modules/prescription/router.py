from datetime import datetime
from typing import Any

from fastapi import APIRouter, Body, Depends, Query, status

from app.core.security import User, require_role
from app.modules.prescription.schemas import (
    PrescriptionConfirmRequest,
    PrescriptionConfirmResponse,
    PrescriptionCreateRequest,
    PrescriptionDeclineResponse,
    PrescriptionListResponse,
    PrescriptionResponse,
)
from app.modules.prescription.service import (
    PrescriptionService,
    get_prescription_service,
)

router = APIRouter(tags=["Prescriptions"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


@router.post(
    "/appointments/{appointment_id}/prescriptions",
    response_model=PrescriptionResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Share a text-only prescription for a confirmed or completed appointment (doctor only)",
)
async def create_prescription(
    appointment_id: str,
    payload: PrescriptionCreateRequest,
    current_user: User = Depends(require_role("doctor")),
    prescription_service: PrescriptionService = Depends(get_prescription_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    return await prescription_service.create_prescription(
        doctor=current_user,
        appointment_id=appointment_id,
        payload=payload,
        now=now,
    )


@router.get(
    "/prescriptions",
    response_model=PrescriptionListResponse,
    summary="List prescriptions for the authenticated patient or doctor",
)
async def list_prescriptions(
    status_filter: str | None = Query(
        default=None,
        alias="status",
        description="Optional status filter (sent|confirmed|declined)",
    ),
    limit: int = Query(default=20, ge=1, le=50, description="Max prescriptions per page"),
    cursor: str | None = Query(default=None, description="Pagination cursor (last prescription ID)"),
    current_user: User = Depends(require_role("patient", "doctor")),
    prescription_service: PrescriptionService = Depends(get_prescription_service),
) -> Any:
    return await prescription_service.list_prescriptions(
        current_user=current_user,
        status=status_filter,
        limit=limit,
        cursor=cursor,
    )


@router.get(
    "/prescriptions/{prescription_id}",
    response_model=PrescriptionResponse,
    summary="Get prescription detail and patient review data",
)
async def get_prescription(
    prescription_id: str,
    current_user: User = Depends(require_role("patient", "doctor")),
    prescription_service: PrescriptionService = Depends(get_prescription_service),
) -> Any:
    return await prescription_service.get_prescription(
        current_user=current_user,
        prescription_id=prescription_id,
    )


@router.post(
    "/prescriptions/{prescription_id}/confirm",
    response_model=PrescriptionConfirmResponse,
    summary="Confirm a prescription and add selected medicines via MedicineService (patient only)",
)
async def confirm_prescription(
    prescription_id: str,
    payload: PrescriptionConfirmRequest | None = Body(default=None),
    current_user: User = Depends(require_role("patient")),
    prescription_service: PrescriptionService = Depends(get_prescription_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    selected_item_ids = payload.selected_item_ids if payload is not None else None
    return await prescription_service.confirm_prescription(
        patient=current_user,
        prescription_id=prescription_id,
        selected_item_ids=selected_item_ids,
        now=now,
    )


@router.post(
    "/prescriptions/{prescription_id}/decline",
    response_model=PrescriptionDeclineResponse,
    summary="Decline a prescription without adding medicines (patient only)",
)
async def decline_prescription(
    prescription_id: str,
    current_user: User = Depends(require_role("patient")),
    prescription_service: PrescriptionService = Depends(get_prescription_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    return await prescription_service.decline_prescription(
        patient=current_user,
        prescription_id=prescription_id,
        now=now,
    )
