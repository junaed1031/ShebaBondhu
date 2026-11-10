import logging
from typing import Any

from fastapi import APIRouter, Depends, status

from app.core.security import User, require_role
from app.modules.guardian.schemas import (
    ConnectRequest,
    GuardianLinkResponse,
    InviteCodeResponse,
    LinkActionRequest,
    MyGuardiansResponse,
    MyPatientsResponse,
    RevokeResponse,
)
from app.modules.guardian.service import GuardianService, get_guardian_service

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/guardian", tags=["Guardian"])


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
) -> MyPatientsResponse:
    """List connected and pending patients. Returns only allowed fields."""
    return await service.list_my_patients(guardian=current_user)

