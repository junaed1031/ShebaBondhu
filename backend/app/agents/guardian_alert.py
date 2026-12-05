from datetime import datetime, timedelta
import logging
from typing import Any
import uuid

from fastapi import Depends

from app.core.config import get_settings
from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.firebase import get_firestore_client
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.guardian.repository import GuardianRepository, get_guardian_repository
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import NotificationService, get_notification_service

logger = logging.getLogger(__name__)

YELLOW_ALERT_COOLDOWN_HOURS = 6


def format_reading_snapshot(raw: dict[str, Any] | None) -> dict[str, Any] | None:
    """Return a minimal allowlisted reading snapshot {value, unit, measured_at} or None."""
    if not isinstance(raw, dict):
        return None
    measured_at = raw.get("measured_at")
    if not isinstance(measured_at, str) or not measured_at.strip():
        return None

    val = raw.get("value")
    unit = raw.get("unit")
    if (
        val is not None
        and not isinstance(val, bool)
        and isinstance(val, (int, float))
        and isinstance(unit, str)
        and unit in ("mg/dL", "mmol/L")
    ):
        return {
            "value": float(val),
            "unit": unit,
            "measured_at": measured_at,
        }

    sys_val = raw.get("systolic")
    dia_val = raw.get("diastolic")
    if (
        sys_val is not None
        and dia_val is not None
        and not isinstance(sys_val, bool)
        and not isinstance(dia_val, bool)
        and isinstance(sys_val, (int, float))
        and isinstance(dia_val, (int, float))
    ):
        return {
            "value": f"{int(sys_val)}/{int(dia_val)}",
            "unit": "mmHg",
            "measured_at": measured_at,
        }

    if (
        val is not None
        and not isinstance(val, bool)
        and isinstance(val, (int, float, str))
        and isinstance(unit, str)
        and unit.strip()
    ):
        return {
            "value": val,
            "unit": unit.strip(),
            "measured_at": measured_at,
        }

    return None


