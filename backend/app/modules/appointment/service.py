from datetime import date, datetime, timedelta
import logging
from typing import Any
import uuid

from fastapi import Depends

from app.core.datetime_utils import DHAKA_TZ, now_dhaka, to_iso_dhaka
from app.core.errors import AuthorizationError, NotFoundError, ValidationError
from app.core.security import User
from app.modules.appointment.repository import (
    AppointmentRepository,
    get_appointment_repository,
)
from app.modules.appointment.schemas import (
    AppointmentCreateRequest,
    VALID_FILTER_STATUSES,
    to_doctor_appointment_view,
    to_patient_appointment_view,
)
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import (
    NotificationService,
    get_notification_service,
)

logger = logging.getLogger(__name__)

MAX_ADVANCE_DAYS = 60
DEFAULT_LIST_LIMIT = 20
MAX_LIST_LIMIT = 50

_PUSH_TEMPLATES: dict[str, dict[str, tuple[str, str]]] = {
    "requested": {
        "en": (
            "New Appointment Request",
            "You have a new appointment request. Open ShebaBondhu to view details.",
        ),
        "bn": (
            "নতুন অ্যাপয়েন্টমেন্ট অনুরোধ",
            "আপনার একটি নতুন অ্যাপয়েন্টমেন্ট অনুরোধ এসেছে। বিস্তারিত দেখতে সেবাবন্ধু খুলুন।",
        ),
    },
    "confirmed": {
        "en": (
            "Appointment Confirmed",
            "Your appointment request has been confirmed. Open ShebaBondhu for details.",
        ),
        "bn": (
            "অ্যাপয়েন্টমেন্ট নিশ্চিত হয়েছে",
            "আপনার অ্যাপয়েন্টমেন্ট অনুরোধ নিশ্চিত করা হয়েছে। বিস্তারিত দেখতে সেবাবন্ধু খুলুন।",
        ),
    },
    "rejected": {
        "en": (
            "Appointment Update",
            "Your appointment request was declined. Open ShebaBondhu for details.",
        ),
        "bn": (
            "অ্যাপয়েন্টমেন্ট আপডেট",
            "আপনার অ্যাপয়েন্টমেন্ট অনুরোধ গ্রহণ করা হয়নি। বিস্তারিত দেখতে সেবাবন্ধু খুলুন।",
        ),
    },
    "cancelled": {
        "en": (
            "Appointment Cancelled",
            "An appointment has been cancelled. Open ShebaBondhu for details.",
        ),
        "bn": (
            "অ্যাপয়েন্টমেন্ট বাতিল হয়েছে",
            "একটি অ্যাপয়েন্টমেন্ট বাতিল করা হয়েছে। বিস্তারিত দেখতে সেবাবন্ধু খুলুন।",
        ),
    },
}


def _resolve_now_dhaka(now: datetime | None) -> datetime:
    if now is None:
        return now_dhaka()
    if now.tzinfo is None:
        return now.replace(tzinfo=DHAKA_TZ)
    return now.astimezone(DHAKA_TZ)


