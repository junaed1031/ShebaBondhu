"""Deterministic Doctor Match service (no LLM calls, no PII sent to any LLM)."""

from dataclasses import dataclass
from datetime import datetime
from functools import lru_cache
import json
from pathlib import Path
import re
from typing import Any
import unicodedata

from google.cloud import firestore

from app.core.datetime_utils import DHAKA_TZ, parse_datetime_dhaka
from app.core.firebase import get_firestore_client
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.doctor.repository import DoctorRepository, get_doctor_repository
from app.modules.doctor.schemas import to_public_doctor_profile
from app.modules.doctor.specialties import get_valid_specialty_ids

SPECIALTY_HINTS_PATH = (
    Path(__file__).resolve().parents[1] / "data" / "specialty_hints.json"
)

DEFAULT_SUGGESTION_LIMIT = 5
YELLOW_CHAT_SUGGESTION_LIMIT = 3
MAX_PICKED_SPECIALTIES = 2
MAX_SESSIONS_SCAN = 5
MAX_MESSAGES_PER_SESSION_SCAN = 20

_UNSET: Any = object()

_SEPARATOR_RE = re.compile(r"[\s\-_/]+")

_IGNORED_REASON_CODES = frozenset(
    {
        "",
        "none",
        "general_guidance",
        "self_harm",
        "action_confirmed",
        "action_cancelled",
        "search_doctors",
        "suggest_doctors",
        "list_appointments",
        "generate_doctor_summary",
        "get_today_doses",
        "list_medicines",
        "check_interactions",
        "get_latest_readings",
        "schedule_today",
        "next_dose",
        "dose_status",
        "medicine_list",
        "unknown_tool_rejected",
        "invalid_tool_args",
        "clarification_needed",
        "llm_unavailable",
        "no_doctors_found",
        "unknown_specialty",
        "rule_fallback_invalid_tool_call",
    }
)


@dataclass(frozen=True)
class HintEntry:
    """Validated hint entry loaded from specialty_hints.json."""

    specialties: tuple[str, ...]
    reason_en: str
    reason_bn: str


@dataclass(frozen=True)
class SpecialtyChoice:
    """Chosen canonical specialty id paired with plain bilingual reason text."""

    specialty_id: str
    reason_en: str
    reason_bn: str


@dataclass(frozen=True)
class SpecialtyHintsData:
    """Compiled lookup tables from specialty_hints.json."""

    fallback: HintEntry
    reason_codes: dict[str, HintEntry]
    conditions: dict[str, HintEntry]


def _normalize_reason_code(raw: Any) -> str:
    if not isinstance(raw, str):
        return ""
    cleaned = _SEPARATOR_RE.sub("_", raw.strip().lower()).strip("_")
    return cleaned


def _normalize_condition_key(raw: Any) -> str:
    if not isinstance(raw, str):
        return ""
    nfc = unicodedata.normalize("NFC", raw).strip().lower()
    return _SEPARATOR_RE.sub("_", nfc).strip("_")


def _parse_hint_entry(
    raw_entry: dict[str, Any],
    valid_ids: frozenset[str],
    label: str,
) -> HintEntry:
    raw_specs = raw_entry.get("specialties")
    if not isinstance(raw_specs, list) or not raw_specs:
        raise ValueError(f"specialty_hints.json entry '{label}' must have non-empty 'specialties'")
    specs: list[str] = []
    for sid in raw_specs:
        if not isinstance(sid, str) or sid not in valid_ids:
            raise ValueError(
                f"specialty_hints.json entry '{label}' references invalid specialty id: {sid!r}"
            )
        if sid not in specs:
            specs.append(sid)
    reason_en = str(raw_entry.get("reason_en") or "").strip()
    reason_bn = str(raw_entry.get("reason_bn") or "").strip()
    if not reason_en or not reason_bn:
        raise ValueError(
            f"specialty_hints.json entry '{label}' must include both reason_en and reason_bn"
        )
    return HintEntry(
        specialties=tuple(specs),
        reason_en=reason_en,
        reason_bn=reason_bn,
    )


