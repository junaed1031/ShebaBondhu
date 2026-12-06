from datetime import datetime, timedelta
import inspect
import logging
from typing import Any
import uuid

from fastapi import Depends

from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.errors import ValidationError
from app.modules.readings import events
from app.modules.readings.repository import (
    ReadingRepository,
    get_reading_repository,
)
from app.modules.readings.schemas import ReadingCreate
from app.modules.readings.units import SUGAR_RANGES, SUGAR_UNITS, convert_sugar

logger = logging.getLogger(__name__)

ALLOWED_READING_TYPES = ("sugar", "bp")
ALLOWED_SUGAR_CONTEXTS = ("fasting", "after_meal", "random")
BP_SYSTOLIC_MIN = 60
BP_SYSTOLIC_MAX = 300
BP_DIASTOLIC_MIN = 30
BP_DIASTOLIC_MAX = 200
MAX_FUTURE_MINUTES = 5
MAX_PAST_DAYS = 30


def compute_direction(chronological_values: list[float]) -> str:
    """
    Determine trend direction ('up' | 'down' | 'stable') from chronological values
    (oldest to newest) by comparing the newer half mean against the older half mean
    with a +/-5% threshold.
    """
    if len(chronological_values) < 2:
        return "stable"
    k = len(chronological_values) // 2
    older_mean = sum(chronological_values[:k]) / k
    newer_mean = sum(chronological_values[-k:]) / k
    if older_mean == 0:
        return "stable"
    pct_change = (newer_mean - older_mean) / older_mean
    if pct_change > 0.05:
        return "up"
    if pct_change < -0.05:
        return "down"
    return "stable"


def compute_trend(
    readings_newest_first: list[dict[str, Any]],
    reading_type: str | None,
) -> dict[str, Any] | None:
    """
    Compute trend summary for a filtered reading list (ordered newest first).
    Returns None when reading_type is omitted.
    """
    if reading_type is None:
        return None

    count = len(readings_newest_first)
    if count == 0:
        return {
            "type": reading_type,
            "unit": "mmHg" if reading_type == "bp" else None,
            "count": 0,
            "average": None,
            "min": None,
            "max": None,
            "diastolic": None,
            "direction": None,
        }

    chronological = list(reversed(readings_newest_first))

    if reading_type == "sugar":
        target_unit = readings_newest_first[0]["unit"]
        converted_values = [
            convert_sugar(float(r["value"]), r["unit"], target_unit)
            for r in chronological
        ]
        return {
            "type": "sugar",
            "unit": target_unit,
            "count": count,
            "average": round(sum(converted_values) / count, 1),
            "min": round(min(converted_values), 1),
            "max": round(max(converted_values), 1),
            "diastolic": None,
            "direction": compute_direction(converted_values),
        }

    systolics = [float(r["systolic"]) for r in chronological]
    diastolics = [float(r["diastolic"]) for r in chronological]
    return {
        "type": "bp",
        "unit": "mmHg",
        "count": count,
        "average": round(sum(systolics) / count, 1),
        "min": round(min(systolics), 1),
        "max": round(max(systolics), 1),
        "diastolic": {
            "average": round(sum(diastolics) / count, 1),
            "min": round(min(diastolics), 1),
            "max": round(max(diastolics), 1),
        },
        "direction": compute_direction(systolics),
    }


def _normalize_now(now: datetime | None) -> datetime:
    if now is None:
        return now_dhaka()
    if now.tzinfo is None:
        return now.replace(tzinfo=DHAKA_TZ)
    return now.astimezone(DHAKA_TZ)


def _validation_error(message: str, field: str | None = None) -> ValidationError:
    details = {"field": field} if field else {}
    return ValidationError(
        message=message,
        error_code="VALIDATION_ERROR",
        details=details,
        status_code=422,
    )


