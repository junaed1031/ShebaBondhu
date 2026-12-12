from datetime import datetime
from typing import Any

from fastapi import APIRouter, Body, Depends, Query, status

from app.core.security import User, require_role
from app.modules.appointment.schemas import (
    AppointmentCreateRequest,
    AppointmentListResponse,
    ConfirmAppointmentRequest,
    DoctorAppointmentView,
    PatientAppointmentView,
    ReasonOptionalRequest,
    SummaryPermissionRequest,
)
from app.modules.appointment.service import (
    AppointmentService,
    get_appointment_service,
)

router = APIRouter(prefix="/appointments", tags=["Appointments"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


@router.post(
    "",
    response_model=PatientAppointmentView,
    status_code=status.HTTP_201_CREATED,
    summary="Request an appointment with an approved doctor",
)
async def create_appointment(
    payload: AppointmentCreateRequest,
    current_user: User = Depends(require_role("patient")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    return await appointment_service.create_appointment(
        patient=current_user,
        payload=payload,
        now=now,
    )


@router.get(
    "",
    response_model=AppointmentListResponse,
    summary="List appointments for the authenticated patient or doctor",
)
async def list_appointments(
    status_filter: str | None = Query(
        default=None,
        alias="status",
        description="Optional status filter (requested|confirmed|rejected|cancelled|completed|expired)",
    ),
    limit: int = Query(default=20, ge=1, le=50, description="Max appointments per page"),
    cursor: str | None = Query(default=None, description="Pagination cursor (last appointment ID)"),
    current_user: User = Depends(require_role("patient", "doctor")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    return await appointment_service.list_appointments(
        current_user=current_user,
        status=status_filter,
        limit=limit,
        cursor=cursor,
        now=now,
    )


@router.get(
    "/{appointment_id}",
    response_model=PatientAppointmentView | DoctorAppointmentView,
    summary="Get a single appointment detail",
)
async def get_appointment(
    appointment_id: str,
    current_user: User = Depends(require_role("patient", "doctor")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    return await appointment_service.get_appointment(
        current_user=current_user,
        appointment_id=appointment_id,
        now=now,
    )


@router.post(
    "/{appointment_id}/confirm",
    response_model=DoctorAppointmentView,
    summary="Confirm a requested appointment (assigned approved doctor only)",
)
async def confirm_appointment(
    appointment_id: str,
    payload: ConfirmAppointmentRequest | None = Body(default=None),
    current_user: User = Depends(require_role("doctor")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    scheduled_at = payload.scheduled_at if payload is not None else None
    return await appointment_service.confirm_appointment(
        doctor=current_user,
        appointment_id=appointment_id,
        scheduled_at=scheduled_at,
        now=now,
    )


@router.post(
    "/{appointment_id}/reject",
    response_model=DoctorAppointmentView,
    summary="Reject a requested appointment (assigned doctor only)",
)
async def reject_appointment(
    appointment_id: str,
    payload: ReasonOptionalRequest | None = Body(default=None),
    current_user: User = Depends(require_role("doctor")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    reason = payload.reason if payload is not None else None
    return await appointment_service.reject_appointment(
        doctor=current_user,
        appointment_id=appointment_id,
        reason=reason,
        now=now,
    )


@router.post(
    "/{appointment_id}/cancel",
    response_model=PatientAppointmentView | DoctorAppointmentView,
    summary="Cancel an appointment (patient from requested/confirmed; doctor from confirmed)",
)
async def cancel_appointment(
    appointment_id: str,
    payload: ReasonOptionalRequest | None = Body(default=None),
    current_user: User = Depends(require_role("patient", "doctor")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    reason = payload.reason if payload is not None else None
    return await appointment_service.cancel_appointment(
        actor=current_user,
        appointment_id=appointment_id,
        reason=reason,
        now=now,
    )


@router.post(
    "/{appointment_id}/complete",
    response_model=DoctorAppointmentView,
    summary="Mark a confirmed appointment completed after its scheduled time",
)
async def complete_appointment(
    appointment_id: str,
    current_user: User = Depends(require_role("doctor")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    return await appointment_service.complete_appointment(
        doctor=current_user,
        appointment_id=appointment_id,
        now=now,
    )


@router.patch(
    "/{appointment_id}/summary-permission",
    response_model=PatientAppointmentView,
    summary="Toggle allow_summary on an open appointment (patient only)",
)
async def update_summary_permission(
    appointment_id: str,
    payload: SummaryPermissionRequest,
    current_user: User = Depends(require_role("patient")),
    appointment_service: AppointmentService = Depends(get_appointment_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    return await appointment_service.update_summary_permission(
        patient=current_user,
        appointment_id=appointment_id,
        allow_summary=payload.allow_summary,
        now=now,
    )
