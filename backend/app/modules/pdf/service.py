from datetime import datetime
import logging
import time

from fastapi import Depends

from app.core.datetime_utils import DHAKA_TZ, now_dhaka, to_iso_dhaka
from app.core.errors import AuthorizationError, NotFoundError
from app.core.security import User
from app.modules.appointment.repository import (
    AppointmentRepository,
    get_appointment_repository,
)
from app.modules.appointment.schemas import compute_effective_status
from app.modules.doctor.repository import is_publicly_visible_doctor
from app.modules.pdf.builder import SummaryBuilder
from app.modules.pdf.renderer import PdfRenderer, get_pdf_renderer
from app.modules.pdf.repository import (
    PDF_RATE_LIMIT_PER_HOUR,
    PdfRepository,
    get_pdf_repository,
)
from app.modules.pdf.schemas import (
    PatientSummaryRequest,
    validate_days_param,
    validate_language_param,
)

logger = logging.getLogger(__name__)


def _resolve_now_dhaka(now: datetime | None) -> datetime:
    if now is None:
        return now_dhaka()
    if now.tzinfo is None:
        return now.replace(tzinfo=DHAKA_TZ)
    return now.astimezone(DHAKA_TZ)


def build_summary_filename(now_dt: datetime) -> str:
    """Filename never contains the patient's name."""
    return f"ShebaBondhu_Summary_{_resolve_now_dhaka(now_dt).strftime('%Y-%m-%d')}.pdf"


class PdfService:
    """Orchestrates authorization, rate limiting, building, rendering, and audit logging."""

    def __init__(
        self,
        repo: PdfRepository | None = None,
        appointment_repo: AppointmentRepository | None = None,
        renderer: PdfRenderer | None = None,
    ) -> None:
        self.repo = (
            get_pdf_repository()
            if repo is None or hasattr(repo, "dependency")
            else repo
        )
        self.appointment_repo = (
            get_appointment_repository()
            if appointment_repo is None or hasattr(appointment_repo, "dependency")
            else appointment_repo
        )
        self._renderer = (
            None
            if renderer is None or hasattr(renderer, "dependency")
            else renderer
        )
        self.builder = SummaryBuilder(self.repo)

    def _resolve_renderer(self) -> PdfRenderer:
        if self._renderer is not None:
            return self._renderer
        return get_pdf_renderer()

    async def generate_for_patient(
        self,
        patient: User,
        payload: PatientSummaryRequest,
        *,
        now: datetime | None = None,
    ) -> tuple[bytes, str]:
        total_start = time.perf_counter()
        now_dt = _resolve_now_dhaka(now)

        patient_lang = getattr(patient, "language", None)
        language = validate_language_param(payload.language, fallback=patient_lang)
        days = validate_days_param(payload.days)

        await self.repo.check_and_increment_pdf_rate_limit(
            patient.uid, now_dt, limit=PDF_RATE_LIMIT_PER_HOUR
        )

        build_start = time.perf_counter()
        summary = await self.builder.build(
            patient_id=patient.uid,
            language=language,
            days=days,
            note=payload.note,
            now=now_dt,
        )
        build_ms = (time.perf_counter() - build_start) * 1000

        render_start = time.perf_counter()
        pdf_bytes = await self._resolve_renderer().render_pdf(summary)
        render_ms = (time.perf_counter() - render_start) * 1000

        total_ms = (time.perf_counter() - total_start) * 1000
        logger.info(
            "Patient summary PDF generated: actor_id=%s patient_id=%s language=%s "
            "days=%d build_ms=%.2f render_ms=%.2f total_ms=%.2f size_bytes=%d",
            patient.uid,
            patient.uid,
            language,
            days,
            build_ms,
            render_ms,
            total_ms,
            len(pdf_bytes),
        )
        return pdf_bytes, build_summary_filename(now_dt)

    async def generate_for_doctor(
        self,
        doctor: User,
        appointment_id: str,
        *,
        language: str | None = None,
        days: int = 14,
        now: datetime | None = None,
    ) -> tuple[bytes, str]:
        total_start = time.perf_counter()
        now_dt = _resolve_now_dhaka(now)

        valid_days = validate_days_param(days)

        # Fresh read of doctor profile (verification & active status never cached)
        doctor_doc = await self.repo.get_user(doctor.uid)
        if not doctor_doc or not is_publicly_visible_doctor(doctor_doc):
            raise AuthorizationError(
                message="Only approved active doctors can view patient summaries",
                error_code="DOCTOR_NOT_VERIFIED",
            )

        resolved_lang = validate_language_param(
            language, fallback=doctor_doc.get("language")
        )

        # Fresh read of appointment (allow_summary revocation takes effect immediately)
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
        if effective_status != "confirmed":
            raise AuthorizationError(
                message="Patient summary is only available for confirmed appointments",
                error_code="APPOINTMENT_NOT_CONFIRMED",
                details={"current_status": effective_status},
            )

        if not bool(appt.get("allow_summary", False)):
            raise AuthorizationError(
                message="Patient has not allowed summary sharing for this appointment",
                error_code="SUMMARY_NOT_ALLOWED",
            )

        await self.repo.check_and_increment_pdf_rate_limit(
            doctor.uid, now_dt, limit=PDF_RATE_LIMIT_PER_HOUR
        )

        patient_id = str(appt.get("patient_id") or "")
        appt_reason = appt.get("reason")
        note = appt_reason if isinstance(appt_reason, str) else None

        build_start = time.perf_counter()
        summary = await self.builder.build(
            patient_id=patient_id,
            language=resolved_lang,
            days=valid_days,
            note=note,
            now=now_dt,
        )
        build_ms = (time.perf_counter() - build_start) * 1000

        render_start = time.perf_counter()
        pdf_bytes = await self._resolve_renderer().render_pdf(summary)
        render_ms = (time.perf_counter() - render_start) * 1000

        await self.repo.record_summary_access(
            appointment_id=appointment_id,
            doctor_id=doctor.uid,
            patient_id=patient_id,
            at_iso=to_iso_dhaka(now_dt),
        )

        total_ms = (time.perf_counter() - total_start) * 1000
        logger.info(
            "Doctor summary PDF generated: doctor_id=%s patient_id=%s appointment_id=%s "
            "language=%s days=%d build_ms=%.2f render_ms=%.2f total_ms=%.2f size_bytes=%d",
            doctor.uid,
            patient_id,
            appointment_id,
            resolved_lang,
            valid_days,
            build_ms,
            render_ms,
            total_ms,
            len(pdf_bytes),
        )
        return pdf_bytes, build_summary_filename(now_dt)


_pdf_service: PdfService | None = None


def get_pdf_service(
    repo: PdfRepository = Depends(get_pdf_repository),
    appointment_repo: AppointmentRepository = Depends(get_appointment_repository),
) -> PdfService:
    """Dependency provider for PdfService."""
    global _pdf_service
    if _pdf_service is None:
        actual_repo = get_pdf_repository() if hasattr(repo, "dependency") else repo
        actual_appt_repo = (
            get_appointment_repository()
            if hasattr(appointment_repo, "dependency")
            else appointment_repo
        )
        _pdf_service = PdfService(
            repo=actual_repo,
            appointment_repo=actual_appt_repo,
        )
    return _pdf_service


def set_pdf_service(service: PdfService | None) -> None:
    """Override PdfService (e.g. for testing)."""
    global _pdf_service
    _pdf_service = service