class GuardianAlertAgent:
    """
    Guardian Alert Agent:
    Handles guardian alerts for missed doses and late taken doses.
    Sends push notifications through NotificationService/FCMChannel.
    Ensures push notifications are generic with no health or medicine data on lock screens.
    Logs every alert in Firestore alerts collection.
    """

    def __init__(
        self,
        guardian_repo: GuardianRepository | None = None,
        user_repo: UserRepository | None = None,
        notification_service: NotificationService | None = None,
        db: Any = None,
    ) -> None:
        self.guardian_repo = (
            get_guardian_repository()
            if guardian_repo is None or hasattr(guardian_repo, "dependency")
            else guardian_repo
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
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    async def send_missed_dose_alert(
        self,
        patient_id: str,
        missed_doses: list[dict[str, Any]],
        now: Any | None = None,
    ) -> dict[str, Any]:
        """
        Send ONE generic push per patient to all active guardians for newly missed doses.
        Logs the alert in the alerts collection.
        Returns dict with status ("alerted", "failed", "skipped_no_guardians"), alert_id, and details.
        Never raises: push failures mark the alert failed and continue.
        """
        now_dt = now or now_dhaka()
        now_iso = to_iso_dhaka(now_dt)
        alert_id = f"alert-{uuid.uuid4().hex[:12]}"
        dose_log_ids = [d.get("id") for d in missed_doses if d.get("id")]
        medicines_data = [
            {
                "medicine_id": d.get("medicine_id", ""),
                "name": d.get("medicine_name", ""),
                "scheduled_time": d.get("scheduled_time", ""),
                "scheduled_date": d.get("scheduled_date", ""),
            }
            for d in missed_doses
        ]

        # 1. Fetch patient profile to get display name
        patient_name = "Patient"
        try:
            patient_doc = await self.user_repo.get_by_uid(patient_id)
            if patient_doc:
                if isinstance(patient_doc, dict):
                    patient_name = patient_doc.get("name") or "Patient"
                else:
                    patient_name = getattr(patient_doc, "name", None) or "Patient"
        except Exception as exc:
            logger.warning("Could not fetch patient name for %s: %s", patient_id, type(exc).__name__)

        # 2. Fetch guardians with an ACTIVE link
        active_guardians: list[dict[str, Any]] = []
        try:
            all_links = await self.guardian_repo.list_for_patient(patient_id)
            for link in all_links:
                if link.get("status") == "active":
                    active_guardians.append(link)
        except Exception as exc:
            logger.warning("Failed to fetch guardian links for patient %s: %s", patient_id, type(exc).__name__)

        # 3. If patient has no active guardians, skip push, log it and return skipped_no_guardians
        if not active_guardians:
            alert_doc = {
                "id": alert_id,
                "type": "missed_dose",
                "severity": "warning",
                "sender_id": "system",
                "recipient_id": None,
                "patient_id": patient_id,
                "dose_log_ids": dose_log_ids,
                "medicines": medicines_data,
                "guardians_notified": [],
                "delivery_status": "skipped_no_guardians",
                "delivered": False,
                "read": False,
                "created_at": now_iso,
            }
            try:
                alert_ref = self.db.collection("alerts").document(alert_id)
                res = alert_ref.set(alert_doc)
                if hasattr(res, "__await__"):
                    await res
            except Exception as exc:
                logger.error("Failed to log alert doc %s: %s", alert_id, type(exc).__name__)

            return {
                "status": "skipped_no_guardians",
                "alert_id": alert_id,
                "patient_id": patient_id,
            }

        # 4. Patient has active guardians -> send ONE push per active guardian
        guardians_notified: list[str] = []
        any_success = False

        for link in active_guardians:
            guardian_id = link.get("guardian_id")
            if not guardian_id:
                continue

            # Determine guardian language preference ("en" or "bn")
            guardian_lang = "en"
            try:
                g_user = await self.user_repo.get_by_uid(guardian_id)
                if g_user:
                    if isinstance(g_user, dict):
                        guardian_lang = g_user.get("language") or "en"
                    else:
                        guardian_lang = getattr(g_user, "language", None) or "en"
            except Exception as exc:
                logger.warning("Could not fetch guardian user doc for %s: %s", guardian_id, type(exc).__name__)

            if guardian_lang == "bn":
                title = f"{patient_name} একটি ডোজ মিস করেছেন"
                body = "বিস্তারিত দেখতে ShebaBondhu খুলুন"
            else:
                title = f"{patient_name} missed a dose"
                body = "Open ShebaBondhu to see details"

            # Push content must be generic because it appears on the lock screen
            # Data payload: type "missed_dose", patient_id, alert_id (no medicine names!)
            push_msg = NotificationMessage(
                title=title,
                body=body,
                type="missed_dose",
                data={
                    "type": "missed_dose",
                    "patient_id": patient_id,
                    "alert_id": alert_id,
                },
            )

            try:
                sent = await self.notification_service.notify(guardian_id, push_msg)
                if sent:
                    guardians_notified.append(guardian_id)
                    any_success = True
            except Exception as exc:
                # Log without sensitive data
                logger.warning("Push send failed for guardian %s: %s", guardian_id, type(exc).__name__)

        delivery_status = "sent" if any_success else "failed"

        alert_doc = {
            "id": alert_id,
            "type": "missed_dose",
            "severity": "warning",
            "sender_id": "system",
            "recipient_id": active_guardians[0].get("guardian_id") if active_guardians else None,
            "patient_id": patient_id,
            "dose_log_ids": dose_log_ids,
            "medicines": medicines_data,
            "guardians_notified": guardians_notified,
            "guardians": [g.get("guardian_id") for g in active_guardians if g.get("guardian_id")],
            "title": f"{patient_name} missed a dose",
            "body": "Open ShebaBondhu to see details",
            "data": {
                "type": "missed_dose",
                "patient_id": patient_id,
                "alert_id": alert_id,
            },
            "channel": "fcm",
            "delivered": any_success,
            "delivery_status": delivery_status,
            "read": False,
            "created_at": now_iso,
        }

        try:
            alert_ref = self.db.collection("alerts").document(alert_id)
            res = alert_ref.set(alert_doc)
            if hasattr(res, "__await__"):
                await res
        except Exception as exc:
            logger.error("Failed to log alert doc %s: %s", alert_id, type(exc).__name__)

        return {
            "status": "alerted" if any_success else "failed",
            "alert_id": alert_id,
            "patient_id": patient_id,
            "guardians_notified": guardians_notified,
        }

    async def send_dose_taken_late_alert(
        self,
        patient_id: str,
        dose_data: dict[str, Any],
        alert_id: str | None = None,
        now: Any | None = None,
    ) -> dict[str, Any]:
        """
        When POST /medicines/doses marks a MISSED dose as taken (Slice 2.2),
        send active guardians a push of type "dose_taken_late" and update the alert record from Slice 2.2.
        Errors here must never fail the request.
        """
        now_dt = now or now_dhaka()
        now_iso = to_iso_dhaka(now_dt)

        # 1. Fetch patient profile to get display name
        patient_name = "Patient"
        try:
            patient_doc = await self.user_repo.get_by_uid(patient_id)
            if patient_doc:
                if isinstance(patient_doc, dict):
                    patient_name = patient_doc.get("name") or "Patient"
                else:
                    patient_name = getattr(patient_doc, "name", None) or "Patient"
        except Exception as exc:
            logger.warning("Could not fetch patient name for %s: %s", patient_id, type(exc).__name__)

        # 2. Fetch active guardians
        active_guardians: list[dict[str, Any]] = []
        try:
            all_links = await self.guardian_repo.list_for_patient(patient_id)
            for link in all_links:
                if link.get("status") == "active":
                    active_guardians.append(link)
        except Exception as exc:
            logger.warning("Failed to fetch guardian links for patient %s: %s", patient_id, type(exc).__name__)

        guardians_notified: list[str] = []
        any_success = False

        if active_guardians:
            for link in active_guardians:
                guardian_id = link.get("guardian_id")
                if not guardian_id:
                    continue

                guardian_lang = "en"
                try:
                    g_user = await self.user_repo.get_by_uid(guardian_id)
                    if g_user:
                        if isinstance(g_user, dict):
                            guardian_lang = g_user.get("language") or "en"
                        else:
                            guardian_lang = getattr(g_user, "language", None) or "en"
                except Exception as exc:
                    logger.warning("Could not fetch guardian user doc for %s: %s", guardian_id, type(exc).__name__)

                if guardian_lang == "bn":
                    title = f"{patient_name} ডোজ নিয়েছেন"
                    body = "বিস্তারিত দেখতে ShebaBondhu খুলুন"
                else:
                    title = f"{patient_name} took the dose"
                    body = "Open ShebaBondhu to see details"

                push_msg = NotificationMessage(
                    title=title,
                    body=body,
                    type="dose_taken_late",
                    data={
                        "type": "dose_taken_late",
                        "patient_id": patient_id,
                        "dose_log_id": dose_data.get("id", ""),
                        "alert_id": alert_id or "",
                    },
                )

                try:
                    sent = await self.notification_service.notify(guardian_id, push_msg)
                    if sent:
                        guardians_notified.append(guardian_id)
                        any_success = True
                except Exception as exc:
                    logger.warning("Push send failed for guardian %s: %s", guardian_id, type(exc).__name__)

        # 3. Update the alert record from Slice 2.2 if alert_id is provided
        delivery_status = "sent" if any_success else ("failed" if active_guardians else "skipped_no_guardians")
        if alert_id:
            try:
                alert_ref = self.db.collection("alerts").document(alert_id)
                alert_updates = {
                    "delivered": any_success,
                    "delivery_status": delivery_status,
                    "guardians_notified": guardians_notified,
                    "title": f"{patient_name} took the dose",
                    "body": "Open ShebaBondhu to see details",
                    "updated_at": now_iso,
                }
                res = alert_ref.set(alert_updates, merge=True)
                if hasattr(res, "__await__"):
                    await res
            except Exception as exc:
                logger.warning("Failed to update late taken alert doc %s: %s", alert_id, type(exc).__name__)

        return {
            "status": delivery_status,
            "alert_id": alert_id,
            "guardians_notified": guardians_notified,
        }

    async def handle_dose_recorded(
        self,
        patient_id: str,
        dose_data: dict[str, Any],
        now: Any | None = None,
    ) -> dict[str, Any]:
        """
        Post-transaction guardian notification hook for POST /medicines/doses:
        - recorded_after_alert and not is_late -> push type "dose_confirmed"
        - recorded_after_alert and is_late -> push type "dose_taken_late"
        - not recorded_after_alert and is_late -> push type "dose_taken_late"
        - on time and not alerted -> no push
        Never raises; push text is generic without medicine names and localized in bn/en.
        """
        is_late = bool(dose_data.get("is_late", False))
        recorded_after_alert = bool(dose_data.get("recorded_after_alert", False))

        if not recorded_after_alert and not is_late:
            return {
                "status": "no_push",
                "alert_id": None,
                "guardians_notified": [],
            }

        now_dt = self._normalize_now(now)
        now_iso = to_iso_dhaka(now_dt)
        alert_id = f"alert-{uuid.uuid4().hex[:12]}"
        dose_log_id = str(dose_data.get("id") or "")

        if recorded_after_alert and not is_late:
            alert_type = "dose_confirmed"
        else:
            alert_type = "dose_taken_late"

        patient_name = await self._get_patient_display_name(patient_id)
        guardian_ids = await self._get_active_guardian_ids(patient_id)

        if alert_type == "dose_confirmed":
            default_title = f"{patient_name} had taken the dose (recorded late)"
            bn_title = f"{patient_name} ডোজ নিয়েছিলেন (পরে নথিভুক্ত হয়েছে)"
        else:
            default_title = f"{patient_name} took the dose late"
            bn_title = f"{patient_name} দেরিতে ডোজ নিয়েছেন"

        en_body = "Open ShebaBondhu to see details"
        bn_body = "বিস্তারিত দেখতে ShebaBondhu খুলুন"

        guardians_notified: list[str] = []
        any_success = False

        for guardian_id in guardian_ids:
            guardian_lang = "en"
            try:
                g_user = await self.user_repo.get_by_uid(guardian_id)
                if g_user:
                    if isinstance(g_user, dict):
                        guardian_lang = g_user.get("language") or "en"
                    else:
                        guardian_lang = getattr(g_user, "language", None) or "en"
            except Exception as exc:
                logger.warning(
                    "Could not fetch guardian user doc for %s: %s",
                    guardian_id,
                    type(exc).__name__,
                )

            title = bn_title if guardian_lang == "bn" else default_title
            body = bn_body if guardian_lang == "bn" else en_body

            push_msg = NotificationMessage(
                title=title,
                body=body,
                type=alert_type,
                data={
                    "type": alert_type,
                    "patient_id": patient_id,
                    "dose_log_id": dose_log_id,
                    "alert_id": alert_id,
                },
            )
            try:
                sent = await self.notification_service.notify(guardian_id, push_msg)
                if sent:
                    guardians_notified.append(guardian_id)
                    any_success = True
            except Exception as exc:
                logger.warning(
                    "Push send failed for guardian %s: %s",
                    guardian_id,
                    type(exc).__name__,
                )

        delivery_status = (
            "sent"
            if any_success
            else ("failed" if guardian_ids else "skipped_no_guardians")
        )
        alert_doc: dict[str, Any] = {
            "id": alert_id,
            "type": alert_type,
            "severity": "info",
            "sender_id": patient_id,
            "recipient_id": guardian_ids[0] if guardian_ids else None,
            "patient_id": patient_id,
            "dose_log_id": dose_log_id,
            "title": default_title,
            "body": en_body,
            "data": {
                "dose_log_id": dose_log_id,
                "medicine_id": dose_data.get("medicine_id", ""),
                "medicine_name": dose_data.get("medicine_name", ""),
                "scheduled_time": dose_data.get("scheduled_time", ""),
                "taken_at": dose_data.get("taken_at"),
                "recorded_at": dose_data.get("recorded_at"),
                "is_late": is_late,
                "recorded_after_alert": recorded_after_alert,
            },
            "guardians": guardian_ids,
            "guardians_notified": guardians_notified,
            "channel": "fcm",
            "delivered": any_success,
            "delivery_status": delivery_status,
            "read": False,
            "created_at": now_iso,
        }
        await self._save_alert_doc(alert_id, alert_doc)

        if recorded_after_alert and dose_log_id:
            await self._update_related_missed_alerts(
                patient_id=patient_id,
                dose_log_id=dose_log_id,
                resolution_status=alert_type,
                followup_alert_id=alert_id,
                now_iso=now_iso,
            )

        return {
            "status": delivery_status,
            "type": alert_type,
            "alert_id": alert_id,
            "guardians_notified": guardians_notified,
        }

    async def _update_related_missed_alerts(
        self,
        *,
        patient_id: str,
        dose_log_id: str,
        resolution_status: str,
        followup_alert_id: str,
        now_iso: str,
    ) -> None:
        try:
            query = self.db.collection("alerts").where("patient_id", "==", patient_id)
            docs = query.get()
            if hasattr(docs, "__await__"):
                docs = await docs
            for doc in docs:
                data = doc.to_dict() or {}
                if data.get("type") != "missed_dose":
                    continue
                dose_ids = data.get("dose_log_ids") or []
                if dose_log_id in dose_ids:
                    ref = self.db.collection("alerts").document(doc.id)
                    res = ref.set(
                        {
                            "resolution_status": resolution_status,
                            "resolved_at": now_iso,
                            "followup_alert_id": followup_alert_id,
                            "updated_at": now_iso,
                        },
                        merge=True,
                    )
                    if hasattr(res, "__await__"):
                        await res
        except Exception as exc:
            logger.warning(
                "Failed to update related missed_dose alert for patient %s: %s",
                patient_id,
                type(exc).__name__,
            )

    def _normalize_now(self, now: Any | None) -> datetime:
        if isinstance(now, datetime):
            if now.tzinfo is None:
                return now.replace(tzinfo=DHAKA_TZ)
            return now.astimezone(DHAKA_TZ)
        if isinstance(now, str):
            parsed = parse_datetime_dhaka(now)
            if parsed is not None:
                return parsed
        return now_dhaka()

    async def _get_patient_display_name(self, patient_id: str) -> str:
        patient_name = "Patient"
        try:
            patient_doc = await self.user_repo.get_by_uid(patient_id)
            if patient_doc:
                if isinstance(patient_doc, dict):
                    patient_name = patient_doc.get("name") or "Patient"
                else:
                    patient_name = getattr(patient_doc, "name", None) or "Patient"
        except Exception as exc:
            logger.warning(
                "Could not fetch patient profile for %s: %s",
                patient_id,
                type(exc).__name__,
            )
        return patient_name

    async def _get_active_guardian_ids(self, patient_id: str) -> list[str]:
        guardian_ids: list[str] = []
        seen: set[str] = set()
        try:
            all_links = await self.guardian_repo.list_for_patient(patient_id)
            for link in all_links:
                if link.get("status") == "active":
                    gid = link.get("guardian_id")
                    if gid and gid not in seen:
                        seen.add(gid)
                        guardian_ids.append(gid)
        except Exception as exc:
            logger.warning(
                "Failed to fetch guardian links for patient %s: %s",
                patient_id,
                type(exc).__name__,
            )
        return guardian_ids

    async def has_active_guardians(self, patient_id: str) -> bool:
        """Return True if the patient has at least one active guardian link."""
        return bool(await self._get_active_guardian_ids(patient_id))

    async def _get_latest_reading_snapshot(
        self, patient_id: str, now_dt: datetime
    ) -> dict[str, Any] | None:
        """Fetch newest sugar or BP reading snapshot without notes or extra fields."""
        candidates: list[tuple[datetime, dict[str, Any]]] = []
        epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)

        def _consider(raw: dict[str, Any] | None) -> None:
            snap = format_reading_snapshot(raw)
            if snap is None:
                return
            dt = parse_datetime_dhaka(snap["measured_at"]) or epoch_min
            candidates.append((dt, snap))

        try:
            query = (
                self.db.collection("users")
                .document(patient_id)
                .collection("readings")
                .order_by("measured_at", direction="DESCENDING")
                .limit(1)
            )
            docs = query.get()
            if hasattr(docs, "__await__"):
                docs = await docs
            for doc in docs:
                _consider(doc.to_dict() or {})
        except Exception as exc:
            logger.warning(
                "Failed to fetch latest reading for %s: %s",
                patient_id,
                type(exc).__name__,
            )

        for delta_days in (0, 1):
            date_str = (now_dt - timedelta(days=delta_days)).strftime("%Y-%m-%d")
            try:
                summary_ref = (
                    self.db.collection("users")
                    .document(patient_id)
                    .collection("daily_summaries")
                    .document(date_str)
                )
                doc = summary_ref.get()
                if hasattr(doc, "__await__"):
                    doc = await doc
                if doc.exists:
                    data = doc.to_dict() or {}
                    _consider(data.get("latest_sugar"))
                    _consider(data.get("latest_bp"))
            except Exception as exc:
                logger.warning(
                    "Failed to fetch daily_summary for %s: %s",
                    patient_id,
                    type(exc).__name__,
                )

        if not candidates:
            return None
        candidates.sort(key=lambda item: item[0], reverse=True)
        return candidates[0][1]

    async def _mark_daily_summary_emergency(
        self, patient_id: str, now_dt: datetime, now_iso: str
    ) -> None:
        today_str = now_dt.strftime("%Y-%m-%d")
        try:
            summary_ref = (
                self.db.collection("users")
                .document(patient_id)
                .collection("daily_summaries")
                .document(today_str)
            )
            snap = summary_ref.get()
            if hasattr(snap, "__await__"):
                snap = await snap
            if not snap.exists:
                payload: dict[str, Any] = {
                    "date": today_str,
                    "total_doses": 0,
                    "taken_doses": 0,
                    "missed_doses": 0,
                    "pending_doses": 0,
                    "due_doses": 0,
                    "late_count": 0,
                    "adherence_pct": None,
                    "adherence_status": "green",
                    "latest_sugar": None,
                    "latest_bp": None,
                    "has_emergency": True,
                    "updated_at": now_iso,
                }
            else:
                payload = {
                    "has_emergency": True,
                    "updated_at": now_iso,
                }
            res = summary_ref.set(payload, merge=True)
            if hasattr(res, "__await__"):
                await res
        except Exception as exc:
            logger.warning(
                "Failed to mark has_emergency on daily_summary for %s: %s",
                patient_id,
                type(exc).__name__,
            )

    async def _is_cooldown_active(
        self,
        patient_id: str,
        alert_type: str,
        cooldown_delta: timedelta,
        now_dt: datetime,
    ) -> bool:
        if cooldown_delta <= timedelta(0):
            return False
        try:
            query = self.db.collection("alerts").where("patient_id", "==", patient_id)
            docs = query.get()
            if hasattr(docs, "__await__"):
                docs = await docs
            for doc in docs:
                data = doc.to_dict() or {}
                if data.get("type") != alert_type:
                    continue
                if data.get("delivered") is not True:
                    continue
                created_dt = parse_datetime_dhaka(data.get("created_at"))
                if created_dt is None:
                    continue
                elapsed = now_dt - created_dt
                if timedelta(0) <= elapsed < cooldown_delta:
                    return True
        except Exception as exc:
            logger.warning(
                "Cooldown lookup failed for patient %s: %s",
                patient_id,
                type(exc).__name__,
            )
        return False

    async def _save_alert_doc(self, alert_id: str, alert_doc: dict[str, Any]) -> None:
        try:
            alert_ref = self.db.collection("alerts").document(alert_id)
            res = alert_ref.set(alert_doc)
            if hasattr(res, "__await__"):
                await res
        except Exception as exc:
            logger.error("Failed to log alert doc %s: %s", alert_id, type(exc).__name__)

    async def _dispatch_generic_push(
        self,
        *,
        guardian_ids: list[str],
        title: str,
        body: str,
        alert_type: str,
        patient_id: str,
        alert_id: str,
    ) -> tuple[list[str], bool]:
        """Send ONE generic push per active guardian without health/symptom details."""
        guardians_notified: list[str] = []
        any_success = False
        push_msg = NotificationMessage(
            title=title,
            body=body,
            type=alert_type,
            data={
                "type": alert_type,
                "patient_id": patient_id,
                "alert_id": alert_id,
            },
        )
        for gid in guardian_ids:
            try:
                sent = await self.notification_service.notify(gid, push_msg)
                if sent:
                    guardians_notified.append(gid)
                    any_success = True
            except Exception as exc:
                logger.warning(
                    "Push send failed for guardian %s: %s", gid, type(exc).__name__
                )
        return guardians_notified, any_success

    async def send_emergency_alert(
        self,
        patient_id: str,
        source: str,
        location: dict[str, Any] | None = None,
        latest_reading: dict[str, Any] | None = None,
        now: Any | None = None,
    ) -> dict[str, Any]:
        """
        Create an emergency alert and send ONE generic push to all active guardians,
        subject to EMERGENCY_ALERT_COOLDOWN_MINUTES per patient.
        Never includes symptoms, chat text, or medicine names; never raises.
        """
        now_dt = self._normalize_now(now)
        now_iso = to_iso_dhaka(now_dt)
        alert_id = f"alert-{uuid.uuid4().hex[:12]}"

        clean_location: dict[str, float] | None = None
        if (
            isinstance(location, dict)
            and location.get("lat") is not None
            and location.get("lng") is not None
            and not isinstance(location.get("lat"), bool)
            and not isinstance(location.get("lng"), bool)
        ):
            clean_location = {
                "lat": float(location["lat"]),
                "lng": float(location["lng"]),
            }

        snapshot = (
            format_reading_snapshot(latest_reading)
            if latest_reading is not None
            else await self._get_latest_reading_snapshot(patient_id, now_dt)
        )
        await self._mark_daily_summary_emergency(patient_id, now_dt, now_iso)

        patient_name = await self._get_patient_display_name(patient_id)
        guardian_ids = await self._get_active_guardian_ids(patient_id)

        title = f"{patient_name} may need urgent help"
        body = "Open ShebaBondhu for details"
        data_payload = {
            "type": "emergency",
            "patient_id": patient_id,
            "alert_id": alert_id,
        }

        base_alert_doc: dict[str, Any] = {
            "id": alert_id,
            "type": "emergency",
            "severity": "red",
            "source": source,
            "sender_id": "system",
            "patient_id": patient_id,
            "title": title,
            "body": body,
            "data": data_payload,
            "location": clean_location,
            "latest_reading": snapshot,
            "channel": "fcm",
            "read": False,
            "created_at": now_iso,
        }

        if not guardian_ids:
            logger.info(
                "Emergency push skipped: patient_id=%s alert_id=%s status=skipped_no_guardians",
                patient_id,
                alert_id,
            )
            await self._save_alert_doc(
                alert_id,
                {
                    **base_alert_doc,
                    "recipient_id": None,
                    "guardians": [],
                    "guardians_notified": [],
                    "delivered": False,
                    "delivery_status": "skipped_no_guardians",
                },
            )
            return {
                "status": "skipped_no_guardians",
                "alert_id": alert_id,
                "guardian_notified": False,
                "has_guardians": False,
            }

        cooldown_minutes = get_settings().EMERGENCY_ALERT_COOLDOWN_MINUTES
        if await self._is_cooldown_active(
            patient_id, "emergency", timedelta(minutes=cooldown_minutes), now_dt
        ):
            logger.info(
                "Emergency push skipped: patient_id=%s alert_id=%s status=cooldown_skipped",
                patient_id,
                alert_id,
            )
            await self._save_alert_doc(
                alert_id,
                {
                    **base_alert_doc,
                    "recipient_id": guardian_ids[0],
                    "guardians": guardian_ids,
                    "guardians_notified": [],
                    "delivered": False,
                    "delivery_status": "cooldown_skipped",
                },
            )
            return {
                "status": "cooldown_skipped",
                "alert_id": alert_id,
                "guardian_notified": False,
                "has_guardians": True,
            }

        guardians_notified, any_success = await self._dispatch_generic_push(
            guardian_ids=guardian_ids,
            title=title,
            body=body,
            alert_type="emergency",
            patient_id=patient_id,
            alert_id=alert_id,
        )
        delivery_status = "sent" if any_success else "failed"
        await self._save_alert_doc(
            alert_id,
            {
                **base_alert_doc,
                "recipient_id": guardian_ids[0],
                "guardians": guardian_ids,
                "guardians_notified": guardians_notified,
                "delivered": any_success,
                "delivery_status": delivery_status,
            },
        )
        return {
            "status": "alerted" if any_success else "failed",
            "alert_id": alert_id,
            "guardian_notified": any_success,
            "has_guardians": True,
        }

    async def send_yellow_triage_alert(
        self,
        patient_id: str,
        source: str = "chat",
        now: Any | None = None,
    ) -> dict[str, Any]:
        """
        Create a triage_yellow alert and send ONE generic push to all active guardians,
        subject to a 6-hour per-patient cooldown. Never includes symptoms or chat text.
        """
        now_dt = self._normalize_now(now)
        now_iso = to_iso_dhaka(now_dt)
        alert_id = f"alert-{uuid.uuid4().hex[:12]}"

        patient_name = await self._get_patient_display_name(patient_id)
        guardian_ids = await self._get_active_guardian_ids(patient_id)

        title = f"{patient_name} may need to see a doctor soon"
        body = "Open ShebaBondhu for details"
        data_payload = {
            "type": "triage_yellow",
            "patient_id": patient_id,
            "alert_id": alert_id,
        }

        base_alert_doc: dict[str, Any] = {
            "id": alert_id,
            "type": "triage_yellow",
            "severity": "yellow",
            "source": source,
            "sender_id": "system",
            "patient_id": patient_id,
            "title": title,
            "body": body,
            "data": data_payload,
            "channel": "fcm",
            "read": False,
            "created_at": now_iso,
        }

        if not guardian_ids:
            logger.info(
                "Yellow triage push skipped: patient_id=%s alert_id=%s status=skipped_no_guardians",
                patient_id,
                alert_id,
            )
            await self._save_alert_doc(
                alert_id,
                {
                    **base_alert_doc,
                    "recipient_id": None,
                    "guardians": [],
                    "guardians_notified": [],
                    "delivered": False,
                    "delivery_status": "skipped_no_guardians",
                },
            )
            return {
                "status": "skipped_no_guardians",
                "alert_id": alert_id,
                "guardian_notified": False,
                "has_guardians": False,
            }

        if await self._is_cooldown_active(
            patient_id,
            "triage_yellow",
            timedelta(hours=YELLOW_ALERT_COOLDOWN_HOURS),
            now_dt,
        ):
            logger.info(
                "Yellow triage push skipped: patient_id=%s alert_id=%s status=cooldown_skipped",
                patient_id,
                alert_id,
            )
            await self._save_alert_doc(
                alert_id,
                {
                    **base_alert_doc,
                    "recipient_id": guardian_ids[0],
                    "guardians": guardian_ids,
                    "guardians_notified": [],
                    "delivered": False,
                    "delivery_status": "cooldown_skipped",
                },
            )
            return {
                "status": "cooldown_skipped",
                "alert_id": alert_id,
                "guardian_notified": False,
                "has_guardians": True,
            }

        guardians_notified, any_success = await self._dispatch_generic_push(
            guardian_ids=guardian_ids,
            title=title,
            body=body,
            alert_type="triage_yellow",
            patient_id=patient_id,
            alert_id=alert_id,
        )
        delivery_status = "sent" if any_success else "failed"
        await self._save_alert_doc(
            alert_id,
            {
                **base_alert_doc,
                "recipient_id": guardian_ids[0],
                "guardians": guardian_ids,
                "guardians_notified": guardians_notified,
                "delivered": any_success,
                "delivery_status": delivery_status,
            },
        )
        return {
            "status": "alerted" if any_success else "failed",
            "alert_id": alert_id,
            "guardian_notified": any_success,
            "has_guardians": True,
        }