class ReadingService:
    """Business logic for recording and querying patient health readings."""

    def __init__(self, reading_repo: ReadingRepository | None = None) -> None:
        self.reading_repo = reading_repo or get_reading_repository()

    async def create_reading(
        self,
        user_id: str,
        data: ReadingCreate,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        now_iso = to_iso_dhaka(now_dt)

        reading_type = (data.type or "").strip()
        if reading_type not in ALLOWED_READING_TYPES:
            raise _validation_error(
                "Invalid reading type. Must be 'sugar' or 'bp'.",
                field="type",
            )

        measured_at_dt = self._parse_and_validate_measured_at(data.measured_at, now_dt)
        measured_at_iso = to_iso_dhaka(measured_at_dt)
        reading_date_str = measured_at_dt.strftime("%Y-%m-%d")

        notes = data.notes.strip() if isinstance(data.notes, str) else None

        if reading_type == "sugar":
            reading_doc = self._build_sugar_doc(
                data=data,
                measured_at_iso=measured_at_iso,
                now_iso=now_iso,
                notes=notes,
            )
        else:
            reading_doc = self._build_bp_doc(
                data=data,
                measured_at_iso=measured_at_iso,
                now_iso=now_iso,
                notes=notes,
            )

        created = await self.reading_repo.create_reading_with_summary(
            user_id=user_id,
            reading_doc=reading_doc,
            reading_date_str=reading_date_str,
            measured_at_dt=measured_at_dt,
            now_iso=now_iso,
        )

        location_dict = (
            {"lat": data.location.lat, "lng": data.location.lng}
            if data.location is not None
            else None
        )
        triage_fields: dict[str, Any] = {
            "severity": "green",
            "show_emergency_actions": False,
            "guardian_notified": False,
            "has_guardians": False,
        }

        try:
            hook_result = events.raise_reading_event(
                created,
                patient_id=user_id,
                location=location_dict,
                now=now_dt,
            )
            if inspect.isawaitable(hook_result):
                hook_result = await hook_result
            if isinstance(hook_result, dict):
                triage_fields = {
                    "severity": str(hook_result.get("severity") or "green"),
                    "show_emergency_actions": bool(
                        hook_result.get("show_emergency_actions", False)
                    ),
                    "guardian_notified": bool(
                        hook_result.get("guardian_notified", False)
                    ),
                    "has_guardians": bool(hook_result.get("has_guardians", False)),
                }
        except Exception as exc:
            # Never log reading values, notes, or health data.
            logger.warning(
                "Reading event hook failed for user %s reading %s: %s",
                user_id,
                created["id"],
                type(exc).__name__,
            )

        return {**created, **triage_fields}

    def _parse_and_validate_measured_at(
        self, measured_at: str | None, now_dt: datetime
    ) -> datetime:
        if measured_at is None:
            return now_dt

        raw = measured_at.strip()
        if not raw or ("T" not in raw and " " not in raw):
            raise _validation_error(
                "Invalid measured_at format. Must be an ISO 8601 timestamp.",
                field="measured_at",
            )

        parsed = parse_datetime_dhaka(raw)
        if parsed is None:
            raise _validation_error(
                "Invalid measured_at format. Must be an ISO 8601 timestamp.",
                field="measured_at",
            )

        if parsed > now_dt + timedelta(minutes=MAX_FUTURE_MINUTES):
            raise _validation_error(
                "measured_at cannot be more than 5 minutes in the future.",
                field="measured_at",
            )

        if parsed < now_dt - timedelta(days=MAX_PAST_DAYS):
            raise _validation_error(
                "measured_at cannot be older than 30 days.",
                field="measured_at",
            )

        return parsed

    def _build_sugar_doc(
        self,
        data: ReadingCreate,
        measured_at_iso: str,
        now_iso: str,
        notes: str | None,
    ) -> dict[str, Any]:
        if data.systolic is not None or data.diastolic is not None:
            raise _validation_error(
                "systolic and diastolic are only allowed for 'bp' readings.",
                field="type",
            )

        unit = data.unit.strip() if isinstance(data.unit, str) else ""
        if unit not in SUGAR_UNITS:
            raise _validation_error(
                "Sugar reading unit is required and must be 'mg/dL' or 'mmol/L'.",
                field="unit",
            )

        if data.value is None:
            raise _validation_error(
                "Sugar reading value is required.",
                field="value",
            )

        min_val, max_val = SUGAR_RANGES[unit]
        if data.value < min_val or data.value > max_val:
            raise _validation_error(
                f"Sugar value {data.value} {unit} is out of valid range ({min_val}-{max_val} {unit}).",
                field="value",
            )

        context: str | None = None
        if data.context is not None:
            context_clean = data.context.strip()
            if context_clean:
                if context_clean not in ALLOWED_SUGAR_CONTEXTS:
                    raise _validation_error(
                        "Invalid sugar context. Must be 'fasting', 'after_meal', or 'random'.",
                        field="context",
                    )
                context = context_clean

        return {
            "id": f"read-{uuid.uuid4().hex[:12]}",
            "type": "sugar",
            "value": float(data.value),
            "unit": unit,
            "systolic": None,
            "diastolic": None,
            "context": context,
            "measured_at": measured_at_iso,
            "notes": notes,
            "created_at": now_iso,
        }

    def _build_bp_doc(
        self,
        data: ReadingCreate,
        measured_at_iso: str,
        now_iso: str,
        notes: str | None,
    ) -> dict[str, Any]:
        if data.value is not None or data.context is not None:
            raise _validation_error(
                "value and context are only allowed for 'sugar' readings.",
                field="type",
            )

        if data.unit is not None and data.unit.strip() != "mmHg":
            raise _validation_error(
                "Blood pressure unit must be 'mmHg'.",
                field="unit",
            )

        if data.systolic is None or data.diastolic is None:
            raise _validation_error(
                "Both systolic and diastolic are required for blood pressure readings.",
                field="systolic",
            )

        if data.systolic < BP_SYSTOLIC_MIN or data.systolic > BP_SYSTOLIC_MAX:
            raise _validation_error(
                f"Systolic pressure must be between {BP_SYSTOLIC_MIN} and {BP_SYSTOLIC_MAX} mmHg.",
                field="systolic",
            )

        if data.diastolic < BP_DIASTOLIC_MIN or data.diastolic > BP_DIASTOLIC_MAX:
            raise _validation_error(
                f"Diastolic pressure must be between {BP_DIASTOLIC_MIN} and {BP_DIASTOLIC_MAX} mmHg.",
                field="diastolic",
            )

        if data.systolic <= data.diastolic:
            raise _validation_error(
                "Systolic pressure must be greater than diastolic pressure.",
                field="systolic",
            )

        return {
            "id": f"read-{uuid.uuid4().hex[:12]}",
            "type": "bp",
            "value": None,
            "unit": "mmHg",
            "systolic": int(data.systolic),
            "diastolic": int(data.diastolic),
            "context": None,
            "measured_at": measured_at_iso,
            "notes": notes,
            "created_at": now_iso,
        }

    async def list_readings(
        self,
        user_id: str,
        reading_type: str | None = None,
        days: int = 7,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        if reading_type is not None and reading_type not in ALLOWED_READING_TYPES:
            raise _validation_error(
                "Invalid reading type filter. Must be 'sugar' or 'bp'.",
                field="type",
            )

        if days < 1 or days > 90:
            raise _validation_error(
                "days must be between 1 and 90.",
                field="days",
            )

        now_dt = _normalize_now(now)
        cutoff_dt = now_dt - timedelta(days=days)
        cutoff_iso = to_iso_dhaka(cutoff_dt)

        raw_readings = await self.reading_repo.list_readings(
            user_id=user_id,
            reading_type=reading_type,
            cutoff_iso=cutoff_iso,
        )

        epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)
        filtered: list[dict[str, Any]] = []
        for item in raw_readings:
            measured_dt = parse_datetime_dhaka(item.get("measured_at"))
            if measured_dt is not None and measured_dt >= cutoff_dt:
                filtered.append(item)

        filtered.sort(
            key=lambda r: (
                parse_datetime_dhaka(r.get("measured_at")) or epoch_min,
                str(r.get("created_at") or ""),
            ),
            reverse=True,
        )

        trend = compute_trend(filtered, reading_type)
        return {
            "readings": filtered,
            "trend": trend,
        }


_reading_service: ReadingService | None = None


def get_reading_service(
    repo: ReadingRepository | None = Depends(get_reading_repository),
) -> ReadingService:
    """Dependency provider for ReadingService."""
    global _reading_service
    if _reading_service is None:
        resolved_repo = (
            get_reading_repository()
            if repo is None or hasattr(repo, "dependency")
            else repo
        )
        _reading_service = ReadingService(reading_repo=resolved_repo)
    return _reading_service


def set_reading_service(svc: ReadingService | None) -> None:
    """Override ReadingService (e.g. for testing)."""
    global _reading_service
    _reading_service = svc
