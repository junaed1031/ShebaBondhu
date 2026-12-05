from datetime import timedelta
import logging
import math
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
from app.core.security import User, require_role
from app.modules.guardian.repository import (
    GuardianRepository,
    get_guardian_repository,
    parse_iso_ts,
)
from app.modules.guardian.schemas import (
    GuardianAlertItem,
    GuardianAlertLatestReading,
    GuardianAlertLocation,
    GuardianAlertsResponse,
    GuardianDayAdherence,
    GuardianDiastolicStats,
    GuardianDoseItem,
    GuardianEmergencyAlertItem,
    GuardianLatestBp,
    GuardianLatestSugar,
    GuardianLinkItem,
    GuardianLinkResponse,
    GuardianMissedDoseItem,
    GuardianPatientStatusResponse,
    GuardianReadingItem,
    GuardianReadingsResponse,
    GuardianReadingTrend,
    GuardianTodayStatus,
    InviteCodeResponse,
    MyGuardiansResponse,
    MyPatientItem,
    MyPatientsResponse,
    RevokeResponse,
)
from app.modules.medicine.service import MedicineService, get_medicine_service
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import (
    NotificationService,
    get_notification_service,
)
from app.modules.readings.service import ReadingService, get_reading_service

logger = logging.getLogger(__name__)

# Character set excluding 0, O, 1, I
INVITE_CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"


def build_whatsapp_call_url(phone: str | None) -> str | None:
    """Build https://wa.me/<digits> from a patient phone number, or return None."""
    if not phone or not isinstance(phone, str):
        return None
    digits = "".join(ch for ch in phone if ch.isdigit())
    if not digits:
        return None
    return f"https://wa.me/{digits}"


async def check_active_guardian_link(
    guardian_uid: str,
    patient_id: str,
    repo: GuardianRepository | None = None,
) -> dict[str, Any]:
    """
    Verify on every call (no caching) that an active guardian_link exists between
    guardian_uid and patient_id. Any missing, pending, declined, or revoked link
    raises the same 403 FORBIDDEN without revealing whether the patient exists.
    """
    repository = repo or get_guardian_repository()
    link = await repository.get_active_link(guardian_uid, patient_id)
    if not link:
        raise AuthorizationError(
            message="Forbidden: active guardian link required",
            error_code="FORBIDDEN",
        )
    return link


async def require_active_guardian_link(
    patient_id: str,
    current_user: User = Depends(require_role("guardian")),
    repo: GuardianRepository = Depends(get_guardian_repository),
) -> dict[str, Any]:
    """
    Shared FastAPI dependency enforcing guardian role AND an active guardian_link
    between current_user.uid and patient_id on every request (no caching).
    """
    return await check_active_guardian_link(
        guardian_uid=current_user.uid,
        patient_id=patient_id,
        repo=repo,
    )


