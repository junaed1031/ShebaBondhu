from dataclasses import dataclass
from datetime import datetime
import json
import logging
from pathlib import Path
import time
from typing import Any, Literal

from app.agents.base import AgentInput, AgentOutput
from app.agents.interactions import format_interaction_answer
from app.agents.medicine_reads import (
    format_active_medicines,
    format_medicine_ref_question,
    format_medicine_status,
    format_next_pending_dose,
    format_today_doses,
    match_active_medicine,
)
from app.agents.runtime import get_execution_identity
from app.agents.safety_rules import contains_phrase, load_triage_rules, normalize_text
from app.core.datetime_utils import DHAKA_TZ, now_dhaka, parse_datetime_dhaka
from app.modules.medicine.service import get_medicine_service

logger = logging.getLogger(__name__)

MEDICINE_INTENTS_PATH = Path(__file__).resolve().parent / "medicine_intents.json"

IntentName = Literal[
    "schedule_today",
    "next_dose",
    "dose_status",
    "medicine_list",
    "check_interactions",
]


@dataclass(frozen=True)
class MedicineIntentMatch:
    """Matched strict read fast-path intent and optional extracted medicine name."""

    intent: IntentName
    medicine_ref: str | None = None


@dataclass(frozen=True)
class _CompiledTemplate:
    prefix: str
    suffix: str


def load_medicine_intents(path: Path | None = None) -> dict[str, Any]:
    """Load strict medicine fast-path intents from medicine_intents.json."""
    target = path or MEDICINE_INTENTS_PATH
    with target.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError("medicine_intents.json must contain a JSON object")
    return data


def _extract_lang_phrases(section: dict[str, Any] | None) -> frozenset[str]:
    if not isinstance(section, dict):
        return frozenset()
    out: set[str] = set()
    for lang_key in ("bn", "en", "banglish"):
        for raw in section.get(lang_key) or []:
            norm = normalize_text(str(raw))
            if norm:
                out.add(norm)
    return frozenset(out)


def _compile_templates(section: dict[str, Any] | None) -> tuple[_CompiledTemplate, ...]:
    """Compile '{medicine}' whole-message templates sorted most-specific first."""
    if not isinstance(section, dict):
        return ()
    compiled: list[_CompiledTemplate] = []
    seen: set[tuple[str, str]] = set()
    marker = "{medicine}"
    for lang_key in ("bn", "en", "banglish"):
        for raw in section.get(lang_key) or []:
            raw_str = str(raw)
            if marker not in raw_str:
                continue
            raw_prefix, raw_suffix = raw_str.split(marker, 1)
            prefix = normalize_text(raw_prefix)
            suffix = normalize_text(raw_suffix)
            if not prefix and not suffix:
                continue
            key = (prefix, suffix)
            if key not in seen:
                seen.add(key)
                compiled.append(_CompiledTemplate(prefix=prefix, suffix=suffix))
    compiled.sort(key=lambda t: (len(t.prefix) + len(t.suffix), len(t.prefix)), reverse=True)
    return tuple(compiled)


def _collect_triage_symptoms() -> set[str]:
    """Collect normalized symptom and category phrases from triage_rules.json."""
    rules = load_triage_rules()
    phrases: set[str] = set()
    sym_map = rules.get("symptom_keywords") or {}
    for lang_key in ("bn", "en", "banglish"):
        for raw in sym_map.get(lang_key) or []:
            norm = normalize_text(str(raw))
            if norm:
                phrases.add(norm)
    for cat in rules.get("categories") or []:
        if not isinstance(cat, dict):
            continue
        kw_map = cat.get("keywords") or {}
        for lang_key in ("bn", "en", "banglish"):
            for raw in kw_map.get(lang_key) or []:
                norm = normalize_text(str(raw))
                if norm:
                    phrases.add(norm)
    return phrases


