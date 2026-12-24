from datetime import datetime, timedelta
from typing import Any
import uuid

from firebase_admin import firestore
from google.cloud.firestore_v1.base_query import FieldFilter

from app.core.datetime_utils import DHAKA_TZ, parse_datetime_dhaka, to_iso_dhaka
from app.core.errors import RateLimitError
from app.core.firebase import get_firestore_client

MAX_READINGS_LIMIT = 60
MAX_ALERTS_LIMIT = 10
MAX_CHAT_SESSIONS_SCAN = 10
MAX_MESSAGES_PER_SESSION_SCAN = 20
PDF_RATE_LIMIT_PER_HOUR = 10
PDF_RATE_WINDOW = timedelta(hours=1)
PDF_RATE_DOC_ID = "pdf_rate_limit"


def _is_self_harm_event(
    *,
    reason_code: Any = None,
    category: Any = None,
    event_type: Any = None,
    rule_ids: Any = None,
) -> bool:
    """Return True if any metadata field marks this event as self_harm."""
    for candidate in (reason_code, category, event_type):
        if isinstance(candidate, str) and "self_harm" in candidate.lower():
            return True
    if isinstance(rule_ids, list):
        for rid in rule_ids:
            if isinstance(rid, str) and "self_harm" in rid.lower():
                return True
    return False


def _infer_alert_reason_code(data: dict[str, Any], severity: str) -> str:
    """Derive a plain machine reason code from a stored triage alert without reading chat text."""
    metadata = data.get("metadata") if isinstance(data.get("metadata"), dict) else {}
    data_map = data.get("data") if isinstance(data.get("data"), dict) else {}

    for candidate in (
        data.get("reason_code"),
        metadata.get("reason_code"),
        data_map.get("reason_code"),
    ):
        if isinstance(candidate, str) and candidate.strip():
            return candidate.strip()

    source = str(data.get("source") or "").strip().lower()
    if source == "reading":
        latest_reading = data.get("latest_reading")
        unit = (
            str(latest_reading.get("unit") or "").strip()
            if isinstance(latest_reading, dict)
            else ""
        )
        if unit == "mmHg":
            return "bp_crisis"
        if unit in ("mg/dL", "mmol/L"):
            return "sugar_critical"
        return "reading_emergency"

    if severity == "red":
        return "emergency_alert"
    return "doctor_follow_up_advised"


def _to_dhaka(dt: datetime) -> datetime:
    if dt.tzinfo is None:
        return dt.replace(tzinfo=DHAKA_TZ)
    return dt.astimezone(DHAKA_TZ)


