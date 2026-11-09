from datetime import datetime
from typing import Any

from app.core.datetime_utils import DHAKA_TZ, build_scheduled_at, parse_datetime_dhaka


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

    for dose in doses:
        if isinstance(dose, dict):
            status = dose.get("status")
            sched_at_val = dose.get("scheduled_at")
            sched_date_val = dose.get("scheduled_date")
            sched_time_val = dose.get("scheduled_time")
        else:
            status = getattr(dose, "status", None)
            sched_at_val = getattr(dose, "scheduled_at", None)
            sched_date_val = getattr(dose, "scheduled_date", None)
            sched_time_val = getattr(dose, "scheduled_time", None)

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
        "adherence_pct": adherence_pct,
        "status": status,
        "adherence_status": status,
    }

