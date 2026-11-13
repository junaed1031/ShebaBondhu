from datetime import timedelta
import logging
import secrets
from typing import Any
import uuid

from fastapi import Depends

from app.core.datetime_utils import now_dhaka, to_iso_dhaka
from app.core.errors import (
    AuthenticationError,
    AuthorizationError,
    NotFoundError,
    RateLimitError,
    ShebaBondhuError,
    ValidationError,
)
from app.core.security import User
from app.modules.guardian.repository import (
    GuardianRepository,
    get_guardian_repository,
    parse_iso_ts,
)
from app.modules.guardian.schemas import (
    GuardianLinkItem,
    GuardianLinkResponse,
    InviteCodeResponse,
    MyGuardiansResponse,
    MyPatientsResponse,
    RevokeResponse,
)
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import (
    NotificationService,
    get_notification_service,
)

logger = logging.getLogger(__name__)

# Character set excluding 0, O, 1, I
INVITE_CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"


class GuardianService:
    def __init__(
        self,
        repo: GuardianRepository | None = None,
        notification_service: NotificationService | None = None,
    ) -> None:
        self.repo = repo or get_guardian_repository()
        self.notification_service = notification_service or get_notification_service()

    async def generate_invite_code(self, patient: User) -> InviteCodeResponse:
        """
        Generate random 8-character invite code for patient.
        Expires in 48 hours. Invalidates any existing active code.
        """
        # Invalidate any previously generated active codes for this patient
        await self.repo.invalidate_patient_codes(patient.uid)

        # Generate 8 random characters using secrets module
        code = "".join(secrets.choice(INVITE_CODE_ALPHABET) for _ in range(8))
        expires_at = to_iso_dhaka(now_dhaka() + timedelta(hours=48))
        patient_name = getattr(patient, "name", None) or "Patient"

        created = await self.repo.create_invite_code(
            code=code,
            patient_id=patient.uid,
            patient_name=patient_name,
            expires_at=expires_at,
        )
        return InviteCodeResponse(code=created["code"], expires_at=created["expires_at"])

    async def connect_with_code(self, guardian: User, invite_code: str) -> GuardianLinkResponse:
        """
        Guardian uses invite code to request connection with patient.
        Creates pending guardian_link and sends push notification to patient.
        Rate limited: at most 5 failed attempts per hour per guardian stored in Firestore.
        """
        # 1. Check rate limit
        allowed = await self.repo.check_connect_rate_limit(guardian.uid)
        if not allowed:
            raise RateLimitError(
                message="Rate limit exceeded: at most 5 failed connect attempts per hour allowed.",
                error_code="RATE_LIMITED",
            )

        code_normalized = invite_code.strip().upper()
        code_doc = await self.repo.get_invite_code(code_normalized)

        # 2. Check code exists
        if not code_doc:
            await self.repo.record_failed_connect_attempt(guardian.uid)
            raise NotFoundError(
                message="Invite code not found or invalid",
                error_code="CODE_NOT_FOUND",
            )

        # 3. Check single-use / already used
        if code_doc.get("used", False):
            await self.repo.record_failed_connect_attempt(guardian.uid)
            raise NotFoundError(
                message="Invite code has already been used",
                error_code="CODE_NOT_FOUND",
            )

        # 4. Check expired
        expires_str = code_doc.get("expires_at")
        if expires_str:
            exp_dt = parse_iso_ts(expires_str)
            if exp_dt and now_dhaka() > exp_dt:
                await self.repo.record_failed_connect_attempt(guardian.uid)
                raise NotFoundError(
                    message="Invite code has expired",
                    error_code="CODE_NOT_FOUND",
                )

        patient_id = code_doc.get("patient_id")
        if not patient_id:
            await self.repo.record_failed_connect_attempt(guardian.uid)
            raise NotFoundError(
                message="Invite code has no associated patient",
                error_code="CODE_NOT_FOUND",
            )

        # 5. Prevent connecting to yourself
        if patient_id == guardian.uid:
            await self.repo.record_failed_connect_attempt(guardian.uid)
            raise ValidationError(
                message="Cannot connect to yourself as a guardian",
                error_code="CANNOT_CONNECT_TO_SELF",
                status_code=400,
            )

        # 6. Prevent duplicates (existing pending or active link)
        existing = await self.repo.find_existing_active_or_pending_link(
            guardian_id=guardian.uid,
            patient_id=patient_id,
        )
        if existing:
            await self.repo.record_failed_connect_attempt(guardian.uid)
            raise ShebaBondhuError(
                message="A guardian link between these users already exists",
                error_code="ALREADY_CONNECTED",
                status_code=409,
            )

        # 7. Mark code as used
        await self.repo.mark_code_used(code_normalized, used_by=guardian.uid)

        # 8. Create pending guardian link
        now_iso = to_iso_dhaka(now_dhaka())
        link_id = f"link-{uuid.uuid4().hex[:12]}"
        guardian_name = getattr(guardian, "name", None) or "Guardian"
        patient_name = code_doc.get("patient_name") or "Patient"

        link_data = {
            "id": link_id,
            "guardian_id": guardian.uid,
            "patient_id": patient_id,
            "guardian_name": guardian_name,
            "patient_name": patient_name,
            "status": "pending",
            "requested_at": now_iso,
            "created_at": now_iso,
            "accepted_at": None,
            "revoked_at": None,
            "declined_at": None,
        }
        created = await self.repo.create_link(link_data)

        # 9. Send FCM push to patient ("<guardian name> wants to connect as your guardian")
        push_msg = NotificationMessage(
            title="Guardian Connection Request",
            body=f"{guardian_name} wants to connect as your guardian",
            type="guardian_request",
            link_id=link_id,
        )
        try:
            await self.notification_service.notify(patient_id, push_msg)
        except Exception as exc:
            logger.warning("FCM push failed for patient %s: %s", patient_id, type(exc).__name__)

        return GuardianLinkResponse(**created)

    async def update_link_status(
        self, patient: User, link_id: str, action: str
    ) -> GuardianLinkResponse:
        """
        Patient accepts or declines pending guardian link.
        """
        link = await self.repo.get_by_id(link_id)
        if not link:
            raise NotFoundError(message="Guardian link not found", error_code="NOT_FOUND")

        # Patient only, only for links where caller is the patient
        if link.get("patient_id") != patient.uid:
            raise AuthorizationError(
                message="Forbidden: only the patient named in the link can accept or decline it",
                error_code="FORBIDDEN",
            )

        if link.get("status") != "pending":
            raise ShebaBondhuError(
                message=f"Cannot update link in '{link.get('status')}' status",
                error_code="INVALID_STATE",
                status_code=400,
            )

        now_iso = to_iso_dhaka(now_dhaka())
        patient_name = getattr(patient, "name", None) or link.get("patient_name") or "Patient"
        guardian_id = link.get("guardian_id", "")

        if action == "accept":
            updates = {
                "status": "active",
                "accepted_at": now_iso,
            }
            updated = await self.repo.update_link(link_id, updates)
            # Push to guardian
            push_msg = NotificationMessage(
                title="Guardian Request Accepted",
                body=f"{patient_name} accepted your guardian request",
                type="guardian_accepted",
                link_id=link_id,
            )
            try:
                await self.notification_service.notify(guardian_id, push_msg)
            except Exception as exc:
                logger.warning("FCM push failed for guardian %s: %s", guardian_id, type(exc).__name__)
            return GuardianLinkResponse(**updated)

        elif action == "decline":
            updates = {
                "status": "declined",
                "declined_at": now_iso,
            }
            updated = await self.repo.update_link(link_id, updates)
            # Push to guardian
            push_msg = NotificationMessage(
                title="Guardian Request Declined",
                body=f"{patient_name} declined your guardian request",
                type="guardian_declined",
                link_id=link_id,
            )
            try:
                await self.notification_service.notify(guardian_id, push_msg)
            except Exception as exc:
                logger.warning("FCM push failed for guardian %s: %s", guardian_id, type(exc).__name__)
            return GuardianLinkResponse(**updated)

        else:
            raise ValidationError(
                message="Action must be 'accept' or 'decline'",
                error_code="VALIDATION_ERROR",
            )

    async def revoke_link(self, user: User, link_id: str) -> RevokeResponse:
        """
        Patient can revoke any of their own links; guardian can remove themselves.
        Record remains in Firestore with status 'revoked'.
        The other party receives an FCM push.
        """
        link = await self.repo.get_by_id(link_id)
        if not link:
            raise NotFoundError(message="Guardian link not found", error_code="NOT_FOUND")

        patient_id = link.get("patient_id")
        guardian_id = link.get("guardian_id")

        is_patient = (patient_id == user.uid)
        is_guardian = (guardian_id == user.uid)

        if not (is_patient or is_guardian):
            raise AuthorizationError(
                message="Forbidden: you are not authorized to revoke this link",
                error_code="FORBIDDEN",
            )

        now_iso = to_iso_dhaka(now_dhaka())
        updates = {
            "status": "revoked",
            "revoked_at": now_iso,
        }
        await self.repo.update_link(link_id, updates)

        # Notify the other party
        recipient_id = guardian_id if is_patient else patient_id
        caller_name = getattr(user, "name", None) or ("Patient" if is_patient else "Guardian")
        if recipient_id:
            push_msg = NotificationMessage(
                title="Guardian Connection Revoked",
                body=f"{caller_name} disconnected the guardian connection",
                type="guardian_revoked",
                link_id=link_id,
            )
            try:
                await self.notification_service.notify(recipient_id, push_msg)
            except Exception as exc:
                logger.warning("FCM push failed for recipient %s: %s", recipient_id, type(exc).__name__)

        return RevokeResponse(id=link_id, status="revoked")

    async def list_my_guardians(self, patient: User) -> MyGuardiansResponse:
        """
        List guardian links for authenticated patient.
        Returns ONLY explicit allowlist of fields: id, name, status, created_at.
        No health data.
        """
        links = await self.repo.list_for_patient(patient.uid)
        items: list[GuardianLinkItem] = []
        for l in links:
            items.append(
                GuardianLinkItem(
                    id=l["id"],
                    name=l.get("guardian_name") or "Guardian",
                    status=l["status"],
                    created_at=l.get("created_at") or l.get("requested_at") or "",
                )
            )
        return MyGuardiansResponse(guardians=items)

    async def list_my_patients(self, guardian: User) -> MyPatientsResponse:
        """
        List patient links for authenticated guardian.
        Returns ONLY explicit allowlist of fields: id, name, status, created_at.
        No health data.
        """
        links = await self.repo.list_for_guardian(guardian.uid)
        items: list[GuardianLinkItem] = []
        for l in links:
            items.append(
                GuardianLinkItem(
                    id=l["id"],
                    name=l.get("patient_name") or "Patient",
                    status=l["status"],
                    created_at=l.get("created_at") or l.get("requested_at") or "",
                )
            )
        return MyPatientsResponse(patients=items)


_guardian_service: GuardianService | None = None


def get_guardian_service(
    repo: GuardianRepository = Depends(get_guardian_repository),
    notification_service: NotificationService = Depends(get_notification_service),
) -> GuardianService:
    """Dependency provider for GuardianService."""
    global _guardian_service
    if _guardian_service is None:
        _guardian_service = GuardianService(repo=repo, notification_service=notification_service)
    return _guardian_service


def set_guardian_service(svc: GuardianService | None) -> None:
    """Override GuardianService (e.g. for testing)."""
    global _guardian_service
    _guardian_service = svc

