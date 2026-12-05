from datetime import datetime, timedelta
from typing import Any

from app.core.datetime_utils import DHAKA_TZ, build_scheduled_at, parse_datetime_dhaka

MAX_UNDO_COUNT = 3


def compute_can_undo(dose_data: dict[str, Any], today_str: str) -> bool:
    """
    A dose can be undone only if it is currently 'taken',
    its scheduled date is today (Asia/Dhaka), and undo_count < MAX_UNDO_COUNT (3).
    """
    if dose_data.get("status") != "taken":
        return False
    dose_date = dose_data.get("scheduled_date")
    if not dose_date:
        dose_id = str(dose_data.get("id") or "")
        parts = dose_id.split("_")
        if len(parts) >= 2 and len(parts[0]) == 8 and parts[0].isdigit():
            dose_date = f"{parts[0][:4]}-{parts[0][4:6]}-{parts[0][6:]}"
    if dose_date != today_str:
        return False
    return int(dose_data.get("undo_count") or 0) < MAX_UNDO_COUNT


def compute_available_from(
    scheduled_at: datetime,
    early_window_minutes: int,
) -> datetime:
    """
    Earliest timestamp a dose can be marked taken:
    scheduled_at - early_window_minutes, clamped to start of the dose's Asia/Dhaka day.
    """
    sched_dhaka = (
        scheduled_at.replace(tzinfo=DHAKA_TZ)
        if scheduled_at.tzinfo is None
        else scheduled_at.astimezone(DHAKA_TZ)
    )
    day_start = sched_dhaka.replace(hour=0, minute=0, second=0, microsecond=0)
    candidate = sched_dhaka - timedelta(minutes=early_window_minutes)
    return max(day_start, candidate)


def append_status_history(
    existing: Any,
    *,
    status: str,
    at: str,
    by: str,
    max_entries: int = 10,
) -> list[dict[str, str]]:
    """Append a {status, at, by} transition entry and keep at most `max_entries` newest entries."""
    history: list[dict[str, str]] = []
    if isinstance(existing, list):
        for entry in existing:
            if isinstance(entry, dict):
                history.append(
                    {
                        "status": str(entry.get("status", "")),
                        "at": str(entry.get("at", "")),
                        "by": str(entry.get("by", "")),
                    }
                )
    history.append({"status": status, "at": at, "by": by})
    if len(history) > max_entries:
        history = history[-max_entries:]
    return history


def compute_adherence(
    doses: list[dict[str, Any] | Any],
    now: datetime,
) -> dict[str, Any]:
    """
    Pure adherence calculation function.
    Never calls datetime.now() inside; relies solely on injected `now`.

    Rules:
    - due doses = taken + missed + overdue pending (pending with scheduled_at earlier than now).
      Pending doses in the future are NOT counted.
    - Pending doses from past days count as missed in this calculation (the cron that really marks them missed comes in Slice 2.3).
    - adherence_pct = taken / due doses * 100. If there are no due doses, adherence_pct is null (None) and status is green.
    - status:
        red if pct < 50 or missed >= 2;
        yellow if pct is 50-79 or there is any overdue pending dose;
        otherwise green.
    """
    if now.tzinfo is None:
        now_aware = now.replace(tzinfo=DHAKA_TZ)
    else:
        now_aware = now.astimezone(DHAKA_TZ)

    now_date = now_aware.date()

    total = len(doses)
    taken = 0
    missed = 0
    pending = 0
    overdue_pending = 0
    late_count = 0

    for dose in doses:
        if isinstance(dose, dict):
            status = dose.get("status")
            sched_at_val = dose.get("scheduled_at")
            sched_date_val = dose.get("scheduled_date")
            sched_time_val = dose.get("scheduled_time")
            raw_is_late = dose.get("is_late")
            if raw_is_late is None:
                raw_is_late = dose.get("taken_late")
        else:
            status = getattr(dose, "status", None)
            sched_at_val = getattr(dose, "scheduled_at", None)
            sched_date_val = getattr(dose, "scheduled_date", None)
            sched_time_val = getattr(dose, "scheduled_time", None)
            raw_is_late = getattr(dose, "is_late", None)
            if raw_is_late is None:
                raw_is_late = getattr(dose, "taken_late", None)

        # Parse scheduled datetime
        sched_dt: datetime | None = None
        if sched_at_val:
            sched_dt = parse_datetime_dhaka(sched_at_val)
        elif sched_date_val and sched_time_val:
            sched_dt = build_scheduled_at(str(sched_date_val), str(sched_time_val))

        # Determine date of dose
        if sched_date_val:
            try:
                dose_date = datetime.strptime(str(sched_date_val)[:10], "%Y-%m-%d").date()
            except Exception:
                dose_date = sched_dt.date() if sched_dt else now_date
        elif sched_dt:
            dose_date = sched_dt.date()
        else:
            dose_date = now_date

        if status == "taken":
            taken += 1
            if bool(raw_is_late):
                late_count += 1
        elif status == "missed":
            missed += 1
        elif status == "pending":
            pending += 1
            if dose_date < now_date:
                # Pending dose from a past day counts as missed in this calculation
                missed += 1
            else:
                # Dose is for today or future
                if sched_dt is not None and sched_dt < now_aware:
                    overdue_pending += 1

    due = taken + missed + overdue_pending

    if due == 0:
        adherence_pct = None
        status = "green"
    else:
        adherence_pct = round((taken / due) * 100)
        if adherence_pct < 50 or missed >= 2:
            status = "red"
        elif (50 <= adherence_pct <= 79) or overdue_pending > 0:
            status = "yellow"
        else:
            status = "green"

    return {
        "total": total,
        "taken": taken,
        "missed": missed,
        "pending": pending,
        "due": due,
        "overdue": overdue_pending,
        "late_count": late_count,
        "adherence_pct": adherence_pct,
        "status": status,
        "adherence_status": status,
    }

