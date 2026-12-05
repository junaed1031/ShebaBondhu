from collections import defaultdict
from datetime import datetime, timedelta
import logging
from typing import Any

from fastapi import Depends

from app.agents.guardian_alert import GuardianAlertAgent, get_guardian_alert_agent
from app.core.config import Settings, get_settings
from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.firebase import get_firestore_client
from app.modules.medicine.repository import MedicineRepository, get_medicine_repository
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import NotificationService, get_notification_service

logger = logging.getLogger(__name__)


class CronService:
    def __init__(
        self,
        medicine_repo: MedicineRepository | None = None,
        guardian_alert_agent: GuardianAlertAgent | None = None,
        notification_service: NotificationService | None = None,
        settings: Settings | None = None,
        db: Any = None,
    ) -> None:
        self.medicine_repo = (
            get_medicine_repository()
            if medicine_repo is None or hasattr(medicine_repo, "dependency")
            else medicine_repo
        )
        self.guardian_alert_agent = (
            get_guardian_alert_agent()
            if guardian_alert_agent is None or hasattr(guardian_alert_agent, "dependency")
            else guardian_alert_agent
        )
        self.notification_service = (
            get_notification_service()
            if notification_service is None or hasattr(notification_service, "dependency")
            else notification_service
        )
        self._settings = (
            None
            if settings is None or hasattr(settings, "dependency")
            else settings
        )
        self._db = db

    @property
    def settings(self) -> Settings:
        return self._settings if self._settings is not None else get_settings()

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    async def process_missed_doses(self, now: Any | None = None) -> dict[str, Any]:
        """
        1. Before the missed-dose step, send a generic patient pre-alert nudge
           for pending doses in [now - MISSED_GRACE_MINUTES, now - (MISSED_GRACE_MINUTES - PRE_ALERT_MINUTES))
           that have prealert_sent_at unset (skipped when MISSED_GRACE_MINUTES < 2 * PRE_ALERT_MINUTES).
        2. Detect overdue pending doses using collection-group query on dose_logs:
             status == "pending" AND scheduled_at < now - MISSED_GRACE_MINUTES.
           Mark missed in transaction, update daily_summary, and send ONE push per patient
           to active guardians via GuardianAlertAgent (never repeating for missed_alert_sent_at).
        """
        if isinstance(now, datetime):
            now_dt = (
                now.replace(tzinfo=DHAKA_TZ)
                if now.tzinfo is None
                else now.astimezone(DHAKA_TZ)
            )
        elif isinstance(now, str):
            now_dt = parse_datetime_dhaka(now) or now_dhaka()
        else:
            now_dt = now_dhaka()
        now_iso = to_iso_dhaka(now_dt)
        grace_minutes = self.settings.MISSED_GRACE_MINUTES
        pre_alert_minutes = self.settings.PRE_ALERT_MINUTES
        cutoff_dt = now_dt - timedelta(minutes=grace_minutes)
        cutoff_iso = to_iso_dhaka(cutoff_dt)

        # 0. Patient pre-alert nudge (before missed-dose step)
        prealerts_sent = 0
        if pre_alert_minutes > 0 and grace_minutes >= 2 * pre_alert_minutes:
            prealert_cutoff_dt = now_dt - timedelta(
                minutes=grace_minutes - pre_alert_minutes
            )
            prealert_cutoff_iso = to_iso_dhaka(prealert_cutoff_dt)
            prealert_docs = await self.medicine_repo.query_prealert_pending_doses(
                missed_cutoff_iso=cutoff_iso,
                prealert_cutoff_iso=prealert_cutoff_iso,
                limit=500,
            )
            for doc in prealert_docs:
                raw_data = doc.to_dict() or {}
                if raw_data.get("prealert_sent_at") or raw_data.get("missed_alert_sent_at"):
                    continue
                patient_id = self.medicine_repo.extract_patient_id(doc)
                dose_id = doc.id
                if not patient_id or not dose_id:
                    continue

                claimed_dose, was_claimed = (
                    await self.medicine_repo.claim_dose_prealert_in_transaction(
                        user_id=patient_id,
                        dose_log_id=dose_id,
                        missed_cutoff_iso=cutoff_iso,
                        prealert_cutoff_iso=prealert_cutoff_iso,
                        now=now_dt,
                    )
                )
                if not was_claimed or not claimed_dose:
                    continue

                push_msg = NotificationMessage(
                    title="Did you take your medicine?",
                    body=(
                        f"Did you take your medicine? If it is not marked in about "
                        f"{pre_alert_minutes} minutes, your guardian will be told."
                    ),
                    type="dose_prealert",
                    data={
                        "type": "dose_prealert",
                        "dose_log_id": dose_id,
                    },
                )
                try:
                    sent = await self.notification_service.notify(patient_id, push_msg)
                    if sent:
                        prealerts_sent += 1
                except Exception as exc:
                    logger.warning(
                        "Failed to send pre-alert push for user %s: %s",
                        patient_id,
                        type(exc).__name__,
                    )

        # 1. Collection-group query on dose_logs (at most 500)
        overdue_docs = await self.medicine_repo.query_overdue_pending_doses(
            cutoff_iso=cutoff_iso,
            limit=500,
        )

        doses_marked_missed = 0
        patients_newly_missed: dict[str, list[dict[str, Any]]] = defaultdict(list)

        # 2. Process each overdue dose in transaction
        for doc in overdue_docs:
            patient_id = self.medicine_repo.extract_patient_id(doc)
            dose_id = doc.id

            if not patient_id or not dose_id:
                continue

            marked_dose, was_marked = await self.medicine_repo.mark_dose_missed_in_transaction(
                user_id=patient_id,
                dose_log_id=dose_id,
                now=now_dt,
            )

            if was_marked and marked_dose:
                doses_marked_missed += 1
                # Never send a second missed alert for a dose that already has missed_alert_sent_at
                if not marked_dose.get("missed_alert_sent_at"):
                    patients_newly_missed[patient_id].append(marked_dose)

        # 3. Alert active guardians grouped by patient
        patients_alerted = 0
        alerts_failed = 0
        skipped_no_guardians = 0

        for patient_id, missed_doses in patients_newly_missed.items():
            try:
                alert_res = await self.guardian_alert_agent.send_missed_dose_alert(
                    patient_id=patient_id,
                    missed_doses=missed_doses,
                    now=now_dt,
                )
                status = alert_res.get("status")
                if status == "alerted":
                    patients_alerted += 1
                    for d in missed_doses:
                        d_id = d.get("id")
                        if d_id:
                            try:
                                await self.medicine_repo.set_missed_alert_sent_at(
                                    patient_id, str(d_id), now_iso
                                )
                            except Exception as exc:
                                logger.warning(
                                    "Failed to stamp missed_alert_sent_at for %s/%s: %s",
                                    patient_id,
                                    d_id,
                                    type(exc).__name__,
                                )
                elif status == "failed":
                    alerts_failed += 1
                elif status == "skipped_no_guardians":
                    skipped_no_guardians += 1
            except Exception as exc:
                logger.error(
                    "Unexpected error in alert sending for patient %s: %s",
                    patient_id,
                    type(exc).__name__,
                )
                alerts_failed += 1

        return {
            "doses_marked_missed": doses_marked_missed,
            "patients_alerted": patients_alerted,
            "alerts_failed": alerts_failed,
            "skipped_no_guardians": skipped_no_guardians,
            "prealerts_sent": prealerts_sent,
        }


