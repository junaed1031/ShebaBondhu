from datetime import date, datetime, timedelta
import logging
from typing import Any
import uuid

from fastapi import Depends

from app.agents.interactions import find_interactions, interaction_disclaimer
from app.agents.medicine_reads import is_english
from app.agents.safety_rules import normalize_text
from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.errors import (
    AuthorizationError,
    ConflictError,
    NotFoundError,
    ValidationError,
)
from app.core.security import User
from app.modules.appointment.repository import (
    AppointmentRepository,
    get_appointment_repository,
)
from app.modules.appointment.schemas import compute_effective_status
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.medicine.schemas import MedicineCreate
from app.modules.medicine.service import MedicineService, get_medicine_service
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import (
    NotificationService,
    get_notification_service,
)
from app.modules.prescription.repository import (
    PrescriptionRepository,
    get_prescription_repository,
)
from app.modules.prescription.schemas import (
    PrescriptionCreateRequest,
    VALID_PRESCRIPTION_STATUSES,
    prescription_disclaimer,
    resolve_schedule_from_item,
)

logger = logging.getLogger(__name__)

DEFAULT_LIST_LIMIT = 20
MAX_LIST_LIMIT = 50

_PUSH_TEMPLATES: dict[str, dict[str, tuple[str, str]]] = {
    "prescription_sent": {
        "en": (
            "New Medicine List Shared",
            "Your doctor shared a medicine list for you. Open ShebaBondhu to review and confirm.",
        ),
        "bn": (
            "নতুন ওষুধের তালিকা পাঠানো হয়েছে",
            "আপনার ডাক্তার একটি ওষুধের তালিকা শেয়ার করেছেন। পর্যালোচনা ও নিশ্চিত করতে সেবাবন্ধু খুলুন।",
        ),
    },
    "prescription_confirmed": {
        "en": (
            "Medicine List Confirmed",
            "Your patient has reviewed and confirmed the shared medicine list.",
        ),
        "bn": (
            "ওষুধের তালিকা নিশ্চিত হয়েছে",
            "আপনার রোগী শেয়ার করা ওষুধের তালিকা পর্যালোচনা করে নিশ্চিত করেছেন।",
        ),
    },
    "prescription_declined": {
        "en": (
            "Medicine List Declined",
            "Your patient declined the shared medicine list. Open ShebaBondhu for details.",
        ),
        "bn": (
            "ওষুধের তালিকা প্রত্যাখ্যান করা হয়েছে",
            "আপনার রোগী শেয়ার করা ওষুধের তালিকা গ্রহণ করেননি। বিস্তারিত দেখতে সেবাবন্ধু খুলুন।",
        ),
    },
}


def _resolve_now_dhaka(now: datetime | None) -> datetime:
    if now is None:
        return now_dhaka()
    if now.tzinfo is None:
        return now.replace(tzinfo=DHAKA_TZ)
    return now.astimezone(DHAKA_TZ)


def _combine_instructions(
    instructions: str | None,
    extra_note: str | None,
) -> str | None:
    clean_instr = instructions.strip() if isinstance(instructions, str) and instructions.strip() else None
    clean_extra = extra_note.strip() if isinstance(extra_note, str) and extra_note.strip() else None
    if clean_instr and clean_extra:
        if clean_extra.lower() in clean_instr.lower():
            return clean_instr
        return f"{clean_instr} ({clean_extra})"
    return clean_instr or clean_extra


def _interaction_note_text(match: Any, language: str | None) -> str:
    en = is_english(language)
    if en:
        return (
            match.note_en
            or match.note_bn
            or (
                f"Please confirm with your doctor or pharmacist before taking "
                f"{match.asked_name} together with {match.active_medicine_name}."
            )
        )
    return (
        match.note_bn
        or match.note_en
        or (
            f"{match.asked_name} এবং {match.active_medicine_name} একসাথে খাওয়ার আগে "
            f"ডাক্তার বা ফার্মাসিস্টের পরামর্শ নিন।"
        )
    )