class AppointmentService:
    """Business logic for appointment lifecycle, visibility, and generic push notifications."""

    def __init__(
        self,
        repo: AppointmentRepository | None = None,
        user_repo: UserRepository | None = None,
        notification_service: NotificationService | None = None,
    ) -> None:
        self.repo = (
            get_appointment_repository()
            if repo is None or hasattr(repo, "dependency")
            else repo
        )
        self.user_repo = (
            get_user_repository()
            if user_repo is None or hasattr(user_repo, "dependency")
            else user_repo
        )
        self.notification_service = (
            get_notification_service()
            if notification_service is None or hasattr(notification_service, "dependency")
            else notification_service
        )

    async def _send_appointment_push(
        self,
        *,
        recipient_id: str,
        event: str,
        appointment_id: str,
    ) -> None:
        """
        Send a generic, localized push notification (no names, no reasons).
        Push failures are caught and logged without sensitive data, and never fail the request.
        """
        if not recipient_id:
            return
        try:
            recipient = await self.user_repo.get_by_uid(recipient_id)
            raw_lang = (recipient or {}).get("language") if isinstance(recipient, dict) else "en"
            lang = "bn" if str(raw_lang or "").strip().lower() == "bn" else "en"
            templates = _PUSH_TEMPLATES.get(event)
            if not templates:
                return
            title, body = templates[lang]
            msg = NotificationMessage(
                title=title,
                body=body,
                type="appointment",
                data={
                    "type": "appointment",
                    "appointment_id": appointment_id,
                },
            )
            await self.notification_service.notify(recipient_id, msg)
        except Exception as exc:
            logger.warning(
                "Appointment push failed for event=%s recipient=%s: %s",
                event,
                recipient_id,
                type(exc).__name__,
            )

    async def _serialize_for_user(
        self,
        doc: dict[str, Any],
        *,
        current_user: User,
        now_dt: datetime,
        patient_cache: dict[str, dict[str, Any] | None] | None = None,
        summary_last_viewed_at: str | None = None,
    ) -> dict[str, Any]:
        if current_user.role == "patient":
            language = getattr(current_user, "language", "en") or "en"
            return to_patient_appointment_view(
                doc,
                now_dt,
                language=language,
                summary_last_viewed_at=summary_last_viewed_at,
            )

        patient_id = str(doc.get("patient_id") or "")
        patient_doc: dict[str, Any] | None = None
        if patient_id:
            if patient_cache is not None and patient_id in patient_cache:
                patient_doc = patient_cache[patient_id]
            else:
                patient_doc = await self.user_repo.get_by_uid(patient_id)
                if patient_cache is not None:
                    patient_cache[patient_id] = patient_doc
        return to_doctor_appointment_view(doc, patient_doc, now_dt)

    async def create_appointment(
        self,
        patient: User,
        payload: AppointmentCreateRequest,
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        today_dhaka = now_dt.date()
        pref_date = date.fromisoformat(payload.preferred_date)

        if pref_date < today_dhaka:
            raise ValidationError(
                message="preferred_date cannot be in the past",
                error_code="VALIDATION_ERROR",
                details={"field": "preferred_date"},
            )
        if pref_date > today_dhaka + timedelta(days=MAX_ADVANCE_DAYS):
            raise ValidationError(
                message=f"preferred_date cannot be more than {MAX_ADVANCE_DAYS} days ahead",
                error_code="VALIDATION_ERROR",
                details={"field": "preferred_date"},
            )

        now_iso = to_iso_dhaka(now_dt)
        appt_id = f"appt-{uuid.uuid4().hex[:12]}"
        patient_name = getattr(patient, "name", None) or "Patient"

        initial_doc: dict[str, Any] = {
            "id": appt_id,
            "patient_id": patient.uid,
            "doctor_id": payload.doctor_id,
            "patient_name": patient_name,
            "doctor_name": "",
            "specialty": None,
            "specialty_other": None,
            "status": "requested",
            "preferred_date": payload.preferred_date,
            "preferred_time": payload.preferred_time,
            "scheduled_at": None,
            "reason": payload.reason,
            "allow_summary": bool(payload.allow_summary),
            "status_reason": None,
            "cancelled_by": None,
            "confirmed_at": None,
            "rejected_at": None,
            "cancelled_at": None,
            "completed_at": None,
            "status_history": [
                {"status": "requested", "at": now_iso, "by": "patient"}
            ],
            "created_at": now_iso,
            "updated_at": now_iso,
        }

        created = await self.repo.create_appointment_in_transaction(
            patient_id=patient.uid,
            doctor_id=payload.doctor_id,
            appointment_data=initial_doc,
            now_dt=now_dt,
        )

        await self._send_appointment_push(
            recipient_id=payload.doctor_id,
            event="requested",
            appointment_id=created["id"],
        )

        language = getattr(patient, "language", "en") or "en"
        return to_patient_appointment_view(created, now_dt, language=language)

    async def list_appointments(
        self,
        current_user: User,
        *,
        status: str | None = None,
        limit: int = DEFAULT_LIST_LIMIT,
        cursor: str | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)

        status_clean: str | None = None
        if status is not None:
            cleaned = status.strip().lower()
            if cleaned:
                if cleaned not in VALID_FILTER_STATUSES:
                    raise ValidationError(
                        message="Invalid status filter",
                        error_code="VALIDATION_ERROR",
                        details={"field": "status"},
                    )
                status_clean = cleaned

        if (
            isinstance(limit, bool)
            or not isinstance(limit, int)
            or limit < 1
            or limit > MAX_LIST_LIMIT
        ):
            raise ValidationError(
                message=f"limit must be between 1 and {MAX_LIST_LIMIT}",
                error_code="VALIDATION_ERROR",
                details={"field": "limit"},
            )

        role = str(current_user.role or "")
        docs, next_cursor = await self.repo.list_for_user(
            role=role,
            user_id=current_user.uid,
            status_filter=status_clean,
            limit=limit,
            cursor=cursor,
            now_dt=now_dt,
        )

        patient_cache: dict[str, dict[str, Any] | None] = {}
        serialized: list[dict[str, Any]] = []
        for doc in docs:
            serialized.append(
                await self._serialize_for_user(
                    doc,
                    current_user=current_user,
                    now_dt=now_dt,
                    patient_cache=patient_cache,
                )
            )
        return {
            "appointments": serialized,
            "next_cursor": next_cursor,
        }

    async def get_appointment(
        self,
        current_user: User,
        appointment_id: str,
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        doc = await self.repo.get_by_id(appointment_id)
        if doc is None:
            raise NotFoundError(
                message="Appointment not found",
                error_code="NOT_FOUND",
            )

        if current_user.role == "patient":
            if doc.get("patient_id") != current_user.uid:
                raise AuthorizationError(
                    message="Forbidden: you do not own this appointment",
                    error_code="FORBIDDEN",
                )
        elif current_user.role == "doctor":
            if doc.get("doctor_id") != current_user.uid:
                raise AuthorizationError(
                    message="Forbidden: you do not own this appointment",
                    error_code="FORBIDDEN",
                )
        else:
            raise AuthorizationError(
                message="Forbidden",
                error_code="FORBIDDEN",
            )

        summary_last_viewed_at: str | None = None
        if current_user.role == "patient":
            summary_last_viewed_at = await self.repo.get_latest_summary_access_at(
                appointment_id
            )

        return await self._serialize_for_user(
            doc,
            current_user=current_user,
            now_dt=now_dt,
            summary_last_viewed_at=summary_last_viewed_at,
        )

    async def confirm_appointment(
        self,
        doctor: User,
        appointment_id: str,
        *,
        scheduled_at: str | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        updated = await self.repo.transition_in_transaction(
            appointment_id=appointment_id,
            action="confirm",
            actor_uid=doctor.uid,
            actor_role="doctor",
            now_dt=now_dt,
            scheduled_at_input=scheduled_at,
        )
        await self._send_appointment_push(
            recipient_id=str(updated.get("patient_id") or ""),
            event="confirmed",
            appointment_id=updated["id"],
        )
        return await self._serialize_for_user(
            updated, current_user=doctor, now_dt=now_dt
        )

    async def reject_appointment(
        self,
        doctor: User,
        appointment_id: str,
        *,
        reason: str | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        updated = await self.repo.transition_in_transaction(
            appointment_id=appointment_id,
            action="reject",
            actor_uid=doctor.uid,
            actor_role="doctor",
            now_dt=now_dt,
            reason=reason,
        )
        await self._send_appointment_push(
            recipient_id=str(updated.get("patient_id") or ""),
            event="rejected",
            appointment_id=updated["id"],
        )
        return await self._serialize_for_user(
            updated, current_user=doctor, now_dt=now_dt
        )

    async def cancel_appointment(
        self,
        actor: User,
        appointment_id: str,
        *,
        reason: str | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        actor_role = str(actor.role or "")
        updated = await self.repo.transition_in_transaction(
            appointment_id=appointment_id,
            action="cancel",
            actor_uid=actor.uid,
            actor_role=actor_role,
            now_dt=now_dt,
            reason=reason,
        )
        recipient_id = (
            str(updated.get("doctor_id") or "")
            if actor_role == "patient"
            else str(updated.get("patient_id") or "")
        )
        await self._send_appointment_push(
            recipient_id=recipient_id,
            event="cancelled",
            appointment_id=updated["id"],
        )
        return await self._serialize_for_user(
            updated, current_user=actor, now_dt=now_dt
        )

    async def complete_appointment(
        self,
        doctor: User,
        appointment_id: str,
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        updated = await self.repo.transition_in_transaction(
            appointment_id=appointment_id,
            action="complete",
            actor_uid=doctor.uid,
            actor_role="doctor",
            now_dt=now_dt,
        )
        return await self._serialize_for_user(
            updated, current_user=doctor, now_dt=now_dt
        )

    async def update_summary_permission(
        self,
        patient: User,
        appointment_id: str,
        *,
        allow_summary: bool,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        updated = await self.repo.update_summary_permission_in_transaction(
            appointment_id=appointment_id,
            patient_id=patient.uid,
            allow_summary=allow_summary,
            now_dt=now_dt,
        )
        language = getattr(patient, "language", "en") or "en"
        return to_patient_appointment_view(updated, now_dt, language=language)


_appointment_service: AppointmentService | None = None


def get_appointment_service(
    repo: AppointmentRepository = Depends(get_appointment_repository),
    user_repo: UserRepository = Depends(get_user_repository),
    notification_service: NotificationService = Depends(get_notification_service),
) -> AppointmentService:
    """Dependency provider for AppointmentService."""
    global _appointment_service
    if _appointment_service is None:
        actual_repo = (
            get_appointment_repository() if hasattr(repo, "dependency") else repo
        )
        actual_user_repo = (
            get_user_repository() if hasattr(user_repo, "dependency") else user_repo
        )
        actual_notif = (
            get_notification_service()
            if hasattr(notification_service, "dependency")
            else notification_service
        )
        _appointment_service = AppointmentService(
            repo=actual_repo,
            user_repo=actual_user_repo,
            notification_service=actual_notif,
        )
    return _appointment_service


def set_appointment_service(service: AppointmentService | None) -> None:
    """Override AppointmentService (e.g. for testing)."""
    global _appointment_service
    _appointment_service = service