_guardian_alert_agent: GuardianAlertAgent | None = None


def get_guardian_alert_agent(
    guardian_repo: GuardianRepository = Depends(get_guardian_repository),
    user_repo: UserRepository = Depends(get_user_repository),
    notification_service: NotificationService = Depends(get_notification_service),
) -> GuardianAlertAgent:
    """Dependency provider for GuardianAlertAgent."""
    global _guardian_alert_agent
    if _guardian_alert_agent is None:
        actual_guardian_repo = (
            get_guardian_repository()
            if hasattr(guardian_repo, "dependency")
            else guardian_repo
        )
        actual_user_repo = (
            get_user_repository()
            if hasattr(user_repo, "dependency")
            else user_repo
        )
        actual_notification_service = (
            get_notification_service()
            if hasattr(notification_service, "dependency")
            else notification_service
        )
        _guardian_alert_agent = GuardianAlertAgent(
            guardian_repo=actual_guardian_repo,
            user_repo=actual_user_repo,
            notification_service=actual_notification_service,
        )
    return _guardian_alert_agent


def set_guardian_alert_agent(agent: GuardianAlertAgent | None) -> None:
    """Override GuardianAlertAgent (e.g. for testing)."""
    global _guardian_alert_agent
    _guardian_alert_agent = agent