def _extract_template_target(norm_text: str, tpl: _CompiledTemplate) -> str | None:
    """Match an entire normalized message against a compiled prefix + {medicine} + suffix template."""
    text = norm_text
    if tpl.prefix:
        if not text.startswith(tpl.prefix + " "):
            return None
        text = text[len(tpl.prefix) + 1 :]
    if tpl.suffix:
        if not text.endswith(" " + tpl.suffix):
            return None
        text = text[: -(len(tpl.suffix) + 1)]
    target = " ".join(text.split())
    return target or None


class MedicineFastPathMatcher:
    """Strict whole-phrase deterministic matcher for Slice 4.3 read fast path."""

    def __init__(self, intents_data: dict[str, Any] | None = None) -> None:
        data = intents_data if intents_data is not None else load_medicine_intents()
        intents = data.get("intents") or {}

        self._schedule_today = _extract_lang_phrases(intents.get("schedule_today"))
        self._next_dose = _extract_lang_phrases(intents.get("next_dose"))
        self._medicine_list = _extract_lang_phrases(intents.get("medicine_list"))

        dose_cfg = intents.get("dose_status") or {}
        self._dose_templates = _compile_templates(dose_cfg.get("templates"))
        self._generic_stop_targets: frozenset[str] = frozenset(
            normalize_text(str(w))
            for w in (dose_cfg.get("generic_stop_targets") or [])
            if normalize_text(str(w))
        )
        self._blocked_target_words: frozenset[str] = frozenset(
            normalize_text(str(w))
            for w in (dose_cfg.get("blocked_target_words") or [])
            if normalize_text(str(w))
        )

        inter_cfg = intents.get("check_interactions") or {}
        self._interaction_exact = _extract_lang_phrases(inter_cfg.get("exact_no_medicine"))
        self._interaction_templates = _compile_templates(inter_cfg.get("templates"))

        # Combine symptom keywords from triage_rules.json + medicine_intents.json
        symptoms = _collect_triage_symptoms()
        symptoms |= _extract_lang_phrases(data.get("symptom_keywords"))
        self._symptom_phrases: tuple[str, ...] = tuple(sorted(symptoms, key=len, reverse=True))

    def has_symptom_keyword(self, norm_text: str) -> bool:
        if not norm_text:
            return False
        return any(contains_phrase(norm_text, sym) for sym in self._symptom_phrases)

    def _is_valid_target(self, target: str, *, check_blocked_words: bool) -> bool:
        if not target:
            return False
        tokens = target.split()
        if not (1 <= len(tokens) <= 4):
            return False
        if target in self._generic_stop_targets:
            return False
        if len(tokens) == 1 and tokens[0] in self._generic_stop_targets:
            return False
        if check_blocked_words:
            for blk in self._blocked_target_words:
                if contains_phrase(target, blk):
                    return False
        return True

    def match(self, message: str) -> MedicineIntentMatch | None:
        """
        Return MedicineIntentMatch ONLY on strict whole-phrase match without symptom keywords.
        Returns None ("no match") for bare words, symptoms, or ambiguous phrasing.
        """
        norm_text = normalize_text(message or "")
        if not norm_text:
            return None

        # Never handle symptom-bearing messages on the read fast path
        if self.has_symptom_keyword(norm_text):
            return None

        tokens = norm_text.split()
        # A bare single generic word must never trigger any fast-path intent
        if len(tokens) == 1 and norm_text in self._generic_stop_targets:
            return None

        # 1. Exact whole-phrase intents (all multi-word phrases in medicine_intents.json)
        if norm_text in self._schedule_today:
            return MedicineIntentMatch(intent="schedule_today")
        if norm_text in self._next_dose:
            return MedicineIntentMatch(intent="next_dose")
        if norm_text in self._medicine_list:
            return MedicineIntentMatch(intent="medicine_list")
        if norm_text in self._interaction_exact:
            return MedicineIntentMatch(intent="check_interactions", medicine_ref=None)

        # 2. Strict whole-message templates with {medicine}
        for tpl in self._dose_templates:
            target = _extract_template_target(norm_text, tpl)
            if target and self._is_valid_target(target, check_blocked_words=True):
                return MedicineIntentMatch(intent="dose_status", medicine_ref=target)

        for tpl in self._interaction_templates:
            target = _extract_template_target(norm_text, tpl)
            if target and self._is_valid_target(target, check_blocked_words=False):
                return MedicineIntentMatch(intent="check_interactions", medicine_ref=target)

        return None