class GuardianService:
    def __init__(
        self,
        repo: GuardianRepository | None = None,
        notification_service: NotificationService | None = None,
        medicine_service: MedicineService | None = None,
        reading_service: ReadingService | None = None,
    ) -> None:
        self.repo = (
            get_guardian_repository()
            if repo is None or hasattr(repo, "dependency")
            else repo
        )
        self.notification_service = (
            get_notification_service()
            if notification_service is None or hasattr(notification_service, "dependency")
            else notification_service
        )
        self.medicine_service = (
            MedicineService()
            if medicine_service is None or hasattr(medicine_service, "dependency")
            else medicine_service
        )
        self.reading_service = (
            ReadingService()
            if reading_service is None or hasattr(reading_service, "dependency")
            else reading_service
        )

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

    async def list_my_patients(
        self, guardian: User, now: Any | None = None
    ) -> MyPatientsResponse:
        """
        List patient links for authenticated guardian.
        Returns ONLY explicit allowlist fields plus today_status ('green'|'yellow'|'red')
        for active links (None for pending links).
        """
        links = await self.repo.list_for_guardian(guardian.uid)
        items: list[MyPatientItem] = []
        for l in links:
            patient_id = l.get("patient_id") or ""
            today_status: str | None = None
            if l.get("status") == "active" and patient_id:
                await check_active_guardian_link(
                    guardian.uid, patient_id, repo=self.repo
                )
                today_status = await self.medicine_service.get_today_adherence_status(
                    patient_id, now=now
                )

            items.append(
                MyPatientItem(
                    id=l["id"],
                    patient_id=patient_id,
                    name=l.get("patient_name") or "Patient",
                    status=l["status"],
                    created_at=l.get("created_at") or l.get("requested_at") or "",
                    today_status=today_status,
                )
            )
        return MyPatientsResponse(patients=items)

    async def get_patient_status(
        self,
        link: dict[str, Any],
        patient_id: str,
        now: Any | None = None,
    ) -> GuardianPatientStatusResponse:
        """
        Return allowlisted today's medicine status, latest sugar/BP, weekly adherence,
        and WhatsApp call URL for an actively linked patient.
        """
        contact = await self.repo.get_patient_contact(patient_id)
        patient_name = contact.get("name") or link.get("patient_name") or "Patient"
        whatsapp_call_url = build_whatsapp_call_url(contact.get("phone"))

        med_status = await self.medicine_service.get_patient_status_for_guardian(
            user_id=patient_id,
            days=7,
            now=now,
        )
        today_raw = med_status["today"]

        doses = [
            GuardianDoseItem(
                medicine_name=d["medicine_name"],
                dose=d["dose"],
                scheduled_time=d["scheduled_time"],
                status=d["status"],
                taken_at=d.get("taken_at"),
                recorded_at=d.get("recorded_at"),
                is_late=bool(d.get("is_late", d.get("taken_late", False))),
                taken_late=bool(d.get("taken_late", d.get("is_late", False))),
                recorded_after_alert=bool(d.get("recorded_after_alert", False)),
            )
            for d in today_raw["doses"]
        ]

        latest_sugar_raw = today_raw.get("latest_sugar")
        latest_sugar = (
            GuardianLatestSugar(
                value=latest_sugar_raw["value"],
                unit=latest_sugar_raw["unit"],
                context=latest_sugar_raw.get("context"),
                measured_at=latest_sugar_raw["measured_at"],
            )
            if latest_sugar_raw
            else None
        )

        latest_bp_raw = today_raw.get("latest_bp")
        latest_bp = (
            GuardianLatestBp(
                systolic=latest_bp_raw["systolic"],
                diastolic=latest_bp_raw["diastolic"],
                measured_at=latest_bp_raw["measured_at"],
            )
            if latest_bp_raw
            else None
        )

        today_status = GuardianTodayStatus(
            adherence_status=today_raw["adherence_status"],
            adherence_pct=today_raw["adherence_pct"],
            total_doses=today_raw["total_doses"],
            taken_doses=today_raw["taken_doses"],
            missed_doses=today_raw["missed_doses"],
            pending_doses=today_raw["pending_doses"],
            doses=doses,
            latest_sugar=latest_sugar,
            latest_bp=latest_bp,
            has_emergency=bool(today_raw.get("has_emergency", False)),
        )

        weekly = [
            GuardianDayAdherence(
                date=day["date"],
                adherence_pct=day.get("adherence_pct"),
                status=day["status"],
            )
            for day in med_status["weekly_adherence"]
        ]

        return GuardianPatientStatusResponse(
            patient_name=patient_name,
            today=today_status,
            weekly_adherence=weekly,
            whatsapp_call_url=whatsapp_call_url,
        )

    async def get_patient_readings(
        self,
        patient_id: str,
        reading_type: str | None = None,
        days: int = 7,
        now: Any | None = None,
    ) -> GuardianReadingsResponse:
        """
        Return allowlisted readings and trend block for an actively linked patient.
        Omits notes and internal fields.
        """
        raw = await self.reading_service.list_readings(
            user_id=patient_id,
            reading_type=reading_type,
            days=days,
            now=now,
        )

        readings_out = [
            GuardianReadingItem(
                id=r["id"],
                type=r["type"],
                value=r.get("value"),
                unit=r["unit"],
                systolic=r.get("systolic"),
                diastolic=r.get("diastolic"),
                context=r.get("context"),
                measured_at=r["measured_at"],
            )
            for r in raw["readings"]
        ]

        trend_raw = raw.get("trend")
        trend_out: GuardianReadingTrend | None = None
        if trend_raw is not None:
            dia_raw = trend_raw.get("diastolic")
            dia_out = (
                GuardianDiastolicStats(
                    average=dia_raw["average"],
                    min=dia_raw["min"],
                    max=dia_raw["max"],
                )
                if dia_raw is not None
                else None
            )
            trend_out = GuardianReadingTrend(
                type=trend_raw["type"],
                unit=trend_raw.get("unit"),
                count=trend_raw["count"],
                average=trend_raw.get("average"),
                min=trend_raw.get("min"),
                max=trend_raw.get("max"),
                diastolic=dia_out,
                direction=trend_raw.get("direction"),
            )

        return GuardianReadingsResponse(readings=readings_out, trend=trend_out)

    async def get_patient_alerts(
        self,
        link: dict[str, Any],
        patient_id: str,
        limit: int = 20,
        cursor: str | None = None,
    ) -> GuardianAlertsResponse:
        """
        Return allowlisted alert history for an actively linked patient, newest first,
        with cursor pagination.
        """
        contact = await self.repo.get_patient_contact(patient_id)
        patient_name = contact.get("name") or link.get("patient_name") or "Patient"

        raw_alerts, next_cursor = await self.repo.list_alerts_for_patient(
            patient_id=patient_id,
            limit=limit,
            cursor=cursor,
        )

        alerts_out: list[GuardianEmergencyAlertItem | GuardianAlertItem] = []
        for a in raw_alerts:
            alert_type = str(a.get("type") or "")
            data_map = a.get("data") if isinstance(a.get("data"), dict) else {}

            if alert_type == "emergency":
                text = (
                    data_map.get("emergency_notice")
                    or a.get("title")
                    or a.get("body")
                    or f"{patient_name} may need urgent help"
                )
            elif alert_type == "triage_yellow":
                text = (
                    a.get("title")
                    or a.get("body")
                    or f"{patient_name} may need to see a doctor soon"
                )
            elif alert_type == "missed_dose":
                text = a.get("title") or f"{patient_name} missed a dose"
            elif alert_type == "dose_confirmed":
                text = a.get("title") or f"{patient_name} had taken the dose (recorded late)"
            elif alert_type == "dose_taken_late":
                text = a.get("title") or f"{patient_name} took the dose late"
            else:
                text = a.get("title") or a.get("body") or f"Alert for {patient_name}"

            if alert_type == "emergency":
                raw_loc = (
                    a.get("location")
                    if a.get("location") is not None
                    else data_map.get("location")
                )
                loc_out: GuardianAlertLocation | None = None
                if isinstance(raw_loc, dict):
                    lat_val = raw_loc.get("lat")
                    lng_val = raw_loc.get("lng")
                    if (
                        isinstance(lat_val, (int, float))
                        and not isinstance(lat_val, bool)
                        and isinstance(lng_val, (int, float))
                        and not isinstance(lng_val, bool)
                        and math.isfinite(float(lat_val))
                        and math.isfinite(float(lng_val))
                        and -90.0 <= float(lat_val) <= 90.0
                        and -180.0 <= float(lng_val) <= 180.0
                    ):
                        loc_out = GuardianAlertLocation(
                            lat=float(lat_val),
                            lng=float(lng_val),
                        )

                raw_lr = (
                    a.get("latest_reading")
                    if a.get("latest_reading") is not None
                    else data_map.get("latest_reading")
                )
                lr_out: GuardianAlertLatestReading | None = None
                if isinstance(raw_lr, dict):
                    lr_val = raw_lr.get("value")
                    lr_unit = raw_lr.get("unit")
                    lr_measured = raw_lr.get("measured_at")
                    if (
                        lr_val is not None
                        and not isinstance(lr_val, bool)
                        and isinstance(lr_val, (int, float, str))
                        and isinstance(lr_unit, str)
                        and lr_unit.strip()
                        and isinstance(lr_measured, str)
                        and lr_measured.strip()
                    ):
                        lr_out = GuardianAlertLatestReading(
                            value=lr_val,
                            unit=lr_unit.strip(),
                            measured_at=lr_measured.strip(),
                        )

                alerts_out.append(
                    GuardianEmergencyAlertItem(
                        id=a["id"],
                        type="emergency",
                        created_at=str(a.get("created_at") or ""),
                        text=str(text),
                        patient_name=patient_name,
                        missed_doses=None,
                        location=loc_out,
                        latest_reading=lr_out,
                    )
                )
                continue

            missed_doses: list[GuardianMissedDoseItem] | None = None
            if alert_type == "missed_dose":
                raw_meds = a.get("medicines") or a.get("missed_doses") or []
                missed_doses = [
                    GuardianMissedDoseItem(
                        medicine_name=str(
                            m.get("medicine_name") or m.get("name") or ""
                        ),
                        scheduled_time=str(m.get("scheduled_time") or ""),
                    )
                    for m in raw_meds
                    if isinstance(m, dict)
                ]

            alerts_out.append(
                GuardianAlertItem(
                    id=a["id"],
                    type=alert_type,
                    created_at=str(a.get("created_at") or ""),
                    text=str(text),
                    patient_name=patient_name,
                    missed_doses=missed_doses,
                )
            )

        return GuardianAlertsResponse(alerts=alerts_out, next_cursor=next_cursor)


_guardian_service: GuardianService | None = None


def get_guardian_service(
    repo: GuardianRepository = Depends(get_guardian_repository),
    notification_service: NotificationService = Depends(get_notification_service),
    medicine_service: MedicineService = Depends(get_medicine_service),
    reading_service: ReadingService = Depends(get_reading_service),
) -> GuardianService:
    """Dependency provider for GuardianService."""
    global _guardian_service
    if _guardian_service is None:
        actual_repo = (
            get_guardian_repository() if hasattr(repo, "dependency") else repo
        )
        actual_notif = (
            get_notification_service()
            if hasattr(notification_service, "dependency")
            else notification_service
        )
        actual_med = (
            MedicineService()
            if hasattr(medicine_service, "dependency")
            else medicine_service
        )
        actual_read = (
            ReadingService()
            if hasattr(reading_service, "dependency")
            else reading_service
        )
        _guardian_service = GuardianService(
            repo=actual_repo,
            notification_service=actual_notif,
            medicine_service=actual_med,
            reading_service=actual_read,
        )
    return _guardian_service


def set_guardian_service(svc: GuardianService | None) -> None:
    """Override GuardianService (e.g. for testing)."""
    global _guardian_service
    _guardian_service = svc

