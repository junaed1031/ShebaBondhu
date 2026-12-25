from datetime import datetime
from typing import Any

from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

from app.core.datetime_utils import (
    DHAKA_TZ,
    build_scheduled_at,
    parse_datetime_dhaka,
    to_iso_dhaka,
    validate_time_format,
)
from app.core.errors import (
    AuthorizationError,
    ConflictError,
    NotFoundError,
    ValidationError,
)
from app.core.firebase import get_firestore_client
from app.modules.appointment.schemas import (
    DEFAULT_UNSPECIFIED_TIME,
    DEFAULT_WINDOW_TIMES,
    compute_effective_status,
)
from app.modules.doctor.repository import is_publicly_visible_doctor

MAX_OPEN_APPOINTMENTS_PER_PATIENT = 3
STATUS_HISTORY_CAP = 10


def append_status_history(
    existing: Any,
    *,
    status: str,
    at: str,
    by: str,
    max_entries: int = STATUS_HISTORY_CAP,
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


def resolve_default_scheduled_at(
    preferred_date: str,
    preferred_time: str | None,
) -> datetime:
    """Compute default scheduled_at in Asia/Dhaka from preferred_date and preferred_time."""
    time_str = DEFAULT_UNSPECIFIED_TIME
    if isinstance(preferred_time, str):
        cleaned = preferred_time.strip()
        low = cleaned.lower()
        if low in DEFAULT_WINDOW_TIMES:
            time_str = DEFAULT_WINDOW_TIMES[low]
        elif validate_time_format(cleaned):
            time_str = cleaned
    return build_scheduled_at(preferred_date, time_str)


class AppointmentRepository:
    """Repository for top-level appointments collection in Firestore."""

    def __init__(self, db: Any = None) -> None:
        self._db = db

    @property
    def db(self) -> Any:
        if self._db is None:
            self._db = get_firestore_client()
        return self._db

    def run_in_transaction(self, func: Any, *args: Any, **kwargs: Any) -> Any:
        transaction = self.db.transaction()
        if hasattr(transaction, "_clean_up"):
            return firestore.transactional(func)(transaction, *args, **kwargs)
        return func(transaction, *args, **kwargs)

    async def create_appointment_in_transaction(
        self,
        *,
        patient_id: str,
        doctor_id: str,
        appointment_data: dict[str, Any],
        now_dt: datetime,
    ) -> dict[str, Any]:
        """
        Atomically verify the doctor is approved & active, enforce open appointment
        limits (<= 3 total, <= 1 per patient-doctor pair), and create the appointment.
        """
        appt_id = str(appointment_data["id"])
        doctor_ref = self.db.collection("users").document(doctor_id)
        appt_ref = self.db.collection("appointments").document(appt_id)
        patient_appts_query = self.db.collection("appointments").where(
            filter=FieldFilter("patient_id", "==", patient_id)
        )

        def _tx(transaction: Any) -> dict[str, Any]:
            # 1. READS (all reads before writes)
            doctor_snap = doctor_ref.get(transaction=transaction)
            if not doctor_snap.exists:
                raise NotFoundError(
                    message="Approved doctor not found",
                    error_code="NOT_FOUND",
                )
            doctor_data = doctor_snap.to_dict() or {}
            if not is_publicly_visible_doctor(doctor_data):
                raise NotFoundError(
                    message="Approved doctor not found",
                    error_code="NOT_FOUND",
                )

            existing_snaps = patient_appts_query.get(transaction=transaction)

            open_appts: list[dict[str, Any]] = []
            for snap in existing_snaps:
                data = snap.to_dict() or {}
                if compute_effective_status(data, now_dt) in ("requested", "confirmed"):
                    open_appts.append(data)

            for open_doc in open_appts:
                if open_doc.get("doctor_id") == doctor_id:
                    raise ConflictError(
                        message="You already have an open appointment with this doctor",
                        error_code="DUPLICATE_OPEN_APPOINTMENT",
                        details={"doctor_id": doctor_id},
                    )

            if len(open_appts) >= MAX_OPEN_APPOINTMENTS_PER_PATIENT:
                raise ConflictError(
                    message=f"Maximum of {MAX_OPEN_APPOINTMENTS_PER_PATIENT} open appointments allowed",
                    error_code="APPOINTMENT_LIMIT_REACHED",
                    details={"limit": MAX_OPEN_APPOINTMENTS_PER_PATIENT},
                )

            # 2. WRITES
            full_doc = dict(appointment_data)
            full_doc["doctor_name"] = str(doctor_data.get("name") or "")
            full_doc["specialty"] = doctor_data.get("specialty")
            full_doc["specialty_other"] = doctor_data.get("specialty_other")
            transaction.set(appt_ref, full_doc)
            return full_doc

        return self.run_in_transaction(_tx)

    async def get_by_id(self, appointment_id: str) -> dict[str, Any] | None:
        doc_ref = self.db.collection("appointments").document(appointment_id)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["id"] = doc.id
        return data

    async def list_for_user(
        self,
        *,
        role: str,
        user_id: str,
        status_filter: str | None,
        limit: int,
        cursor: str | None,
        now_dt: datetime,
    ) -> tuple[list[dict[str, Any]], str | None]:
        """
        Query appointments owned by patient_id or doctor_id, ordered newest first
        by created_at, with optional status filter and cursor pagination.
        """
        owner_field = "patient_id" if role == "patient" else "doctor_id"
        query = self.db.collection("appointments").where(
            filter=FieldFilter(owner_field, "==", user_id)
        )

        if status_filter in ("requested", "expired"):
            query = query.where(filter=FieldFilter("status", "==", "requested"))
        elif status_filter is not None:
            query = query.where(filter=FieldFilter("status", "==", status_filter))

        query = query.order_by("created_at", direction=firestore.Query.DESCENDING)

        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        items: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            eff_status = compute_effective_status(data, now_dt)
            if status_filter is not None and eff_status != status_filter:
                continue
            items.append(data)

        items.sort(
            key=lambda d: (str(d.get("created_at") or ""), str(d.get("id") or "")),
            reverse=True,
        )

        cursor_clean = (
            cursor.strip() if isinstance(cursor, str) and cursor.strip() else None
        )
        if cursor_clean is not None:
            idx = next(
                (i for i, item in enumerate(items) if item.get("id") == cursor_clean),
                None,
            )
            if idx is None:
                raise ValidationError(
                    message="Invalid pagination cursor",
                    error_code="VALIDATION_ERROR",
                    details={"field": "cursor"},
                    status_code=422,
                )
            remaining = items[idx + 1 :]
        else:
            remaining = items

        page = remaining[:limit]
        next_cursor = page[-1]["id"] if (len(remaining) > limit and page) else None
        return page, next_cursor

    async def transition_in_transaction(
        self,
        *,
        appointment_id: str,
        action: str,
        actor_uid: str,
        actor_role: str,
        now_dt: datetime,
        scheduled_at_input: str | None = None,
        reason: str | None = None,
    ) -> dict[str, Any]:
        """
        Execute an appointment status transition atomically inside a Firestore transaction.
        Enforces ownership, doctor approval (for confirm), state transitions, and time guards.
        """
        now_aware = (
            now_dt.replace(tzinfo=DHAKA_TZ)
            if now_dt.tzinfo is None
            else now_dt.astimezone(DHAKA_TZ)
        )
        now_iso = to_iso_dhaka(now_aware)

        appt_ref = self.db.collection("appointments").document(appointment_id)
        doctor_ref = (
            self.db.collection("users").document(actor_uid)
            if actor_role == "doctor" and action == "confirm"
            else None
        )

        def _tx(transaction: Any) -> dict[str, Any]:
            # 1. READS (all reads before writes)
            appt_snap = appt_ref.get(transaction=transaction)
            if not appt_snap.exists:
                raise NotFoundError(
                    message="Appointment not found",
                    error_code="NOT_FOUND",
                )

            doctor_snap = (
                doctor_ref.get(transaction=transaction)
                if doctor_ref is not None
                else None
            )

            appt = appt_snap.to_dict() or {}
            appt["id"] = appt_snap.id

            # 2. OWNERSHIP & ROLE CHECKS
            if action in ("confirm", "reject", "complete"):
                if actor_role != "doctor" or appt.get("doctor_id") != actor_uid:
                    raise AuthorizationError(
                        message="Forbidden: only the assigned doctor can perform this action",
                        error_code="FORBIDDEN",
                    )
            elif action == "cancel":
                if actor_role == "patient":
                    if appt.get("patient_id") != actor_uid:
                        raise AuthorizationError(
                            message="Forbidden: you do not own this appointment",
                            error_code="FORBIDDEN",
                        )
                elif actor_role == "doctor":
                    if appt.get("doctor_id") != actor_uid:
                        raise AuthorizationError(
                            message="Forbidden: you do not own this appointment",
                            error_code="FORBIDDEN",
                        )
                else:
                    raise AuthorizationError(
                        message="Forbidden",
                        error_code="FORBIDDEN",
                    )
            else:
                raise ValidationError(message=f"Unknown action: {action}")

            if action == "confirm":
                if doctor_snap is None or not doctor_snap.exists:
                    raise AuthorizationError(
                        message="Only approved active doctors can confirm appointments",
                        error_code="FORBIDDEN",
                    )
                doctor_data = doctor_snap.to_dict() or {}
                if not is_publicly_visible_doctor(doctor_data):
                    raise AuthorizationError(
                        message="Only approved active doctors can confirm appointments",
                        error_code="FORBIDDEN",
                    )

            # 3. STATE TRANSITION ENFORCEMENT
            effective_status = compute_effective_status(appt, now_aware)
            updates: dict[str, Any] = {}

            if action == "confirm":
                if effective_status != "requested":
                    raise ConflictError(
                        message=f"Cannot confirm appointment in '{effective_status}' status",
                        error_code="INVALID_TRANSITION",
                        details={"current_status": effective_status},
                    )
                if scheduled_at_input is not None:
                    scheduled_dt = parse_datetime_dhaka(scheduled_at_input)
                    if scheduled_dt is None:
                        raise ValidationError(
                            message="scheduled_at must be a valid ISO 8601 datetime",
                            error_code="VALIDATION_ERROR",
                            details={"field": "scheduled_at"},
                        )
                else:
                    scheduled_dt = resolve_default_scheduled_at(
                        str(appt.get("preferred_date") or ""),
                        appt.get("preferred_time"),
                    )

                if scheduled_dt <= now_aware:
                    raise ValidationError(
                        message="scheduled_at must be in the future",
                        error_code="VALIDATION_ERROR",
                        details={"field": "scheduled_at"},
                    )

                updates = {
                    "status": "confirmed",
                    "scheduled_at": to_iso_dhaka(scheduled_dt),
                    "confirmed_at": now_iso,
                    "updated_at": now_iso,
                    "status_history": append_status_history(
                        appt.get("status_history"),
                        status="confirmed",
                        at=now_iso,
                        by="doctor",
                    ),
                }

            elif action == "reject":
                if effective_status != "requested":
                    raise ConflictError(
                        message=f"Cannot reject appointment in '{effective_status}' status",
                        error_code="INVALID_TRANSITION",
                        details={"current_status": effective_status},
                    )
                updates = {
                    "status": "rejected",
                    "status_reason": reason,
                    "rejected_at": now_iso,
                    "updated_at": now_iso,
                    "status_history": append_status_history(
                        appt.get("status_history"),
                        status="rejected",
                        at=now_iso,
                        by="doctor",
                    ),
                }

            elif action == "cancel":
                allowed_from = (
                    ("requested", "confirmed")
                    if actor_role == "patient"
                    else ("confirmed",)
                )
                if effective_status not in allowed_from:
                    raise ConflictError(
                        message=f"Cannot cancel appointment in '{effective_status}' status",
                        error_code="INVALID_TRANSITION",
                        details={"current_status": effective_status},
                    )
                updates = {
                    "status": "cancelled",
                    "cancelled_by": actor_role,
                    "status_reason": reason,
                    "cancelled_at": now_iso,
                    "updated_at": now_iso,
                    "status_history": append_status_history(
                        appt.get("status_history"),
                        status="cancelled",
                        at=now_iso,
                        by=actor_role,
                    ),
                }

            elif action == "complete":
                if effective_status != "confirmed":
                    raise ConflictError(
                        message=f"Cannot complete appointment in '{effective_status}' status",
                        error_code="INVALID_TRANSITION",
                        details={"current_status": effective_status},
                    )
                scheduled_dt = parse_datetime_dhaka(appt.get("scheduled_at"))
                if scheduled_dt is None or now_aware < scheduled_dt:
                    raise ConflictError(
                        message="Appointment can only be completed after its scheduled time",
                        error_code="INVALID_TRANSITION",
                        details={
                            "current_status": effective_status,
                            "scheduled_at": appt.get("scheduled_at"),
                        },
                    )
                updates = {
                    "status": "completed",
                    "completed_at": now_iso,
                    "updated_at": now_iso,
                    "status_history": append_status_history(
                        appt.get("status_history"),
                        status="completed",
                        at=now_iso,
                        by="doctor",
                    ),
                }

            # 4. WRITES
            transaction.update(appt_ref, updates)
            merged = dict(appt)
            merged.update(updates)
            return merged

        return self.run_in_transaction(_tx)

    async def update_summary_permission_in_transaction(
        self,
        *,
        appointment_id: str,
        patient_id: str,
        allow_summary: bool,
        now_dt: datetime,
    ) -> dict[str, Any]:
        """Update allow_summary atomically while appointment is requested or confirmed."""
        now_aware = (
            now_dt.replace(tzinfo=DHAKA_TZ)
            if now_dt.tzinfo is None
            else now_dt.astimezone(DHAKA_TZ)
        )
        now_iso = to_iso_dhaka(now_aware)
        appt_ref = self.db.collection("appointments").document(appointment_id)

        def _tx(transaction: Any) -> dict[str, Any]:
            appt_snap = appt_ref.get(transaction=transaction)
            if not appt_snap.exists:
                raise NotFoundError(
                    message="Appointment not found",
                    error_code="NOT_FOUND",
                )
            appt = appt_snap.to_dict() or {}
            appt["id"] = appt_snap.id

            if appt.get("patient_id") != patient_id:
                raise AuthorizationError(
                    message="Forbidden: you do not own this appointment",
                    error_code="FORBIDDEN",
                )

            effective_status = compute_effective_status(appt, now_aware)
            if effective_status not in ("requested", "confirmed"):
                raise ConflictError(
                    message=f"Cannot change summary permission in '{effective_status}' status",
                    error_code="INVALID_TRANSITION",
                    details={"current_status": effective_status},
                )

            updates = {
                "allow_summary": allow_summary,
                "updated_at": now_iso,
            }
            transaction.update(appt_ref, updates)
            merged = dict(appt)
            merged.update(updates)
            return merged

        return self.run_in_transaction(_tx)

    async def get_latest_summary_access_at(self, appointment_id: str) -> str | None:
        """
        Return the latest `at` ISO timestamp from summary_access_logs for this appointment,
        or None if no doctor download has been logged. Uses a single-field equality query.
        """
        if not appointment_id:
            return None
        query = self.db.collection("summary_access_logs").where(
            filter=FieldFilter("appointment_id", "==", appointment_id)
        )
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs

        latest_dt: datetime | None = None
        latest_iso: str | None = None
        for doc in docs:
            data = doc.to_dict() or {}
            raw_at = data.get("at")
            if not isinstance(raw_at, str) or not raw_at.strip():
                continue
            parsed = parse_datetime_dhaka(raw_at)
            if parsed is None:
                continue
            if latest_dt is None or parsed > latest_dt:
                latest_dt = parsed
                latest_iso = to_iso_dhaka(parsed)
        return latest_iso


_appointment_repository: AppointmentRepository | None = None


def get_appointment_repository() -> AppointmentRepository:
    """Dependency provider for AppointmentRepository."""
    global _appointment_repository
    if _appointment_repository is None:
        _appointment_repository = AppointmentRepository()
    return _appointment_repository


def set_appointment_repository(repo: AppointmentRepository | None) -> None:
    """Override AppointmentRepository (e.g. for testing)."""
    global _appointment_repository
    _appointment_repository = repo