class PrescriptionService:
    """Business logic for doctor-shared prescriptions, verified interaction review, and patient confirmation."""

    def __init__(
        self,
        repo: PrescriptionRepository | None = None,
        appointment_repo: AppointmentRepository | None = None,
        medicine_service: MedicineService | None = None,
        user_repo: UserRepository | None = None,
        notification_service: NotificationService | None = None,
    ) -> None:
        self.repo = (
            get_prescription_repository()
            if repo is None or hasattr(repo, "dependency")
            else repo
        )
        self.appointment_repo = (
            get_appointment_repository()
            if appointment_repo is None or hasattr(appointment_repo, "dependency")
            else appointment_repo
        )
        self._medicine_service = (
            None
            if medicine_service is None or hasattr(medicine_service, "dependency")
            else medicine_service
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

    def _resolve_medicine_service(self) -> MedicineService:
        if self._medicine_service is not None:
            return self._medicine_service
        return get_medicine_service()

    async def _send_prescription_push(
        self,
        *,
        recipient_id: str,
        event: str,
        prescription_id: str,
        appointment_id: str,
    ) -> None:
        """
        Send a generic localized FCM push (never includes medicine names, notes, or patient details).
        Push failures are caught and logged without health data and never fail the request.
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
                type="prescription",
                data={
                    "type": "prescription",
                    "prescription_id": prescription_id,
                    "appointment_id": appointment_id,
                },
            )
            await self.notification_service.notify(recipient_id, msg)
        except Exception as exc:
            logger.warning(
                "Prescription push failed for event=%s recipient=%s: %s",
                event,
                recipient_id,
                type(exc).__name__,
            )

    def _serialize_doctor_view(
        self,
        doc: dict[str, Any],
        *,
        language: str | None = "en",
    ) -> dict[str, Any]:
        return {
            "id": str(doc.get("id") or ""),
            "appointment_id": str(doc.get("appointment_id") or ""),
            "patient_id": str(doc.get("patient_id") or ""),
            "doctor_id": str(doc.get("doctor_id") or ""),
            "doctor_name": str(doc.get("doctor_name") or ""),
            "patient_name": str(doc.get("patient_name") or ""),
            "appointment_date": str(doc.get("appointment_date") or ""),
            "items": list(doc.get("items") or []),
            "doctor_note": doc.get("doctor_note"),
            "status": str(doc.get("status") or "sent"),
            "selected_item_ids": doc.get("selected_item_ids"),
            "confirm_result": doc.get("confirm_result"),
            "confirmed_at": doc.get("confirmed_at"),
            "declined_at": doc.get("declined_at"),
            "created_at": str(doc.get("created_at") or ""),
            "updated_at": str(doc.get("updated_at") or ""),
            "interaction_notes": None,
            "interaction_advice": None,
            "disclaimer": prescription_disclaimer(language),
        }

    async def _serialize_patient_review_view(
        self,
        doc: dict[str, Any],
        *,
        patient_id: str,
        language: str | None = "en",
        active_medicines: list[dict[str, Any]] | None = None,
    ) -> dict[str, Any]:
        if active_medicines is None:
            med_service = self._resolve_medicine_service()
            active_medicines = await med_service.list_medicines(
                patient_id, active_only=True
            )

        interaction_notes: list[dict[str, Any]] = []
        for item in doc.get("items") or []:
            item_id = str(item.get("id") or "")
            med_name = str(item.get("medicine_name") or "")
            if not med_name:
                continue
            matches, _ = find_interactions(
                med_name,
                active_medicines,
                allow_unverified_in_dev=False,
            )
            for match in matches:
                if not match.verified:
                    continue
                interaction_notes.append(
                    {
                        "item_id": item_id,
                        "medicine_name": med_name,
                        "active_medicine_name": match.active_medicine_name,
                        "severity": match.severity,
                        "note": _interaction_note_text(match, language),
                        "source": match.source,
                    }
                )

        base = self._serialize_doctor_view(doc, language=language)
        base["interaction_notes"] = interaction_notes
        base["interaction_advice"] = interaction_disclaimer(language)
        base["disclaimer"] = prescription_disclaimer(language)
        return base

    async def create_prescription(
        self,
        doctor: User,
        appointment_id: str,
        payload: PrescriptionCreateRequest,
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        today_dhaka = now_dt.date()

        appt = await self.appointment_repo.get_by_id(appointment_id)
        if appt is None:
            raise NotFoundError(
                message="Appointment not found",
                error_code="NOT_FOUND",
            )

        if appt.get("doctor_id") != doctor.uid:
            raise AuthorizationError(
                message="Forbidden: you do not own this appointment",
                error_code="FORBIDDEN",
            )

        effective_status = compute_effective_status(appt, now_dt)
        if effective_status not in ("confirmed", "completed"):
            raise ConflictError(
                message=f"Cannot create prescription for appointment in '{effective_status}' status",
                error_code="INVALID_TRANSITION",
                details={"current_status": effective_status},
            )

        items_docs: list[dict[str, Any]] = []
        for idx, item in enumerate(payload.items, start=1):
            if item.end_date is not None:
                end_dt = date.fromisoformat(item.end_date)
                if end_dt < today_dhaka:
                    raise ValidationError(
                        message="end_date cannot be in the past",
                        error_code="VALIDATION_ERROR",
                        details={"field": f"items[{idx - 1}].end_date"},
                    )
            resolved_times, _, _ = resolve_schedule_from_item(
                item.times, item.frequency_note
            )
            items_docs.append(
                {
                    "id": f"item-{idx}",
                    "medicine_name": item.medicine_name,
                    "dose_text": item.dose_text,
                    "times": item.times,
                    "frequency_note": item.frequency_note,
                    "resolved_times": resolved_times,
                    "instructions": item.instructions,
                    "duration_days": item.duration_days,
                    "end_date": item.end_date,
                }
            )

        scheduled_dt = parse_datetime_dhaka(appt.get("scheduled_at"))
        appointment_date = (
            scheduled_dt.strftime("%Y-%m-%d")
            if scheduled_dt is not None
            else str(appt.get("preferred_date") or today_dhaka.isoformat())
        )

        now_iso = to_iso_dhaka(now_dt)
        rx_id = f"rx-{uuid.uuid4().hex[:12]}"
        doctor_name = str(getattr(doctor, "name", None) or appt.get("doctor_name") or "Doctor")
        patient_name = str(appt.get("patient_name") or "Patient")

        rx_doc: dict[str, Any] = {
            "id": rx_id,
            "appointment_id": appt["id"],
            "patient_id": str(appt.get("patient_id") or ""),
            "doctor_id": doctor.uid,
            "doctor_name": doctor_name,
            "patient_name": patient_name,
            "appointment_date": appointment_date,
            "items": items_docs,
            "doctor_note": payload.doctor_note,
            "status": "sent",
            "selected_item_ids": None,
            "confirm_result": None,
            "confirmed_at": None,
            "declined_at": None,
            "created_at": now_iso,
            "updated_at": now_iso,
        }

        created = await self.repo.create(rx_doc)

        await self._send_prescription_push(
            recipient_id=str(created.get("patient_id") or ""),
            event="prescription_sent",
            prescription_id=created["id"],
            appointment_id=created["appointment_id"],
        )

        language = getattr(doctor, "language", "en") or "en"
        return self._serialize_doctor_view(created, language=language)

    async def list_prescriptions(
        self,
        current_user: User,
        *,
        status: str | None = None,
        limit: int = DEFAULT_LIST_LIMIT,
        cursor: str | None = None,
    ) -> dict[str, Any]:
        status_clean: str | None = None
        if status is not None:
            cleaned = status.strip().lower()
            if cleaned:
                if cleaned not in VALID_PRESCRIPTION_STATUSES:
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
        )

        language = getattr(current_user, "language", "en") or "en"
        if role == "patient":
            med_service = self._resolve_medicine_service()
            active_medicines = await med_service.list_medicines(
                current_user.uid, active_only=True
            )
            serialized = [
                await self._serialize_patient_review_view(
                    doc,
                    patient_id=current_user.uid,
                    language=language,
                    active_medicines=active_medicines,
                )
                for doc in docs
            ]
        else:
            serialized = [
                self._serialize_doctor_view(doc, language=language) for doc in docs
            ]

        return {
            "prescriptions": serialized,
            "next_cursor": next_cursor,
        }

    async def get_prescription(
        self,
        current_user: User,
        prescription_id: str,
    ) -> dict[str, Any]:
        doc = await self.repo.get_by_id(prescription_id)
        if doc is None:
            raise NotFoundError(
                message="Prescription not found",
                error_code="NOT_FOUND",
            )

        role = str(current_user.role or "")
        if role == "patient":
            if doc.get("patient_id") != current_user.uid:
                raise AuthorizationError(
                    message="Forbidden: you do not own this prescription",
                    error_code="FORBIDDEN",
                )
            language = getattr(current_user, "language", "en") or "en"
            return await self._serialize_patient_review_view(
                doc,
                patient_id=current_user.uid,
                language=language,
            )

        if role == "doctor":
            if doc.get("doctor_id") != current_user.uid:
                raise AuthorizationError(
                    message="Forbidden: you do not own this prescription",
                    error_code="FORBIDDEN",
                )
            language = getattr(current_user, "language", "en") or "en"
            return self._serialize_doctor_view(doc, language=language)

        raise AuthorizationError(
            message="Forbidden",
            error_code="FORBIDDEN",
        )

    async def confirm_prescription(
        self,
        patient: User,
        prescription_id: str,
        *,
        selected_item_ids: list[str] | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        now_iso = to_iso_dhaka(now_dt)
        today_date = now_dt.date()
        today_str = today_date.isoformat()

        claim_state, doc, resolved_selected_ids = (
            await self.repo.claim_for_confirm_in_transaction(
                prescription_id=prescription_id,
                patient_id=patient.uid,
                selected_item_ids=selected_item_ids,
                now_iso=now_iso,
            )
        )

        if claim_state == "already_confirmed":
            stored = doc.get("confirm_result")
            if isinstance(stored, dict):
                return stored
            return {
                "prescription_id": doc["id"],
                "status": "confirmed",
                "confirmed_at": doc.get("confirmed_at") or now_iso,
                "selected_item_ids": resolved_selected_ids,
                "added": [],
                "skipped": [],
            }

        med_service = self._resolve_medicine_service()
        added: list[dict[str, Any]] = []
        skipped: list[dict[str, Any]] = []

        try:
            active_medicines = await med_service.list_medicines(
                patient.uid, active_only=True
            )
            existing_norm_names: set[str] = {
                normalize_text(str(m.get("name") or ""))
                for m in active_medicines
                if isinstance(m, dict) and str(m.get("name") or "").strip()
            }

            selected_set = set(resolved_selected_ids)
            selected_items = [
                it
                for it in (doc.get("items") or [])
                if str(it.get("id") or "") in selected_set
            ]

            for item in selected_items:
                item_id = str(item.get("id") or "")
                med_name = str(item.get("medicine_name") or "").strip()
                norm_name = normalize_text(med_name)

                if norm_name in existing_norm_names:
                    skipped.append(
                        {
                            "item_id": item_id,
                            "medicine_name": med_name,
                            "status": "skipped_duplicate",
                            "reason": "An active medicine with the same name already exists",
                        }
                    )
                    continue

                resolved_times, frequency, extra_note = resolve_schedule_from_item(
                    item.get("times"), item.get("frequency_note")
                )
                combined_instructions = _combine_instructions(
                    item.get("instructions"), extra_note
                )

                item_end_date: str | None = item.get("end_date")
                duration_days = item.get("duration_days")
                if item_end_date is None and isinstance(duration_days, int) and duration_days > 0:
                    item_end_date = (
                        today_date + timedelta(days=duration_days - 1)
                    ).isoformat()

                med_create = MedicineCreate(
                    name=med_name,
                    dose=item.get("dose_text") or "",
                    frequency=frequency,
                    times=resolved_times,
                    instructions=combined_instructions,
                    prescribed_by=str(doc.get("doctor_name") or "Doctor"),
                    start_date=today_str,
                    end_date=item_end_date,
                )
                created_med = await med_service.create_medicine(
                    user_id=patient.uid,
                    data=med_create,
                    now=now_dt,
                )
                existing_norm_names.add(norm_name)

                added.append(
                    {
                        "item_id": item_id,
                        "medicine_id": str(created_med.get("id") or ""),
                        "medicine_name": str(created_med.get("name") or med_name),
                        "dose": str(created_med.get("dose") or ""),
                        "frequency": str(created_med.get("frequency") or frequency),
                        "times": list(created_med.get("times") or resolved_times),
                        "instructions": created_med.get("instructions"),
                        "start_date": str(created_med.get("start_date") or today_str),
                        "end_date": created_med.get("end_date"),
                        "medicine": dict(created_med),
                    }
                )

            confirm_result = {
                "prescription_id": doc["id"],
                "status": "confirmed",
                "confirmed_at": now_iso,
                "selected_item_ids": resolved_selected_ids,
                "added": added,
                "skipped": skipped,
            }
            await self.repo.finalize_confirm(
                prescription_id=doc["id"],
                selected_item_ids=resolved_selected_ids,
                confirm_result=confirm_result,
                now_iso=now_iso,
            )
        except Exception:
            if not added:
                try:
                    await self.repo.revert_confirm_claim(
                        prescription_id=prescription_id,
                        now_iso=now_iso,
                    )
                except Exception:
                    pass
            raise

        await self._send_prescription_push(
            recipient_id=str(doc.get("doctor_id") or ""),
            event="prescription_confirmed",
            prescription_id=doc["id"],
            appointment_id=str(doc.get("appointment_id") or ""),
        )

        return confirm_result

    async def decline_prescription(
        self,
        patient: User,
        prescription_id: str,
        *,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _resolve_now_dhaka(now)
        now_iso = to_iso_dhaka(now_dt)

        state, doc = await self.repo.decline_in_transaction(
            prescription_id=prescription_id,
            patient_id=patient.uid,
            now_iso=now_iso,
        )

        if state == "declined":
            await self._send_prescription_push(
                recipient_id=str(doc.get("doctor_id") or ""),
                event="prescription_declined",
                prescription_id=doc["id"],
                appointment_id=str(doc.get("appointment_id") or ""),
            )

        return {
            "prescription_id": doc["id"],
            "status": "declined",
            "declined_at": doc.get("declined_at") or now_iso,
        }


_prescription_service: PrescriptionService | None = None


def get_prescription_service(
    repo: PrescriptionRepository = Depends(get_prescription_repository),
    appointment_repo: AppointmentRepository = Depends(get_appointment_repository),
    user_repo: UserRepository = Depends(get_user_repository),
    notification_service: NotificationService = Depends(get_notification_service),
) -> PrescriptionService:
    """Dependency provider for PrescriptionService."""
    global _prescription_service
    if _prescription_service is None:
        actual_repo = (
            get_prescription_repository() if hasattr(repo, "dependency") else repo
        )
        actual_appt_repo = (
            get_appointment_repository()
            if hasattr(appointment_repo, "dependency")
            else appointment_repo
        )
        actual_user_repo = (
            get_user_repository() if hasattr(user_repo, "dependency") else user_repo
        )
        actual_notif = (
            get_notification_service()
            if hasattr(notification_service, "dependency")
            else notification_service
        )
        _prescription_service = PrescriptionService(
            repo=actual_repo,
            appointment_repo=actual_appt_repo,
            user_repo=actual_user_repo,
            notification_service=actual_notif,
        )
    return _prescription_service


def set_prescription_service(service: PrescriptionService | None) -> None:
    """Override PrescriptionService (e.g. for testing)."""
    global _prescription_service
    _prescription_service = service