_fast_path_matcher: MedicineFastPathMatcher | None = None


def get_medicine_fast_path_matcher() -> MedicineFastPathMatcher:
    """Singleton accessor for MedicineFastPathMatcher."""
    global _fast_path_matcher
    if _fast_path_matcher is None:
        _fast_path_matcher = MedicineFastPathMatcher()
    return _fast_path_matcher


def _resolve_now_dt(input: AgentInput, identity_now: datetime | None) -> datetime:
    if isinstance(identity_now, datetime):
        if identity_now.tzinfo is None:
            return identity_now.replace(tzinfo=DHAKA_TZ)
        return identity_now.astimezone(DHAKA_TZ)
    ctx_now = (input.context or {}).get("now")
    if ctx_now:
        parsed = parse_datetime_dhaka(ctx_now)
        if parsed is not None:
            return parsed
    return now_dhaka()


async def medicine_read_fast_path(input: AgentInput) -> AgentOutput | None:
    """
    Slice 4.3 deterministic read fast-path hook for AgentOrchestrator.
    - Runs after RED triage rules and yes/no confirmation check.
    - Answers without any LLM call and without incrementing the daily chat quota.
    - Never logs message text or medicine names.
    """
    start = time.perf_counter()
    identity = get_execution_identity()
    user_id = identity.user_id
    role = identity.role or "patient"
    if not user_id or role != "patient":
        return None

    matched = get_medicine_fast_path_matcher().match(input.message)
    if matched is None:
        return None

    now_dt = _resolve_now_dt(input, identity.now)
    language = input.language or "bn"
    svc = get_medicine_service()

    if matched.intent == "schedule_today":
        today_data = await svc.get_today_doses(user_id=user_id, now=now_dt)
        response_text = format_today_doses(today_data, language=language)
    elif matched.intent == "next_dose":
        today_data = await svc.get_today_doses(user_id=user_id, now=now_dt)
        response_text = format_next_pending_dose(
            today_data, language=language, now=now_dt
        )
    elif matched.intent == "medicine_list":
        meds = await svc.list_medicines(user_id=user_id, active_only=True)
        response_text = format_active_medicines(
            meds, language=language, active_only=True
        )
    elif matched.intent == "dose_status":
        med_ref = matched.medicine_ref or ""
        active_meds = await svc.list_medicines(user_id=user_id, active_only=True)
        match_res = match_active_medicine(med_ref, active_meds)
        if match_res.status != "matched" or match_res.match is None:
            response_text = format_medicine_ref_question(
                med_ref, match_res, active_meds, language=language
            )
        else:
            med_id = str(match_res.match["id"])
            med_name = str(match_res.match.get("name") or "")
            today_data = await svc.get_today_doses(user_id=user_id, now=now_dt)
            doses_for_med = [
                d
                for d in (today_data.get("doses") or [])
                if d.get("medicine_id") == med_id
            ]
            response_text = format_medicine_status(
                med_name, doses_for_med, language=language
            )
    else:  # check_interactions
        if not matched.medicine_ref:
            response_text = format_interaction_answer(None, [], language=language)
        else:
            active_meds = await svc.list_medicines(user_id=user_id, active_only=True)
            response_text = format_interaction_answer(
                matched.medicine_ref, active_meds, language=language
            )

    duration_ms = (time.perf_counter() - start) * 1000
    logger.info(
        "Medicine fast path completed: intent=%s duration_ms=%.2f",
        matched.intent,
        duration_ms,
    )
    return AgentOutput(
        response_text=response_text,
        severity="green",
        events=[],
        metadata={
            "reason_code": f"fast_path_{matched.intent}",
            "intent": matched.intent,
            "fast_path": True,
            "agent": "medicine",
            "suggested_action": "open_medicine_tab",
            "show_emergency_actions": False,
            "suggest_doctor": False,
            "notify_guardian": False,
            "rule_ids": [],
        },
        usage=None,
    )
