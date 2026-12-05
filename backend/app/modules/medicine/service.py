from datetime import datetime, timedelta
import logging
from typing import Any
import uuid

from app.core.config import get_settings
from app.core.datetime_utils import (
    DHAKA_TZ,
    build_scheduled_at,
    deterministic_dose_id,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.errors import NotFoundError, ValidationError
from app.modules.medicine.adherence import (
    compute_adherence,
    compute_available_from,
    compute_can_undo,
)
from app.modules.medicine.repository import (
    MedicineRepository,
    get_medicine_repository,
)
from app.modules.medicine.schemas import MedicineCreate, MedicineUpdate

logger = logging.getLogger(__name__)


def _normalize_now(now: Any | None) -> datetime:
    if isinstance(now, datetime):
        if now.tzinfo is None:
            return now.replace(tzinfo=DHAKA_TZ)
        return now.astimezone(DHAKA_TZ)
    if isinstance(now, str):
        parsed = parse_datetime_dhaka(now)
        if parsed is not None:
            return parsed
    return now_dhaka()


def _new_dose_log_doc(
    *,
    dose_id: str,
    medicine_id: str,
    medicine_name: str,
    scheduled_date: str,
    scheduled_time: str,
    dose_dt: datetime,
    now_iso: str,
) -> dict[str, Any]:
    return {
        "id": dose_id,
        "medicine_id": medicine_id,
        "medicine_name": medicine_name,
        "scheduled_date": scheduled_date,
        "scheduled_time": scheduled_time,
        "scheduled_at": to_iso_dhaka(dose_dt),
        "status": "pending",
        "taken_at": None,
        "recorded_at": None,
        "is_late": False,
        "taken_late": False,
        "recorded_after_alert": False,
        "marked_missed_at": None,
        "missed_alert_sent_at": None,
        "prealert_sent_at": None,
        "undo_count": 0,
        "status_history": [],
        "created_at": now_iso,
    }


class MedicineService:
    def __init__(
        self,
        medicine_repo: MedicineRepository | None = None,
        guardian_alert_agent: Any | None = None,
    ) -> None:
        self.medicine_repo = medicine_repo or get_medicine_repository()
        self.guardian_alert_agent = guardian_alert_agent

    async def list_medicines(
        self, user_id: str, active_only: bool = True
    ) -> list[dict[str, Any]]:
        return await self.medicine_repo.list_medicines(user_id, active_only=active_only)

    async def get_medicine(self, user_id: str, medicine_id: str) -> dict[str, Any]:
        med = await self.medicine_repo.get_medicine(user_id, medicine_id)
        if not med:
            raise NotFoundError(
                message="Medicine not found",
                error_code="NOT_FOUND",
            )
        return med

    async def create_medicine(
        self, user_id: str, data: MedicineCreate, now: Any | None = None
    ) -> dict[str, Any]:
        med_id = f"med-{uuid.uuid4().hex[:8]}"
        now_dt = _normalize_now(now) if now is not None else now_dhaka()
        now_iso = to_iso_dhaka(now_dt)
        today_str = now_dt.strftime("%Y-%m-%d")
        start_date = data.start_date or today_str

        med_doc: dict[str, Any] = {
            "id": med_id,
            "name": data.name,
            "dose": data.dose,
            "frequency": data.frequency,
            "times": data.times,
            "instructions": data.instructions,
            "prescribed_by": data.prescribed_by or "self",
            "start_date": start_date,
            "end_date": data.end_date,
            "is_active": True,
            "created_at": now_iso,
            "updated_at": now_iso,
        }
        await self.medicine_repo.create_medicine(user_id, med_doc)

        # Generate doses for today if medicine is active today
        if start_date <= today_str and (data.end_date is None or data.end_date >= today_str):
            for t in data.times:
                dose_id = deterministic_dose_id(today_str, t, med_id)
                existing_dose = await self.medicine_repo.get_dose_log(user_id, dose_id)
                if not existing_dose:
                    dose_dt = build_scheduled_at(today_str, t)
                    dose_data = _new_dose_log_doc(
                        dose_id=dose_id,
                        medicine_id=med_id,
                        medicine_name=data.name,
                        scheduled_date=today_str,
                        scheduled_time=t,
                        dose_dt=dose_dt,
                        now_iso=now_iso,
                    )
                    await self.medicine_repo.create_dose_log(user_id, dose_data)
            await self.recalculate_daily_summary(user_id, today_str, now=now_dt)

        return med_doc

    async def update_medicine(
        self,
        user_id: str,
        medicine_id: str,
        data: MedicineUpdate,
        now: Any | None = None,
    ) -> dict[str, Any]:
        existing = await self.medicine_repo.get_medicine(user_id, medicine_id)
        if not existing:
            raise NotFoundError(
                message="Medicine not found",
                error_code="NOT_FOUND",
            )

        now_dt = _normalize_now(now) if now is not None else now_dhaka()
        now_iso = to_iso_dhaka(now_dt)
        today_str = now_dt.strftime("%Y-%m-%d")

        update_fields: dict[str, Any] = {}
        for field in [
            "name",
            "dose",
            "frequency",
            "times",
            "instructions",
            "prescribed_by",
            "start_date",
            "end_date",
            "is_active",
        ]:
            val = getattr(data, field, None)
            if val is not None:
                update_fields[field] = val

        update_fields["updated_at"] = now_iso
        updated_doc = await self.medicine_repo.update_medicine(
            user_id, medicine_id, update_fields
        )
        if not updated_doc:
            updated_doc = {**existing, **update_fields}

        # Handle future pending doses (scheduled_at > now and status == "pending")
        existing_doses = await self.medicine_repo.list_dose_logs_for_date(
            user_id, today_str
        )
        for d in existing_doses:
            if d.get("medicine_id") == medicine_id and d.get("status") == "pending":
                sched_dt = parse_datetime_dhaka(d.get("scheduled_at"))
                if not sched_dt:
                    sched_dt = build_scheduled_at(today_str, d.get("scheduled_time", "00:00"))
                if sched_dt > now_dt:
                    await self.medicine_repo.delete_dose_log(user_id, d["id"])

        # If medicine remains active today, create updated future pending doses
        is_active = updated_doc.get("is_active", True)
        start_date = updated_doc.get("start_date", "")
        end_date = updated_doc.get("end_date")
        if is_active and start_date <= today_str and (not end_date or end_date >= today_str):
            for t in updated_doc.get("times", []):
                dose_dt = build_scheduled_at(today_str, t)
                if dose_dt > now_dt:
                    dose_id = deterministic_dose_id(today_str, t, medicine_id)
                    existing_dose = await self.medicine_repo.get_dose_log(user_id, dose_id)
                    if not existing_dose:
                        dose_data = _new_dose_log_doc(
                            dose_id=dose_id,
                            medicine_id=medicine_id,
                            medicine_name=updated_doc.get("name", ""),
                            scheduled_date=today_str,
                            scheduled_time=t,
                            dose_dt=dose_dt,
                            now_iso=now_iso,
                        )
                        await self.medicine_repo.create_dose_log(user_id, dose_data)

        await self.recalculate_daily_summary(user_id, today_str, now=now_dt)
        return updated_doc

    async def delete_medicine(
        self, user_id: str, medicine_id: str, now: Any | None = None
    ) -> dict[str, Any]:
        existing = await self.medicine_repo.get_medicine(user_id, medicine_id)
        if not existing:
            raise NotFoundError(
                message="Medicine not found",
                error_code="NOT_FOUND",
            )

        now_dt = _normalize_now(now) if now is not None else now_dhaka()
        now_iso = to_iso_dhaka(now_dt)
        today_str = now_dt.strftime("%Y-%m-%d")

        # Soft delete: sets is_active = false
        update_data = {
            "is_active": False,
            "updated_at": now_iso,
        }
        updated_doc = await self.medicine_repo.update_medicine(
            user_id, medicine_id, update_data
        )
        if not updated_doc:
            updated_doc = {**existing, **update_data}

        # Delete future pending doses (never taken or missed ones)
        existing_doses = await self.medicine_repo.list_dose_logs_for_date(
            user_id, today_str
        )
        for d in existing_doses:
            if d.get("medicine_id") == medicine_id and d.get("status") == "pending":
                sched_dt = parse_datetime_dhaka(d.get("scheduled_at"))
                if not sched_dt:
                    sched_dt = build_scheduled_at(today_str, d.get("scheduled_time", "00:00"))
                if sched_dt > now_dt:
                    await self.medicine_repo.delete_dose_log(user_id, d["id"])

        await self.recalculate_daily_summary(user_id, today_str, now=now_dt)
        return updated_doc

    async def get_today_doses(
        self, user_id: str, now: Any | None = None
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        today_str = now_dt.strftime("%Y-%m-%d")
        now_iso = to_iso_dhaka(now_dt)
        early_window_minutes = get_settings().DOSE_EARLY_WINDOW_MINUTES

        # Lazy dose generation for today's active medicines
        active_medicines = await self.medicine_repo.list_medicines(user_id, active_only=True)
        for med in active_medicines:
            start_date = med.get("start_date")
            end_date = med.get("end_date")
            if start_date and start_date > today_str:
                continue
            if end_date and end_date < today_str:
                continue
            for t in med.get("times", []):
                dose_id = deterministic_dose_id(today_str, t, med["id"])
                existing_dose = await self.medicine_repo.get_dose_log(user_id, dose_id)
                if not existing_dose:
                    dose_dt = build_scheduled_at(today_str, t)
                    dose_data = _new_dose_log_doc(
                        dose_id=dose_id,
                        medicine_id=med["id"],
                        medicine_name=med.get("name", ""),
                        scheduled_date=today_str,
                        scheduled_time=t,
                        dose_dt=dose_dt,
                        now_iso=now_iso,
                    )
                    await self.medicine_repo.create_dose_log(user_id, dose_data)

        summary = await self.recalculate_daily_summary(user_id, today_str, now=now_dt)
        raw_doses = await self.medicine_repo.list_dose_logs_for_date(user_id, today_str)
        sorted_doses = sorted(raw_doses, key=lambda d: d.get("scheduled_time", ""))

        enriched_doses: list[dict[str, Any]] = []
        for d in sorted_doses:
            sched_dt = parse_datetime_dhaka(d.get("scheduled_at"))
            if not sched_dt:
                sched_dt = build_scheduled_at(
                    d.get("scheduled_date") or today_str,
                    d.get("scheduled_time") or "00:00",
                )
            available_from_iso = to_iso_dhaka(
                compute_available_from(sched_dt, early_window_minutes)
            )
            raw_is_late = d.get("is_late")
            if raw_is_late is None:
                raw_is_late = d.get("taken_late", False)
            is_late = bool(raw_is_late)
            enriched_doses.append(
                {
                    **d,
                    "available_from": available_from_iso,
                    "can_undo": compute_can_undo(d, today_str),
                    "taken_at": d.get("taken_at"),
                    "recorded_at": d.get("recorded_at"),
                    "is_late": is_late,
                    "taken_late": is_late,
                    "recorded_after_alert": bool(d.get("recorded_after_alert", False)),
                }
            )

        return {
            "date": today_str,
            "doses": enriched_doses,
            "summary": {
                "total": summary["total_doses"],
                "taken": summary["taken_doses"],
                "missed": summary["missed_doses"],
                "pending": summary["pending_doses"],
                "due": summary["due_doses"],
                "late_count": summary.get("late_count", 0),
                "adherence_pct": summary["adherence_pct"],
                "adherence_status": summary["adherence_status"],
            },
        }

    async def generate_doses_for_all_patients(
        self, now: Any | None = None
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        today_str = now_dt.strftime("%Y-%m-%d")
        now_iso = to_iso_dhaka(now_dt)

        patients = await self.medicine_repo.list_all_patients()
        users_processed = 0
        doses_created = 0

        for patient in patients:
            uid = patient.get("uid") or patient.get("id")
            if not uid or patient.get("is_active") is False:
                continue

            active_medicines = await self.medicine_repo.list_medicines(uid, active_only=True)
            for med in active_medicines:
                start_date = med.get("start_date")
                end_date = med.get("end_date")
                if start_date and start_date > today_str:
                    continue
                if end_date and end_date < today_str:
                    continue

                for t in med.get("times", []):
                    dose_id = deterministic_dose_id(today_str, t, med["id"])
                    existing_dose = await self.medicine_repo.get_dose_log(uid, dose_id)
                    if not existing_dose:
                        dose_dt = build_scheduled_at(today_str, t)
                        dose_data = _new_dose_log_doc(
                            dose_id=dose_id,
                            medicine_id=med["id"],
                            medicine_name=med.get("name", ""),
                            scheduled_date=today_str,
                            scheduled_time=t,
                            dose_dt=dose_dt,
                            now_iso=now_iso,
                        )
                        await self.medicine_repo.create_dose_log(uid, dose_data)
                        doses_created += 1

            await self.recalculate_daily_summary(uid, today_str, now=now_dt)
            users_processed += 1

        return {
            "users_processed": users_processed,
            "doses_created": doses_created,
            "run_at": now_iso,
        }

    async def record_dose(
        self,
        user_id: str,
        dose_log_id: str,
        taken_at: str | None = None,
        now: Any | None = None,
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        today_str = now_dt.strftime("%Y-%m-%d")
        now_iso = to_iso_dhaka(now_dt)

        if taken_at is not None:
            parsed_dt = parse_datetime_dhaka(taken_at)
            if not parsed_dt:
                raise ValidationError(
                    message="Invalid taken_at format. Must be ISO 8601.",
                    status_code=422,
                    error_code="VALIDATION_ERROR",
                )
            taken_at_str = to_iso_dhaka(parsed_dt)
            taken_at_dt = parsed_dt
        else:
            taken_at_str = now_iso
            taken_at_dt = now_dt

        settings = get_settings()
        grace_minutes = settings.MISSED_GRACE_MINUTES
        early_window_minutes = settings.DOSE_EARLY_WINDOW_MINUTES

        dose_data, changed = await self.medicine_repo.record_dose_in_transaction(
            user_id=user_id,
            dose_log_id=dose_log_id,
            taken_at_str=taken_at_str,
            taken_at_dt=taken_at_dt,
            today_str=today_str,
            now=now_dt,
            grace_minutes=grace_minutes,
            early_window_minutes=early_window_minutes,
        )

        if changed:
            try:
                from app.agents.guardian_alert import get_guardian_alert_agent

                agent = self.guardian_alert_agent or get_guardian_alert_agent()
                await agent.handle_dose_recorded(
                    patient_id=user_id,
                    dose_data=dose_data,
                    now=now_dt,
                )
            except Exception as exc:
                logger.warning(
                    "Failed to run guardian alert hook for user %s: %s",
                    user_id,
                    type(exc).__name__,
                )

        raw_is_late = dose_data.get("is_late")
        if raw_is_late is None:
            raw_is_late = dose_data.get("taken_late", False)
        is_late = bool(raw_is_late)

        return {
            "id": dose_data.get("id", dose_log_id),
            "status": dose_data.get("status", "taken"),
            "taken_at": dose_data.get("taken_at"),
            "recorded_at": dose_data.get("recorded_at"),
            "is_late": is_late,
            "taken_late": is_late,
            "recorded_after_alert": bool(dose_data.get("recorded_after_alert", False)),
            "can_undo": compute_can_undo(dose_data, today_str),
        }

    async def undo_dose(
        self,
        user_id: str,
        dose_log_id: str,
        now: Any | None = None,
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        today_str = now_dt.strftime("%Y-%m-%d")

        dose_data = await self.medicine_repo.undo_dose_in_transaction(
            user_id=user_id,
            dose_log_id=dose_log_id,
            today_str=today_str,
            now=now_dt,
        )

        return {
            "id": dose_data.get("id", dose_log_id),
            "status": dose_data.get("status", "pending"),
            "taken_at": None,
            "recorded_at": None,
            "is_late": False,
            "taken_late": False,
            "recorded_after_alert": False,
            "can_undo": False,
            "undo_count": int(dose_data.get("undo_count") or 0),
        }

    async def get_adherence(
        self,
        user_id: str,
        days: int = 7,
        now: Any | None = None,
    ) -> dict[str, Any]:
        now_dt = now or now_dhaka()
        today_dt = now_dt.date()

        days_list: list[dict[str, Any]] = []
        for i in range(days):
            cur_date = today_dt - timedelta(days=i)
            cur_date_str = cur_date.strftime("%Y-%m-%d")

            doses = await self.medicine_repo.list_dose_logs_for_date(user_id, cur_date_str)
            adherence_res = compute_adherence(doses, now_dt)

            days_list.append({
                "date": cur_date_str,
                "adherence_pct": adherence_res["adherence_pct"],
                "status": adherence_res["status"],
            })

        valid_pcts = [d["adherence_pct"] for d in days_list if d["adherence_pct"] is not None]
        average_pct = round(sum(valid_pcts) / len(valid_pcts), 1) if valid_pcts else None

        return {
            "days": days_list,
            "average_pct": average_pct,
        }

    async def recalculate_daily_summary(
        self, user_id: str, date_str: str, now: Any | None = None
    ) -> dict[str, Any]:
        dose_logs = await self.medicine_repo.list_dose_logs_for_date(user_id, date_str)
        now_dt = now or now_dhaka()

        adherence_res = compute_adherence(dose_logs, now_dt)

        existing = await self.medicine_repo.get_daily_summary(user_id, date_str)
        summary_doc: dict[str, Any] = {
            "date": date_str,
            "total_doses": adherence_res["total"],
            "taken_doses": adherence_res["taken"],
            "missed_doses": adherence_res["missed"],
            "pending_doses": adherence_res["pending"],
            "due_doses": adherence_res["due"],
            "late_count": adherence_res["late_count"],
            "adherence_pct": adherence_res["adherence_pct"],
            "adherence_status": adherence_res["status"],
            "latest_sugar": existing.get("latest_sugar") if existing else None,
            "latest_bp": existing.get("latest_bp") if existing else None,
            "has_emergency": existing.get("has_emergency", False) if existing else False,
            "updated_at": to_iso_dhaka(now_dt),
        }
        await self.medicine_repo.save_daily_summary(user_id, date_str, summary_doc)
        return summary_doc

    async def get_today_adherence_status(
        self,
        user_id: str,
        now: Any | None = None,
    ) -> str:
        """
        Read-only helper returning today's adherence color status ('green'|'yellow'|'red')
        computed from today's dose_logs using compute_adherence (zero writes).
        """
        now_dt = now or now_dhaka()
        today_str = now_dt.strftime("%Y-%m-%d")
        doses = await self.medicine_repo.list_dose_logs_for_date(user_id, today_str)
        adherence_res = compute_adherence(doses, now_dt)
        return str(adherence_res["status"])

    async def get_patient_status_for_guardian(
        self,
        user_id: str,
        days: int = 7,
        now: Any | None = None,
    ) -> dict[str, Any]:
        """
        Read-only helper for the guardian dashboard status endpoint.
        Reads only today's dose_logs (plus unique medicine docs for dose text)
        and the last `days` daily_summaries docs (no scanning of old dose_logs or readings).
        """
        now_dt = now or now_dhaka()
        today_dt = now_dt.date()
        today_str = today_dt.strftime("%Y-%m-%d")

        raw_doses = await self.medicine_repo.list_dose_logs_for_date(user_id, today_str)
        sorted_raw_doses = sorted(raw_doses, key=lambda d: d.get("scheduled_time", ""))

        # Resolve dose text (e.g. "500mg") cheaply for medicines present in today's doses
        med_ids_needed = {
            str(d.get("medicine_id") or "")
            for d in sorted_raw_doses
            if d.get("medicine_id") and not d.get("dose")
        }
        med_info_map: dict[str, dict[str, Any]] = {}
        for med_id in med_ids_needed:
            med_doc = await self.medicine_repo.get_medicine(user_id, med_id)
            if med_doc:
                med_info_map[med_id] = med_doc

        doses_out: list[dict[str, Any]] = []
        for d in sorted_raw_doses:
            med_id = str(d.get("medicine_id") or "")
            med_doc = med_info_map.get(med_id, {})
            raw_is_late = d.get("is_late")
            if raw_is_late is None:
                raw_is_late = d.get("taken_late", False)
            is_late = bool(raw_is_late)
            doses_out.append(
                {
                    "medicine_name": d.get("medicine_name") or med_doc.get("name") or "",
                    "dose": d.get("dose") or med_doc.get("dose") or "",
                    "scheduled_time": d.get("scheduled_time", ""),
                    "status": d.get("status", "pending"),
                    "taken_at": d.get("taken_at"),
                    "recorded_at": d.get("recorded_at"),
                    "is_late": is_late,
                    "taken_late": is_late,
                    "recorded_after_alert": bool(d.get("recorded_after_alert", False)),
                }
            )

        today_adh = compute_adherence(raw_doses, now_dt)

        weekly_adherence: list[dict[str, Any]] = []
        latest_sugar: dict[str, Any] | None = None
        latest_bp: dict[str, Any] | None = None
        has_emergency = False

        for i in range(days):
            cur_date_str = (today_dt - timedelta(days=i)).strftime("%Y-%m-%d")
            summary = await self.medicine_repo.get_daily_summary(user_id, cur_date_str)

            if i == 0:
                weekly_adherence.append(
                    {
                        "date": today_str,
                        "adherence_pct": today_adh["adherence_pct"],
                        "status": today_adh["status"],
                    }
                )
                if summary:
                    has_emergency = bool(summary.get("has_emergency", False))
            else:
                if summary:
                    weekly_adherence.append(
                        {
                            "date": cur_date_str,
                            "adherence_pct": summary.get("adherence_pct"),
                            "status": summary.get("adherence_status") or "green",
                        }
                    )
                else:
                    weekly_adherence.append(
                        {
                            "date": cur_date_str,
                            "adherence_pct": None,
                            "status": "green",
                        }
                    )

            if summary:
                if latest_sugar is None and isinstance(summary.get("latest_sugar"), dict):
                    s = summary["latest_sugar"]
                    if s.get("value") is not None and s.get("unit") and s.get("measured_at"):
                        latest_sugar = {
                            "value": float(s["value"]),
                            "unit": str(s["unit"]),
                            "context": s.get("context"),
                            "measured_at": str(s["measured_at"]),
                        }
                if latest_bp is None and isinstance(summary.get("latest_bp"), dict):
                    b = summary["latest_bp"]
                    if (
                        b.get("systolic") is not None
                        and b.get("diastolic") is not None
                        and b.get("measured_at")
                    ):
                        latest_bp = {
                            "systolic": int(b["systolic"]),
                            "diastolic": int(b["diastolic"]),
                            "measured_at": str(b["measured_at"]),
                        }

        return {
            "today": {
                "adherence_status": today_adh["status"],
                "adherence_pct": today_adh["adherence_pct"],
                "total_doses": today_adh["total"],
                "taken_doses": today_adh["taken"],
                "missed_doses": today_adh["missed"],
                "pending_doses": today_adh["pending"],
                "doses": doses_out,
                "latest_sugar": latest_sugar,
                "latest_bp": latest_bp,
                "has_emergency": has_emergency,
            },
            "weekly_adherence": weekly_adherence,
        }


_medicine_service: MedicineService | None = None


from fastapi import Depends


def get_medicine_service(
    repo: MedicineRepository | None = Depends(get_medicine_repository),
) -> MedicineService:
    global _medicine_service
    if _medicine_service is not None:
        return _medicine_service
    resolved_repo = (
        get_medicine_repository()
        if repo is None or hasattr(repo, "dependency")
        else repo
    )
    return MedicineService(medicine_repo=resolved_repo)


def set_medicine_service(svc: MedicineService | None) -> None:
    """Override MedicineService (e.g. for testing)."""
    global _medicine_service
    _medicine_service = svc