@lru_cache(maxsize=1)
def load_specialty_hints() -> SpecialtyHintsData:
    """Load and validate backend/app/data/specialty_hints.json."""
    with SPECIALTY_HINTS_PATH.open("r", encoding="utf-8") as fh:
        raw = json.load(fh)
    if not isinstance(raw, dict):
        raise ValueError("specialty_hints.json must contain a JSON object")

    valid_ids = get_valid_specialty_ids()
    raw_fallback = raw.get("fallback")
    if not isinstance(raw_fallback, dict):
        raise ValueError("specialty_hints.json must contain a 'fallback' object")
    fallback = _parse_hint_entry(raw_fallback, valid_ids, "fallback")

    reason_codes: dict[str, HintEntry] = {}
    raw_reasons = raw.get("reason_codes") or {}
    if not isinstance(raw_reasons, dict):
        raise ValueError("specialty_hints.json 'reason_codes' must be an object")
    for code, raw_entry in raw_reasons.items():
        if not isinstance(raw_entry, dict):
            continue
        norm_code = _normalize_reason_code(code)
        if norm_code:
            reason_codes[norm_code] = _parse_hint_entry(
                raw_entry, valid_ids, f"reason_codes.{code}"
            )

    conditions: dict[str, HintEntry] = {}
    raw_conditions = raw.get("conditions") or {}
    if not isinstance(raw_conditions, dict):
        raise ValueError("specialty_hints.json 'conditions' must be an object")
    for cond_key, raw_entry in raw_conditions.items():
        if not isinstance(raw_entry, dict):
            continue
        entry = _parse_hint_entry(raw_entry, valid_ids, f"conditions.{cond_key}")
        norm_key = _normalize_condition_key(cond_key)
        if norm_key:
            conditions[norm_key] = entry
        aliases = raw_entry.get("aliases")
        if isinstance(aliases, list):
            for alias in aliases:
                norm_alias = _normalize_condition_key(alias)
                if norm_alias:
                    conditions[norm_alias] = entry

    return SpecialtyHintsData(
        fallback=fallback,
        reason_codes=reason_codes,
        conditions=conditions,
    )


def _is_triage_reason_code(reason_code: Any) -> bool:
    norm = _normalize_reason_code(reason_code)
    if not norm or norm in _IGNORED_REASON_CODES:
        return False
    if norm.startswith("propose_"):
        return False
    return True


def pick_specialties_with_reasons(
    *,
    triage_reason_code: str | None = None,
    conditions: list[str] | None = None,
    max_specialties: int = MAX_PICKED_SPECIALTIES,
) -> list[SpecialtyChoice]:
    """
    Deterministically select up to max_specialties canonical specialty IDs
    with plain bilingual reasons from specialty_hints.json.
    """
    hints = load_specialty_hints()
    picked: list[SpecialtyChoice] = []
    seen: set[str] = set()
    secondary_backups: list[SpecialtyChoice] = []

    def _add_choice(specialty_id: str, entry: HintEntry) -> None:
        if len(picked) >= max_specialties or specialty_id in seen:
            return
        seen.add(specialty_id)
        picked.append(
            SpecialtyChoice(
                specialty_id=specialty_id,
                reason_en=entry.reason_en,
                reason_bn=entry.reason_bn,
            )
        )

    def _add_backup(specialty_id: str, entry: HintEntry) -> None:
        if specialty_id in seen or any(b.specialty_id == specialty_id for b in secondary_backups):
            return
        secondary_backups.append(
            SpecialtyChoice(
                specialty_id=specialty_id,
                reason_en=entry.reason_en,
                reason_bn=entry.reason_bn,
            )
        )

    # 1. Triage reason code (explicitly provided -> mapped or fallback).
    norm_reason = _normalize_reason_code(triage_reason_code)
    if norm_reason:
        reason_entry = hints.reason_codes.get(norm_reason)
        active_entry = reason_entry if reason_entry is not None else hints.fallback
        _add_choice(active_entry.specialties[0], active_entry)
        for sec_id in active_entry.specialties[1:]:
            _add_backup(sec_id, active_entry)

    # 2. Patient profile checklist conditions.
    if isinstance(conditions, list):
        for raw_cond in conditions:
            norm_cond = _normalize_condition_key(raw_cond)
            if not norm_cond:
                continue
            cond_entry = hints.conditions.get(norm_cond)
            if cond_entry is None:
                continue
            _add_choice(cond_entry.specialties[0], cond_entry)
            for sec_id in cond_entry.specialties[1:]:
                _add_backup(sec_id, cond_entry)

    # 3. Fill remaining slots from secondary backups.
    for backup in secondary_backups:
        if len(picked) >= max_specialties:
            break
        if backup.specialty_id not in seen:
            seen.add(backup.specialty_id)
            picked.append(backup)

    # 4. If nothing matched (no reason code and no mapped conditions), use fallback.
    if not picked:
        for fallback_id in hints.fallback.specialties[:max_specialties]:
            _add_choice(fallback_id, hints.fallback)

    return picked


