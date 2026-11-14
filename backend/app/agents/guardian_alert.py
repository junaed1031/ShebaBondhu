import logging
from typing import Any
import uuid

from fastapi import Depends

from app.core.datetime_utils import now_dhaka, to_iso_dhaka
from app.core.firebase import get_firestore_client
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.guardian.repository import GuardianRepository, get_guardian_repository
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import NotificationService, get_notification_service

logger = logging.getLogger(__name__)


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
