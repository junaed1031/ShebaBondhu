from datetime import datetime
import logging
from typing import Any, Literal

from fastapi import APIRouter, Depends, Query, status

from app.core.security import User, require_role
from app.modules.guardian.schemas import (
    ConnectRequest,
    GuardianAlertsResponse,
    GuardianLinkResponse,
    GuardianPatientStatusResponse,
    GuardianReadingsResponse,
    InviteCodeResponse,
    LinkActionRequest,
    MyGuardiansResponse,
    MyPatientsResponse,
    RevokeResponse,
)
from app.modules.guardian.service import (
    GuardianService,
    get_guardian_service,
    require_active_guardian_link,
)

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/guardian", tags=["Guardian"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


@router.post(
    "/invite",
    response_model=InviteCodeResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Generate guardian invite code (patient only)",
)
@router.post(
    "/invite-code",
    response_model=InviteCodeResponse,
    status_code=status.HTTP_201_CREATED,
    include_in_schema=False,
)
async def generate_invite_code(
    current_user: User = Depends(require_role("patient")),
    service: GuardianService = Depends(get_guardian_service),
) -> InviteCodeResponse:
    """Generate a random 8-character invite code valid for 48 hours."""
    return await service.generate_invite_code(patient=current_user)


@router.post(
    "/connect",
    response_model=GuardianLinkResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Connect with patient using invite code (guardian only)",
)
async def connect_with_code(
    body: ConnectRequest,
    current_user: User = Depends(require_role("guardian")),
    service: GuardianService = Depends(get_guardian_service),
) -> GuardianLinkResponse:
    """Guardian connects with patient using single-use invite code."""
    return await service.connect_with_code(guardian=current_user, invite_code=body.invite_code or "")


@router.patch(
    "/links/{link_id}",
    response_model=GuardianLinkResponse,
    status_code=status.HTTP_200_OK,
    summary="Accept or decline pending guardian link (patient only)",
)
async def update_link_status(
    link_id: str,
    body: LinkActionRequest,
    current_user: User = Depends(require_role("patient")),
    service: GuardianService = Depends(get_guardian_service),
) -> GuardianLinkResponse:
    """Patient accepts or declines a pending guardian request."""
    return await service.update_link_status(
        patient=current_user,
        link_id=link_id,
        action=body.action,
    )


@router.delete(
    "/links/{link_id}",
    response_model=RevokeResponse,
    status_code=status.HTTP_200_OK,
    summary="Revoke guardian link (patient or guardian)",
)
async def revoke_link(
    link_id: str,
    current_user: User = Depends(require_role("patient", "guardian")),
    service: GuardianService = Depends(get_guardian_service),
) -> RevokeResponse:
    """Patient revokes guardian access or guardian removes themselves."""
    return await service.revoke_link(user=current_user, link_id=link_id)


@router.get(
    "/my-guardians",
    response_model=MyGuardiansResponse,
    status_code=status.HTTP_200_OK,
    summary="List guardians for authenticated patient",
)
async def list_my_guardians(
    current_user: User = Depends(require_role("patient")),
    service: GuardianService = Depends(get_guardian_service),
) -> MyGuardiansResponse:
    """List connected and pending guardians. Returns only allowed fields."""
    return await service.list_my_guardians(patient=current_user)


@router.get(
    "/my-patients",
    response_model=MyPatientsResponse,
    status_code=status.HTTP_200_OK,
    summary="List patients for authenticated guardian",
)
async def list_my_patients(
    current_user: User = Depends(require_role("guardian")),
    service: GuardianService = Depends(get_guardian_service),
    now: datetime | None = Depends(get_now),
) -> MyPatientsResponse:
    """List connected and pending patients with today_status. Returns only allowed fields."""
    return await service.list_my_patients(guardian=current_user, now=now)


@router.get(
    "/patients/{patient_id}/status",
    response_model=GuardianPatientStatusResponse,
    status_code=status.HTTP_200_OK,
    summary="Get patient status dashboard (guardian only, active link required)",
)
async def get_patient_status(
    patient_id: str,
    link: dict[str, Any] = Depends(require_active_guardian_link),
    service: GuardianService = Depends(get_guardian_service),
    now: datetime | None = Depends(get_now),
) -> GuardianPatientStatusResponse:
    """Return today's adherence, doses, latest readings, weekly adherence, and WhatsApp URL."""
    return await service.get_patient_status(link=link, patient_id=patient_id, now=now)


@router.get(
    "/patients/{patient_id}/readings",
    response_model=GuardianReadingsResponse,
    status_code=status.HTTP_200_OK,
    summary="Get patient readings and trend (guardian only, active link required)",
)
async def get_patient_readings(
    patient_id: str,
    type: Literal["sugar", "bp"] | None = Query(
        default=None, description="Filter by reading type ('sugar' or 'bp')"
    ),
    days: int = Query(
        default=7, ge=1, le=90, description="Lookback window in days (default 7, max 90)"
    ),
    link: dict[str, Any] = Depends(require_active_guardian_link),
    service: GuardianService = Depends(get_guardian_service),
    now: datetime | None = Depends(get_now),
) -> GuardianReadingsResponse:
    """Return readings and trend summary for an actively linked patient."""
    return await service.get_patient_readings(
        patient_id=patient_id,
        reading_type=type,
        days=days,
        now=now,
    )


@router.get(
    "/alerts",
    response_model=GuardianAlertsResponse,
    status_code=status.HTTP_200_OK,
    summary="Get alert history for a linked patient (guardian only)",
)
async def get_patient_alerts(
    patient_id: str = Query(..., min_length=1, description="Linked patient UID"),
    limit: int = Query(default=20, ge=1, le=100, description="Max alerts per page"),
    cursor: str | None = Query(default=None, description="Pagination cursor (last alert ID)"),
    link: dict[str, Any] = Depends(require_active_guardian_link),
    service: GuardianService = Depends(get_guardian_service),
) -> GuardianAlertsResponse:
    """List alert history for an actively linked patient, newest first."""
    return await service.get_patient_alerts(
        link=link,
        patient_id=patient_id,
        limit=limit,
        cursor=cursor,
    )