class PdfRepository:
    """
    Firestore data access for doctor summary PDF generation, audit logging,
    and per-user hourly rate limiting.

    Every query in this repository is strictly single-field so no additional
    composite indexes are required.
    """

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

    async def get_user(self, uid: str) -> dict[str, Any] | None:
        doc_ref = self.db.collection("users").document(uid)
        doc = doc_ref.get()
        if hasattr(doc, "__await__"):
            doc = await doc
        if not doc.exists:
            return None
        data = doc.to_dict() or {}
        data["uid"] = doc.id
        return data

    async def list_active_medicines(self, patient_id: str) -> list[dict[str, Any]]:
        query = (
            self.db.collection("users")
            .document(patient_id)
            .collection("medicines")
            .where(filter=FieldFilter("is_active", "==", True))
        )
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        results: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            if data.get("is_active") is True:
                data["id"] = doc.id
                results.append(data)
        return results

    async def list_readings_in_period(
        self,
        patient_id: str,
        cutoff_iso: str,
        limit: int = MAX_READINGS_LIMIT,
    ) -> list[dict[str, Any]]:
        """Single-field query on measured_at, capped at `limit` (default 60)."""
        query = (
            self.db.collection("users")
            .document(patient_id)
            .collection("readings")
            .where(filter=FieldFilter("measured_at", ">=", cutoff_iso))
            .order_by("measured_at", direction=firestore.Query.DESCENDING)
            .limit(limit)
        )
        docs = query.get()
        if hasattr(docs, "__await__"):
            docs = await docs
        results: list[dict[str, Any]] = []
        for doc in docs:
            data = doc.to_dict() or {}
            data["id"] = doc.id
            results.append(data)
        return results

    async def list_daily_summaries(
        self,
        patient_id: str,
        date_strs: list[str],
    ) -> list[dict[str, Any]]:
        """Direct document reads on daily_summaries/{date} (never reads dose_logs)."""
        col_ref = (
            self.db.collection("users")
            .document(patient_id)
            .collection("daily_summaries")
        )
        summaries: list[dict[str, Any]] = []
        for date_str in date_strs:
            doc = col_ref.document(date_str).get()
            if hasattr(doc, "__await__"):
                doc = await doc
            if doc.exists:
                data = doc.to_dict() or {}
                data["date"] = doc.id
                summaries.append(data)
        return summaries

    async def list_recent_triage_alerts(
        self,
        patient_id: str,
        cutoff_dt: datetime,
        limit: int = MAX_ALERTS_LIMIT,
    ) -> list[dict[str, Any]]:
        """
        Collect at most `limit` recent red/yellow triage events from:
        1) stored chat triage metadata (NEVER reading message `content`)
        2) triage-only alert docs (`emergency`, `triage_yellow`; NEVER guardian/dose alerts)

        Hard-excludes any `self_harm` event. Returns strictly:
        [{"at": iso_str, "severity": "red"|"yellow", "reason_code": str}]
        """
        cutoff_dhaka = _to_dhaka(cutoff_dt)
        candidates: list[tuple[datetime, dict[str, Any]]] = []
        chat_event_times: list[tuple[datetime, str]] = []

        # Source A: stored chat assistant triage metadata (no message content read/copied)
        sessions_query = (
            self.db.collection("users")
            .document(patient_id)
            .collection("chat_sessions")
            .order_by("updated_at", direction=firestore.Query.DESCENDING)
            .limit(MAX_CHAT_SESSIONS_SCAN)
        )
        session_docs = sessions_query.get()
        if hasattr(session_docs, "__await__"):
            session_docs = await session_docs

        for session_doc in session_docs:
            s_data = session_doc.to_dict() or {}
            updated_dt = parse_datetime_dhaka(s_data.get("updated_at"))
            if updated_dt is not None and updated_dt < cutoff_dhaka:
                continue

            messages_query = (
                self.db.collection("users")
                .document(patient_id)
                .collection("chat_sessions")
                .document(session_doc.id)
                .collection("messages")
                .order_by("created_at", direction=firestore.Query.DESCENDING)
                .limit(MAX_MESSAGES_PER_SESSION_SCAN)
            )
            msg_docs = messages_query.get()
            if hasattr(msg_docs, "__await__"):
                msg_docs = await msg_docs

            for msg_doc in msg_docs:
                m_data = msg_doc.to_dict() or {}
                # Never inspect or copy m_data.get("content")
                if m_data.get("role") != "assistant":
                    continue
                severity = str(m_data.get("severity") or "").strip().lower()
                if severity not in ("red", "yellow"):
                    continue
                created_dt = parse_datetime_dhaka(m_data.get("created_at"))
                if created_dt is None or created_dt < cutoff_dhaka:
                    continue

                meta = m_data.get("metadata") if isinstance(m_data.get("metadata"), dict) else {}
                reason_code = str(meta.get("reason_code") or "").strip()
                rule_ids = meta.get("rule_ids")
                category = meta.get("category")

                if _is_self_harm_event(
                    reason_code=reason_code,
                    category=category,
                    rule_ids=rule_ids,
                ):
                    continue

                if not reason_code:
                    reason_code = (
                        "emergency_alert" if severity == "red" else "doctor_follow_up_advised"
                    )

                created_iso = to_iso_dhaka(created_dt)
                candidates.append(
                    (
                        created_dt,
                        {
                            "at": created_iso,
                            "severity": severity,
                            "reason_code": reason_code,
                        },
                    )
                )
                chat_event_times.append((created_dt, severity))

        # Source B: triage alerts in `alerts` collection (single-field query on patient_id)
        alerts_query = self.db.collection("alerts").where(
            filter=FieldFilter("patient_id", "==", patient_id)
        )
        alert_docs = alerts_query.get()
        if hasattr(alert_docs, "__await__"):
            alert_docs = await alert_docs

        for alert_doc in alert_docs:
            a_data = alert_doc.to_dict() or {}
            alert_type = str(a_data.get("type") or "").strip().lower()
            if alert_type not in ("emergency", "triage_yellow"):
                continue

            created_dt = parse_datetime_dhaka(a_data.get("created_at"))
            if created_dt is None or created_dt < cutoff_dhaka:
                continue

            meta = a_data.get("metadata") if isinstance(a_data.get("metadata"), dict) else {}
            data_map = a_data.get("data") if isinstance(a_data.get("data"), dict) else {}
            if _is_self_harm_event(
                reason_code=a_data.get("reason_code")
                or meta.get("reason_code")
                or data_map.get("reason_code"),
                category=a_data.get("category") or meta.get("category"),
                event_type=alert_type,
                rule_ids=a_data.get("rule_ids") or meta.get("rule_ids"),
            ):
                continue

            severity = "red" if alert_type == "emergency" else "yellow"
            source = str(a_data.get("source") or "").strip().lower()
            if source != "reading":
                is_dup = any(
                    c_sev == severity and abs((created_dt - c_dt).total_seconds()) <= 5.0
                    for c_dt, c_sev in chat_event_times
                )
                if is_dup:
                    continue

            reason_code = _infer_alert_reason_code(a_data, severity)
            if _is_self_harm_event(reason_code=reason_code):
                continue

            candidates.append(
                (
                    created_dt,
                    {
                        "at": to_iso_dhaka(created_dt),
                        "severity": severity,
                        "reason_code": reason_code,
                    },
                )
            )

        candidates.sort(key=lambda item: item[0], reverse=True)
        return [item[1] for item in candidates[:limit]]

    async def record_summary_access(
        self,
        *,
        appointment_id: str,
        doctor_id: str,
        patient_id: str,
        at_iso: str,
    ) -> dict[str, Any]:
        """Write an audit record to summary_access_logs when a doctor downloads a PDF."""
        log_id = f"sal-{uuid.uuid4().hex[:12]}"
        log_doc: dict[str, Any] = {
            "id": log_id,
            "appointment_id": appointment_id,
            "doctor_id": doctor_id,
            "patient_id": patient_id,
            "at": at_iso,
        }
        doc_ref = self.db.collection("summary_access_logs").document(log_id)
        res = doc_ref.set(log_doc)
        if hasattr(res, "__await__"):
            await res
        return log_doc

    async def check_and_increment_pdf_rate_limit(
        self,
        user_id: str,
        now_dt: datetime,
        limit: int = PDF_RATE_LIMIT_PER_HOUR,
    ) -> int:
        """
        Atomically enforce a sliding 1-hour limit of `limit` PDFs per user in Firestore.
        Stored at users/{user_id}/usage/pdf_rate_limit.
        """
        now_aware = _to_dhaka(now_dt)
        cutoff_dt = now_aware - PDF_RATE_WINDOW
        future_cap = now_aware + timedelta(minutes=5)
        now_iso = to_iso_dhaka(now_aware)

        usage_ref = (
            self.db.collection("users")
            .document(user_id)
            .collection("usage")
            .document(PDF_RATE_DOC_ID)
        )

        def _tx(transaction: Any) -> int:
            snap = usage_ref.get(transaction=transaction)
            existing = snap.to_dict() if snap.exists else {}
            raw_timestamps = existing.get("timestamps") if isinstance(existing, dict) else []

            recent: list[tuple[datetime, str]] = []
            if isinstance(raw_timestamps, list):
                for ts in raw_timestamps:
                    parsed = parse_datetime_dhaka(ts)
                    if parsed is not None and cutoff_dt < parsed <= future_cap:
                        recent.append((parsed, to_iso_dhaka(parsed)))

            if len(recent) >= limit:
                oldest_dt = min(item[0] for item in recent)
                retry_after = max(
                    1,
                    int((oldest_dt + PDF_RATE_WINDOW - now_aware).total_seconds()),
                )
                raise RateLimitError(
                    message=f"PDF rate limit exceeded (max {limit} per hour)",
                    error_code="RATE_LIMITED",
                    headers={"Retry-After": str(retry_after)},
                )

            updated_timestamps = [item[1] for item in recent]
            updated_timestamps.append(now_iso)
            transaction.set(
                usage_ref,
                {
                    "user_id": user_id,
                    "timestamps": updated_timestamps,
                    "updated_at": now_iso,
                },
            )
            return len(updated_timestamps)

        return self.run_in_transaction(_tx)


_pdf_repository: PdfRepository | None = None


def get_pdf_repository() -> PdfRepository:
    """Dependency provider for PdfRepository."""
    global _pdf_repository
    if _pdf_repository is None:
        _pdf_repository = PdfRepository()
    return _pdf_repository


def set_pdf_repository(repo: PdfRepository | None) -> None:
    """Override PdfRepository (e.g. for testing)."""
    global _pdf_repository
    _pdf_repository = repo
