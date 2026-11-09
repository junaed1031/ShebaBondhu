from datetime import timedelta
from typing import Any
import uuid

from app.core.config import get_settings
from app.core.datetime_utils import (
    build_scheduled_at,
    deterministic_dose_id,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
    today_dhaka_str,
)
from app.core.errors import NotFoundError
from app.modules.medicine.repository import (
    MedicineRepository,
    get_medicine_repository,
)
from app.modules.medicine.schemas import MedicineCreate, MedicineUpdate


class MedicineService:
    def __init__(self, medicine_repo: MedicineRepository | None = None) -> None:
        self.medicine_repo = medicine_repo or get_medicine_repository()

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
        self, user_id: str, data: MedicineCreate
    ) -> dict[str, Any]:
        med_id = f"med-{uuid.uuid4().hex[:8]}"
        now = now_dhaka()
        now_iso = to_iso_dhaka(now)
        today_str = today_dhaka_str()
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
                    dose_data = {
                        "id": dose_id,
                        "medicine_id": med_id,
                        "medicine_name": data.name,
                        "scheduled_date": today_str,
                        "scheduled_time": t,
                        "scheduled_at": to_iso_dhaka(dose_dt),
                        "status": "pending",
                        "taken_at": None,
                        "taken_late": False,
                        "marked_missed_at": None,
                        "created_at": now_iso,
                    }
                    await self.medicine_repo.create_dose_log(user_id, dose_data)
            await self.recalculate_daily_summary(user_id, today_str)

        return med_doc

    async def update_medicine(
        self, user_id: str, medicine_id: str, data: MedicineUpdate
    ) -> dict[str, Any]:
        existing = await self.medicine_repo.get_medicine(user_id, medicine_id)
        if not existing:
            raise NotFoundError(
                message="Medicine not found",
                error_code="NOT_FOUND",
            )

        now = now_dhaka()
        now_iso = to_iso_dhaka(now)
        today_str = today_dhaka_str()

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
                if sched_dt > now:
                    await self.medicine_repo.delete_dose_log(user_id, d["id"])

        # If medicine remains active today, create updated future pending doses
        is_active = updated_doc.get("is_active", True)
        start_date = updated_doc.get("start_date", "")
        end_date = updated_doc.get("end_date")
        if is_active and start_date <= today_str and (not end_date or end_date >= today_str):
            for t in updated_doc.get("times", []):
                dose_dt = build_scheduled_at(today_str, t)
                if dose_dt > now:
                    dose_id = deterministic_dose_id(today_str, t, medicine_id)
                    existing_dose = await self.medicine_repo.get_dose_log(user_id, dose_id)
                    if not existing_dose:
                        dose_data = {
                            "id": dose_id,
                            "medicine_id": medicine_id,
                            "medicine_name": updated_doc.get("name", ""),
                            "scheduled_date": today_str,
                            "scheduled_time": t,
                            "scheduled_at": to_iso_dhaka(dose_dt),
                            "status": "pending",
                            "taken_at": None,
                            "taken_late": False,
                            "marked_missed_at": None,
                            "created_at": now_iso,
                        }
                        await self.medicine_repo.create_dose_log(user_id, dose_data)

        await self.recalculate_daily_summary(user_id, today_str)
        return updated_doc

    async def delete_medicine(
        self, user_id: str, medicine_id: str
    ) -> dict[str, Any]:
        existing = await self.medicine_repo.get_medicine(user_id, medicine_id)
        if not existing:
            raise NotFoundError(
                message="Medicine not found",
                error_code="NOT_FOUND",
            )

        now = now_dhaka()
        now_iso = to_iso_dhaka(now)
        today_str = today_dhaka_str()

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
                if sched_dt > now:
                    await self.medicine_repo.delete_dose_log(user_id, d["id"])

        await self.recalculate_daily_summary(user_id, today_str)
        return updated_doc

    async def get_today_doses(self, user_id: str) -> dict[str, Any]:
        today_str = today_dhaka_str()
        now = now_dhaka()
        now_iso = to_iso_dhaka(now)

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
                    dose_data = {
                        "id": dose_id,
                        "medicine_id": med["id"],
                        "medicine_name": med.get("name", ""),
                        "scheduled_date": today_str,
                        "scheduled_time": t,
                        "scheduled_at": to_iso_dhaka(dose_dt),
                        "status": "pending",
                        "taken_at": None,
                        "taken_late": False,
                        "marked_missed_at": None,
                        "created_at": now_iso,
                    }
                    await self.medicine_repo.create_dose_log(user_id, dose_data)

        summary = await self.recalculate_daily_summary(user_id, today_str)
        raw_doses = await self.medicine_repo.list_dose_logs_for_date(user_id, today_str)
        sorted_doses = sorted(raw_doses, key=lambda d: d.get("scheduled_time", ""))

        return {
            "date": today_str,
            "doses": sorted_doses,
            "summary": {
                "total": summary["total_doses"],
                "taken": summary["taken_doses"],
                "missed": summary["missed_doses"],
                "pending": summary["pending_doses"],
                "due": summary["due_doses"],
                "adherence_pct": summary["adherence_pct"],
                "adherence_status": summary["adherence_status"],
            },
        }

    async def generate_doses_for_all_patients(self) -> dict[str, Any]:
        today_str = today_dhaka_str()
        now = now_dhaka()
        now_iso = to_iso_dhaka(now)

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
                        dose_data = {
                            "id": dose_id,
                            "medicine_id": med["id"],
                            "medicine_name": med.get("name", ""),
                            "scheduled_date": today_str,
                            "scheduled_time": t,
                            "scheduled_at": to_iso_dhaka(dose_dt),
                            "status": "pending",
                            "taken_at": None,
                            "taken_late": False,
                            "marked_missed_at": None,
                            "created_at": now_iso,
                        }
                        await self.medicine_repo.create_dose_log(uid, dose_data)
                        doses_created += 1

            await self.recalculate_daily_summary(uid, today_str)
            users_processed += 1

        return {
            "users_processed": users_processed,
            "doses_created": doses_created,
            "run_at": now_iso,
        }

    async def recalculate_daily_summary(
        self, user_id: str, date_str: str
    ) -> dict[str, Any]:
        dose_logs = await self.medicine_repo.list_dose_logs_for_date(user_id, date_str)
        total_doses = len(dose_logs)
        taken_doses = sum(1 for d in dose_logs if d.get("status") == "taken")
        missed_doses = sum(1 for d in dose_logs if d.get("status") == "missed")
        pending_doses = sum(1 for d in dose_logs if d.get("status") == "pending")

        settings = get_settings()
        grace_minutes = settings.MISSED_GRACE_MINUTES
        now = now_dhaka()

        overdue_pending = 0
        for d in dose_logs:
            if d.get("status") == "pending":
                sched_time = d.get("scheduled_time", "00:00")
                sched_at = build_scheduled_at(date_str, sched_time)
                cutoff = sched_at + timedelta(minutes=grace_minutes)
                if cutoff < now:
                    overdue_pending += 1

        due_doses = taken_doses + missed_doses + overdue_pending

        if due_doses == 0:
            adherence_pct = 100
            adherence_status = "green"
        else:
            adherence_pct = round((taken_doses / due_doses) * 100)
            if missed_doses >= 2 or adherence_pct < 50:
                adherence_status = "red"
            elif adherence_pct >= 80:
                adherence_status = "green"
            else:
                adherence_status = "yellow"

        existing = await self.medicine_repo.get_daily_summary(user_id, date_str)
        summary_doc: dict[str, Any] = {
            "date": date_str,
            "total_doses": total_doses,
            "taken_doses": taken_doses,
            "missed_doses": missed_doses,
            "pending_doses": pending_doses,
            "due_doses": due_doses,
            "adherence_pct": adherence_pct,
            "adherence_status": adherence_status,
            "latest_sugar": existing.get("latest_sugar") if existing else None,
            "latest_bp": existing.get("latest_bp") if existing else None,
            "has_emergency": existing.get("has_emergency", False) if existing else False,
            "updated_at": to_iso_dhaka(now),
        }
        await self.medicine_repo.save_daily_summary(user_id, date_str, summary_doc)
        return summary_doc


_medicine_service: MedicineService | None = None


from fastapi import Depends


def get_medicine_service(
    repo: MedicineRepository = Depends(get_medicine_repository),
) -> MedicineService:
    return MedicineService(medicine_repo=repo)