def to_chat_doctor_card(suggestion: dict[str, Any]) -> dict[str, Any]:
    """Build a compact chat card dictionary from a public doctor suggestion dict."""
    return {
        "id": str(suggestion.get("id") or ""),
        "name": str(suggestion.get("name") or ""),
        "specialty": suggestion.get("specialty_name") or suggestion.get("specialty"),
        "specialty_id": suggestion.get("specialty"),
        "area": suggestion.get("area"),
        "city": suggestion.get("city"),
        "fee": suggestion.get("consultation_fee"),
        "reason": suggestion.get("reason"),
    }


def _normalize_city(raw: Any) -> str:
    if not isinstance(raw, str):
        return ""
    return raw.strip().lower()


class DoctorMatchService:
    """
    Deterministic Doctor Match service:
    - Uses specialty_hints.json (no LLM calls, never sends personal data to an LLM).
    - Reads only metadata.reason_code from recent assistant messages (never content).
    - Returns only active, approved doctors using the public search allowlist.
    """

    def __init__(
        self,
        *,
        doctor_repo: DoctorRepository | None = None,
        user_repo: UserRepository | None = None,
        db: Any = None,
    ) -> None:
        self._doctor_repo = doctor_repo
        self._user_repo = user_repo
        self._db = db

    @property
    def doctor_repo(self) -> DoctorRepository:
        if self._doctor_repo is None:
            return get_doctor_repository()
        return self._doctor_repo

    @property
    def user_repo(self) -> UserRepository:
        if self._user_repo is None:
            return get_user_repository()
        return self._user_repo

    @property
    def db(self) -> Any:
        if self._db is None:
            return get_firestore_client()
        return self._db

    async def _get_latest_triage_reason_code(self, user_id: str) -> str | None:
        """
        Return metadata.reason_code from the newest yellow/green assistant triage
        message across recent chat sessions. Never reads message content.
        """
        sessions_query = (
            self.db.collection("users")
            .document(user_id)
            .collection("chat_sessions")
            .order_by("updated_at", direction=firestore.Query.DESCENDING)
            .limit(MAX_SESSIONS_SCAN)
        )
        session_docs = sessions_query.get()
        if hasattr(session_docs, "__await__"):
            session_docs = await session_docs

        epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)
        candidates: list[tuple[datetime, int, str]] = []

        for session_doc in session_docs:
            messages_query = (
                self.db.collection("users")
                .document(user_id)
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
                # Never inspect or log m_data.get("content")
                if m_data.get("role") != "assistant":
                    continue
                severity = str(m_data.get("severity") or "").strip().lower()
                if severity not in ("yellow", "green"):
                    continue
                meta = (
                    m_data.get("metadata")
                    if isinstance(m_data.get("metadata"), dict)
                    else {}
                )
                reason_code = meta.get("reason_code")
                if not _is_triage_reason_code(reason_code):
                    continue
                created_dt = parse_datetime_dhaka(m_data.get("created_at")) or epoch_min
                seq = m_data.get("seq") if isinstance(m_data.get("seq"), int) else -1
                candidates.append((created_dt, seq, str(reason_code).strip()))

        if not candidates:
            return None
        candidates.sort(key=lambda item: (item[0], item[1]), reverse=True)
        return candidates[0][2]

    async def suggest_for_patient(
        self,
        *,
        user_id: str,
        user_doc: dict[str, Any] | None = None,
        triage_reason_code: str | None = _UNSET,
        city_override: str | None = None,
        limit: int = DEFAULT_SUGGESTION_LIMIT,
        language: str | None = None,
    ) -> dict[str, Any]:
        profile = user_doc
        if profile is None:
            loaded = await self.user_repo.get_by_uid(user_id)
            profile = loaded if isinstance(loaded, dict) else {}

        eff_lang = (
            language
            if isinstance(language, str) and language.strip()
            else str(profile.get("language") or "en")
        )
        is_bn = eff_lang.strip().lower() == "bn"
        lang_code = "bn" if is_bn else "en"

        raw_conditions = profile.get("conditions")
        conditions = (
            [str(c) for c in raw_conditions if isinstance(c, str) and c.strip()]
            if isinstance(raw_conditions, list)
            else []
        )

        patient_city_norm = _normalize_city(
            city_override if city_override is not None else profile.get("city")
        )

        if triage_reason_code is _UNSET:
            resolved_reason_code = await self._get_latest_triage_reason_code(user_id)
        else:
            resolved_reason_code = triage_reason_code

        choices = pick_specialties_with_reasons(
            triage_reason_code=resolved_reason_code,
            conditions=conditions,
            max_specialties=MAX_PICKED_SPECIALTIES,
        )
        choice_by_id = {c.specialty_id: c for c in choices}
        priority_by_id = {c.specialty_id: idx for idx, c in enumerate(choices)}
        specialty_ids = [c.specialty_id for c in choices]

        docs = await self.doctor_repo.list_approved_doctors_by_specialties(
            specialty_ids
        )

        def _sort_key(doc: dict[str, Any]) -> tuple[int, int, str, str]:
            doc_city_norm = _normalize_city(doc.get("city"))
            city_rank = (
                0
                if (patient_city_norm and doc_city_norm == patient_city_norm)
                else 1
            )
            spec_id = str(doc.get("specialty") or "").strip().lower()
            spec_rank = priority_by_id.get(spec_id, len(priority_by_id))
            name_key = str(doc.get("name_lower") or doc.get("name") or "").strip().lower()
            doc_id = str(doc.get("id") or "")
            return (city_rank, spec_rank, name_key, doc_id)

        docs_sorted = sorted(docs, key=_sort_key)
        capped = max(0, int(limit))

        suggestions: list[dict[str, Any]] = []
        for doc in docs_sorted[:capped]:
            public_doc = to_public_doctor_profile(doc, language=lang_code)
            spec_id = str(doc.get("specialty") or "").strip().lower()
            choice = choice_by_id.get(spec_id)
            if choice is not None:
                reason_text = choice.reason_bn if is_bn else choice.reason_en
            else:
                fb = load_specialty_hints().fallback
                reason_text = fb.reason_bn if is_bn else fb.reason_en
            public_doc["reason"] = reason_text
            suggestions.append(public_doc)

        return {
            "suggestions": suggestions,
            "specialties": specialty_ids,
        }


_doctor_match_service: DoctorMatchService | None = None


def get_doctor_match_service() -> DoctorMatchService:
    """Dependency provider for DoctorMatchService."""
    global _doctor_match_service
    if _doctor_match_service is None:
        _doctor_match_service = DoctorMatchService()
    return _doctor_match_service


def set_doctor_match_service(service: DoctorMatchService | None) -> None:
    """Override DoctorMatchService (e.g. for testing)."""
    global _doctor_match_service
    _doctor_match_service = service