_cron_service: CronService | None = None


def get_cron_service(
    medicine_repo: MedicineRepository = Depends(get_medicine_repository),
    guardian_alert_agent: GuardianAlertAgent = Depends(get_guardian_alert_agent),
    notification_service: NotificationService = Depends(get_notification_service),
    settings: Settings = Depends(get_settings),
) -> CronService:
    """Dependency provider for CronService."""
    global _cron_service
    if _cron_service is None:
        actual_medicine_repo = (
            get_medicine_repository()
            if hasattr(medicine_repo, "dependency")
            else medicine_repo
        )
        actual_guardian_alert_agent = (
            get_guardian_alert_agent()
            if hasattr(guardian_alert_agent, "dependency")
            else guardian_alert_agent
        )
        actual_notification_service = (
            get_notification_service()
            if hasattr(notification_service, "dependency")
            else notification_service
        )
        actual_settings = (
            None
            if settings is None or hasattr(settings, "dependency") or settings is get_settings()
            else settings
        )
        _cron_service = CronService(
            medicine_repo=actual_medicine_repo,
            guardian_alert_agent=actual_guardian_alert_agent,
            notification_service=actual_notification_service,
            settings=actual_settings,
        )
    return _cron_service


def set_cron_service(svc: CronService | None) -> None:
    """Override CronService (e.g. for testing)."""
    global _cron_service
    _cron_service = svc
