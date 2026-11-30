from dataclasses import dataclass, field
from datetime import datetime, timedelta
import json
from pathlib import Path
import re
import time
from typing import Any
import unicodedata

from app.core.datetime_utils import now_dhaka, parse_datetime_dhaka
from app.modules.readings.units import SUGAR_UNITS, convert_sugar, mmol_to_mgdl

RULES_FILE_PATH = Path(__file__).resolve().parent / "triage_rules.json"

SEVERITY_RANK: dict[str, int] = {
    "green": 0,
    "yellow": 1,
    "red": 2,
}

_BANGLA_TO_ASCII_DIGITS = str.maketrans("০১২৩৪৫৬৭৮৯", "0123456789")
_STRIP_EMPTY_CHARS = {"'", "\u2018", "\u2019", "\u200b", "\u200c", "\ufeff"}

# Duration / frequency / tablet-dose suffixes that should not be mistaken for sugar readings.
_NON_SUGAR_FOLLOWING_WORDS = (
    "দিন",
    "ঘণ্টা",
    "ঘন্টা",
    "মিনিট",
    "সপ্তাহ",
    "মাস",
    "বছর",
    "বার",
    "বেলা",
    "টা",
    "টি",
    "day",
    "days",
    "hour",
    "hours",
    "hr",
    "hrs",
    "minute",
    "minutes",
    "min",
    "mins",
    "week",
    "weeks",
    "month",
    "months",
    "year",
    "years",
    "time",
    "times",
    "tablet",
    "tablets",
    "pill",
    "pills",
    "ml",
    "mcg",
)

_BP_SLASH_RE = re.compile(r"(?<![\d/])(\d{2,3})\s*/\s*(\d{2,3})(?![\d/])")
_NUMBER_RE = re.compile(r"(\d+(?:\.\d+)?)")
_SUGAR_EXPLICIT_UNIT_RE = re.compile(
    r"^\s*(mmol\s*/?\s*l|mmol|mg\s*/?\s*dl|mgdl)",
    re.IGNORECASE,
)
_EXPLICIT_UNIT_ANYWHERE_RE = re.compile(
    r"(\d+(?:\.\d+)?)\s*(mmol\s*/?\s*l|mmol|mg\s*/?\s*dl|mgdl)",
    re.IGNORECASE,
)


def max_severity(*severities: str | None) -> str:
    """Return the highest severity among inputs ('green' < 'yellow' < 'red')."""
    best = "green"
    best_rank = 0
    for sev in severities:
        if isinstance(sev, str):
            norm = sev.strip().lower()
            rank = SEVERITY_RANK.get(norm, -1)
            if rank > best_rank:
                best = norm
                best_rank = rank
    return best


def convert_bangla_digits(text: str) -> str:
    """Convert Bangla digits (০-৯) to ASCII digits (0-9)."""
    return text.translate(_BANGLA_TO_ASCII_DIGITS)


def _is_word_char(ch: str) -> bool:
    """Return True if ch is a Unicode letter, combining mark, number, or ZWJ."""
    if not ch:
        return False
    if ch == "\u200d":
        return True
    return unicodedata.category(ch)[0] in ("L", "M", "N")


def normalize_text(text: str) -> str:
    """
    Normalize text before keyword/phrase matching:
    1. Unicode NFC
    2. Lower-case
    3. Convert Bangla digits to ASCII
    4. Remove punctuation (preserving Unicode letters and Bangla combining marks)
    5. Collapse whitespace
    """
    if not text:
        return ""
    nfc = unicodedata.normalize("NFC", text).lower()
    digits_norm = convert_bangla_digits(nfc)

    out_chars: list[str] = []
    for ch in digits_norm:
        if ch in _STRIP_EMPTY_CHARS:
            continue
        if _is_word_char(ch):
            out_chars.append(ch)
        else:
            out_chars.append(" ")
    return " ".join("".join(out_chars).split())


def contains_phrase(normalized_text: str, normalized_phrase: str) -> bool:
    """Match whole words or phrases on normalized space-delimited text (no substring hits)."""
    if not normalized_text or not normalized_phrase:
        return False
    return f" {normalized_phrase} " in f" {normalized_text} "


def _prepare_numeric_text(text: str) -> str:
    """Prepare text for numeric extraction (NFC, lower-case, ASCII digits; keeps '.' and '/')."""
    if not text:
        return ""
    nfc = unicodedata.normalize("NFC", text).lower()
    digits_norm = convert_bangla_digits(nfc)
    return "".join(ch for ch in digits_norm if ch not in _STRIP_EMPTY_CHARS)


def _has_boundary(text: str, start: int, end: int) -> bool:
    """Check Unicode word boundaries around text[start:end]."""
    left_ok = start == 0 or not _is_word_char(text[start - 1])
    right_ok = end >= len(text) or not _is_word_char(text[end])
    return left_ok and right_ok


def _find_keyword_spans(text: str, keywords: list[str]) -> list[tuple[int, int]]:
    """Find non-overlapping boundary-aligned spans for any keyword in keywords."""
    spans: list[tuple[int, int]] = []
    sorted_kws = sorted({k for k in keywords if k}, key=len, reverse=True)
    for kw in sorted_kws:
        start_idx = 0
        while True:
            pos = text.find(kw, start_idx)
            if pos == -1:
                break
            end_pos = pos + len(kw)
            if _has_boundary(text, pos, end_pos):
                spans.append((pos, end_pos))
            start_idx = pos + 1
    spans.sort()
    return spans


def _normalize_explicit_unit(raw_unit: str | None) -> str | None:
    if not raw_unit:
        return None
    compact = re.sub(r"[\s/]+", "", raw_unit.lower())
    if compact in ("mmoll", "mmol"):
        return "mmol/L"
    if compact in ("mgdl",):
        return "mg/dL"
    return None


@dataclass
class ExtractedSugar:
    raw_value: float
    explicit_unit: str | None
    interpreted_unit: str | None
    mgdl_value: float | None
    ambiguous: bool


@dataclass
class ExtractedBP:
    systolic: int
    diastolic: int


@dataclass
class RuleEvaluation:
    """Result returned by TriageRuleEngine.evaluate."""

    severity: str
    rule_ids: list[str] = field(default_factory=list)
    notify_guardian: bool = False
    is_self_harm: bool = False
    reason_code: str = "none"
    duration_ms: float = 0.0
    matched_symptoms: bool = False


def load_triage_rules(path: Path | None = None) -> dict[str, Any]:
    """Load and validate triage rules from triage_rules.json."""
    target = path or RULES_FILE_PATH
    with target.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError("triage_rules.json must contain a JSON object")
    return data


class TriageRuleEngine:
    """Deterministic safety rule engine loaded from triage_rules.json."""

    def __init__(self, rules: dict[str, Any] | None = None) -> None:
        self.rules = rules if rules is not None else load_triage_rules()

        heuristic = self.rules.get("sugar_unit_heuristic") or {}
        self.mmol_max_exclusive = float(heuristic.get("mmol_l_max_exclusive", 20.0))
        self.mgdl_min_exclusive = float(heuristic.get("mg_dl_min_exclusive", 40.0))
        ambig = heuristic.get("ambiguous_range_inclusive", [20.0, 40.0])
        self.ambiguous_min = float(ambig[0])
        self.ambiguous_max = float(ambig[1])
        self.saved_max_age_hours = int(heuristic.get("saved_reading_max_age_hours", 6))

        # Index threshold rules by ID
        self.threshold_rules: dict[str, dict[str, Any]] = {}
        for tr in self.rules.get("threshold_rules", []):
            if isinstance(tr, dict) and tr.get("id"):
                self.threshold_rules[str(tr["id"])] = tr

        # Pre-normalize category keywords
        self._compiled_categories: list[dict[str, Any]] = []
        for cat in self.rules.get("categories", []):
            if not isinstance(cat, dict):
                continue
            kw_map = cat.get("keywords") or {}
            phrases: list[str] = []
            for lang_key in ("bn", "en", "banglish"):
                for item in kw_map.get(lang_key, []) or []:
                    norm_item = normalize_text(str(item))
                    if norm_item and norm_item not in phrases:
                        phrases.append(norm_item)
            self._compiled_categories.append(
                {
                    "id": str(cat["id"]),
                    "severity": str(cat.get("severity", "red")).lower(),
                    "notify_guardian": bool(cat.get("notify_guardian", True)),
                    "phrases": phrases,
                }
            )

        # Pre-normalize symptom keywords (used for sugar > 300 and 6h saved readings)
        sym_map = self.rules.get("symptom_keywords") or {}
        self._symptom_phrases: list[str] = []
        for lang_key in ("bn", "en", "banglish"):
            for item in sym_map.get(lang_key, []) or []:
                norm_item = normalize_text(str(item))
                if norm_item and norm_item not in self._symptom_phrases:
                    self._symptom_phrases.append(norm_item)

        # Pre-prepare extraction keywords (preserving NFC + lowercase + ASCII digits)
        ext_map = self.rules.get("extraction_keywords") or {}
        self._sugar_keywords: list[str] = []
        for lang_key in ("bn", "en", "banglish"):
            for item in (ext_map.get("sugar") or {}).get(lang_key, []) or []:
                prep = _prepare_numeric_text(str(item)).strip()
                if prep and prep not in self._sugar_keywords:
                    self._sugar_keywords.append(prep)

        self._bp_keywords: list[str] = []
        for lang_key in ("bn", "en", "banglish"):
            for item in (ext_map.get("bp") or {}).get(lang_key, []) or []:
                prep = _prepare_numeric_text(str(item)).strip()
                if prep and prep not in self._bp_keywords:
                    self._bp_keywords.append(prep)

    def interpret_sugar_value(
        self, raw_value: float, explicit_unit: str | None = None
    ) -> ExtractedSugar:
        """
        Apply explicit unit or documented sugar unit heuristic:
        - < 20 -> mmol/L (1 mmol/L = 18 mg/dL)
        - > 40 -> mg/dL
        - 20..40 inclusive (without explicit unit) -> ambiguous -> treated as RED
        """
        if explicit_unit in SUGAR_UNITS:
            mgdl = (
                mmol_to_mgdl(raw_value)
                if explicit_unit == "mmol/L"
                else float(raw_value)
            )
            return ExtractedSugar(
                raw_value=raw_value,
                explicit_unit=explicit_unit,
                interpreted_unit=explicit_unit,
                mgdl_value=mgdl,
                ambiguous=False,
            )

        if raw_value < self.mmol_max_exclusive:
            return ExtractedSugar(
                raw_value=raw_value,
                explicit_unit=None,
                interpreted_unit="mmol/L",
                mgdl_value=mmol_to_mgdl(raw_value),
                ambiguous=False,
            )

        if raw_value > self.mgdl_min_exclusive:
            return ExtractedSugar(
                raw_value=raw_value,
                explicit_unit=None,
                interpreted_unit="mg/dL",
                mgdl_value=float(raw_value),
                ambiguous=False,
            )

        return ExtractedSugar(
            raw_value=raw_value,
            explicit_unit=None,
            interpreted_unit=None,
            mgdl_value=None,
            ambiguous=True,
        )

    def extract_bp_readings(self, text: str) -> tuple[list[ExtractedBP], str]:
        """
        Extract systolic/diastolic BP pairs from text and return (readings, masked_text)
        where matched BP spans are replaced with spaces so they are not parsed as sugar.
        """
        prepared = _prepare_numeric_text(text)
        if not prepared:
            return [], ""

        bp_kw_spans = _find_keyword_spans(prepared, self._bp_keywords)
        has_bp_kw = bool(bp_kw_spans)

        readings: list[ExtractedBP] = []
        matched_spans: list[tuple[int, int]] = []

        for match in _BP_SLASH_RE.finditer(prepared):
            sys_val = int(match.group(1))
            dia_val = int(match.group(2))
            if not (60 <= sys_val <= 350 and 30 <= dia_val <= 250 and sys_val > dia_val):
                continue
            if has_bp_kw or (sys_val >= 70 and dia_val >= 40):
                readings.append(ExtractedBP(systolic=sys_val, diastolic=dia_val))
                matched_spans.append((match.start(), match.end()))

        # Spoken form: e.g. "bp 190 by 110" or "প্রেশার ১৯০ বাই ১১০"
        for _, kw_end in bp_kw_spans:
            window = prepared[kw_end : kw_end + 30]
            spoken = re.search(
                r"(?<![\d/])(\d{2,3})\s*(?:by|বাই)\s*(\d{2,3})(?![\d/])",
                window,
            )
            if spoken:
                sys_val = int(spoken.group(1))
                dia_val = int(spoken.group(2))
                if 60 <= sys_val <= 350 and 30 <= dia_val <= 250 and sys_val > dia_val:
                    span = (kw_end + spoken.start(), kw_end + spoken.end())
                    if not any(
                        s <= span[0] < e or s < span[1] <= e for s, e in matched_spans
                    ):
                        readings.append(
                            ExtractedBP(systolic=sys_val, diastolic=dia_val)
                        )
                        matched_spans.append(span)

        chars = list(prepared)
        for s, e in matched_spans:
            for i in range(s, e):
                chars[i] = " "
        return readings, "".join(chars)

    def _is_non_sugar_unit_after(self, text: str, num_end: int) -> bool:
        tail = text[num_end : num_end + 20].lstrip()
        if not tail:
            return False
        # Bare "mg" or "এমজি" (tablet strength) unless "mg/dl"
        if re.match(r"^(?:mg|এমজি)(?!\s*/?\s*dl)", tail, re.IGNORECASE):
            if len(tail) == 2 or not _is_word_char(tail[2]):
                return True
        for word in _NON_SUGAR_FOLLOWING_WORDS:
            if tail.startswith(word):
                after = tail[len(word) : len(word) + 1]
                if not after or not _is_word_char(after):
                    return True
        return False

    def extract_sugar_readings(
        self, text: str, masked_text: str | None = None
    ) -> list[ExtractedSugar]:
        """Extract blood sugar readings from text and interpret units via the heuristic."""
        if masked_text is None:
            _, masked_text = self.extract_bp_readings(text)
        if not masked_text:
            return []

        results: list[ExtractedSugar] = []
        seen_num_spans: set[tuple[int, int]] = set()

        # 1. Explicit glucose unit anywhere in text (e.g. "7.8 mmol/L", "320 mg/dL")
        for match in _EXPLICIT_UNIT_ANYWHERE_RE.finditer(masked_text):
            num_start, num_end = match.start(1), match.end(1)
            if not _has_boundary(masked_text, num_start, num_end):
                continue
            unit_end = match.end(2)
            if unit_end < len(masked_text) and _is_word_char(masked_text[unit_end]):
                continue
            unit = _normalize_explicit_unit(match.group(2))
            if unit is None:
                continue
            val = float(match.group(1))
            seen_num_spans.add((num_start, num_end))
            results.append(self.interpret_sugar_value(val, explicit_unit=unit))

        # 2. <sugar_keyword> ... <number> [optional unit]
        sugar_kw_spans = _find_keyword_spans(masked_text, self._sugar_keywords)
        for _, kw_end in sugar_kw_spans:
            raw_window = masked_text[kw_end : kw_end + 35]
            stop_match = re.search(r"[!?\n।]", raw_window)
            window = raw_window[: stop_match.start()] if stop_match else raw_window

            for num_match in _NUMBER_RE.finditer(window):
                abs_start = kw_end + num_match.start(1)
                abs_end = kw_end + num_match.end(1)
                if not _has_boundary(masked_text, abs_start, abs_end):
                    continue
                if abs_start in {s for s, _ in seen_num_spans} or any(
                    s <= abs_start < e or s < abs_end <= e for s, e in seen_num_spans
                ):
                    break
                if self._is_non_sugar_unit_after(masked_text, abs_end):
                    continue

                tail = masked_text[abs_end : abs_end + 20]
                unit_match = _SUGAR_EXPLICIT_UNIT_RE.match(tail)
                explicit_unit: str | None = None
                if unit_match:
                    unit_abs_end = abs_end + unit_match.end(1)
                    if unit_abs_end >= len(masked_text) or not _is_word_char(
                        masked_text[unit_abs_end]
                    ):
                        explicit_unit = _normalize_explicit_unit(unit_match.group(1))

                val = float(num_match.group(1))
                seen_num_spans.add((abs_start, abs_end))
                results.append(
                    self.interpret_sugar_value(val, explicit_unit=explicit_unit)
                )
                break

        # 3. <number> <sugar_keyword> (e.g. "320 sugar")
        for kw_start, _ in sugar_kw_spans:
            prefix_start = max(0, kw_start - 15)
            prefix = masked_text[prefix_start:kw_start]
            m = re.search(r"(\d+(?:\.\d+)?)\s*$", prefix)
            if not m:
                continue
            abs_start = prefix_start + m.start(1)
            abs_end = prefix_start + m.end(1)
            if not _has_boundary(masked_text, abs_start, abs_end):
                continue
            if any(s <= abs_start < e or s < abs_end <= e for s, e in seen_num_spans):
                continue
            val = float(m.group(1))
            seen_num_spans.add((abs_start, abs_end))
            results.append(self.interpret_sugar_value(val, explicit_unit=None))

        return results

    def _is_within_saved_window(
        self, measured_at: Any, now_dt: datetime, max_age_hours: int
    ) -> bool:
        measured_dt = parse_datetime_dhaka(measured_at)
        if measured_dt is None:
            return False
        earliest = now_dt - timedelta(hours=max_age_hours)
        latest = now_dt + timedelta(minutes=5)
        return earliest <= measured_dt <= latest

    def _check_saved_readings(
        self,
        context: dict[str, Any] | None,
        has_symptoms: bool,
    ) -> bool:
        """
        Check daily_summary latest_sugar / latest_bp (if measured within last 6 hours)
        combined with symptom keywords in the chat message.
        """
        if not context or not has_symptoms:
            return False

        rule = self.threshold_rules.get("saved_reading_with_symptoms")
        if not rule:
            return False

        max_age_hours = int(rule.get("max_age_hours", self.saved_max_age_hours))
        sugar_gt = float(rule.get("sugar_gt_mgdl", 300.0))
        sugar_lt = float(rule.get("sugar_lt_mgdl", 50.0))
        bp_sys_gt = int(rule.get("bp_systolic_gt", 180))
        bp_dia_gt = int(rule.get("bp_diastolic_gt", 120))

        now_dt = parse_datetime_dhaka(context.get("now")) or now_dhaka()

        latest_sugar = context.get("latest_sugar")
        if isinstance(latest_sugar, dict) and self._is_within_saved_window(
            latest_sugar.get("measured_at"), now_dt, max_age_hours
        ):
            raw_val = latest_sugar.get("value")
            unit = latest_sugar.get("unit")
            if isinstance(raw_val, (int, float)) and not isinstance(raw_val, bool):
                if isinstance(unit, str) and unit in SUGAR_UNITS:
                    mgdl = convert_sugar(float(raw_val), unit, "mg/dL")
                else:
                    interpreted = self.interpret_sugar_value(float(raw_val))
                    mgdl = interpreted.mgdl_value
                if mgdl is not None and (mgdl > sugar_gt or mgdl < sugar_lt):
                    return True

        latest_bp = context.get("latest_bp")
        if isinstance(latest_bp, dict) and self._is_within_saved_window(
            latest_bp.get("measured_at"), now_dt, max_age_hours
        ):
            sys_val = latest_bp.get("systolic")
            dia_val = latest_bp.get("diastolic")
            if (
                isinstance(sys_val, (int, float))
                and not isinstance(sys_val, bool)
                and sys_val > bp_sys_gt
            ) or (
                isinstance(dia_val, (int, float))
                and not isinstance(dia_val, bool)
                and dia_val > bp_dia_gt
            ):
                return True

        return False

    def evaluate(
        self,
        message: str,
        context: dict[str, Any] | None = None,
    ) -> RuleEvaluation:
        """Run all deterministic category and threshold rules on message + context."""
        start = time.perf_counter()
        norm_text = normalize_text(message)

        fired_rules: list[tuple[str, str, bool]] = []  # (rule_id, severity, notify_guardian)

        def _add_fired(rule_id: str, sev: str, notify: bool) -> None:
            if not any(r[0] == rule_id for r in fired_rules):
                fired_rules.append((rule_id, sev, notify))

        # 1. Category keyword rules
        for cat in self._compiled_categories:
            if any(contains_phrase(norm_text, phrase) for phrase in cat["phrases"]):
                _add_fired(cat["id"], cat["severity"], cat["notify_guardian"])

        # 2. Symptom keywords (used for sugar > 300 and 6-hour daily_summary checks)
        has_symptoms = any(
            contains_phrase(norm_text, sym) for sym in self._symptom_phrases
        )

        # 3. Numeric BP & Sugar extraction + threshold checks
        bp_readings, masked_text = self.extract_bp_readings(message)
        bp_rule = self.threshold_rules.get("bp_crisis")
        if bp_rule:
            sys_gt = int(bp_rule.get("systolic_gt", 180))
            dia_gt = int(bp_rule.get("diastolic_gt", 120))
            for bp in bp_readings:
                if bp.systolic > sys_gt or bp.diastolic > dia_gt:
                    _add_fired(
                        "bp_crisis",
                        str(bp_rule.get("severity", "red")).lower(),
                        bool(bp_rule.get("notify_guardian", True)),
                    )

        sugar_readings = self.extract_sugar_readings(message, masked_text=masked_text)
        sugar_critical_rule = self.threshold_rules.get("sugar_critical")
        sugar_ambig_rule = self.threshold_rules.get("sugar_ambiguous_unit")
        sugar_sym_rule = self.threshold_rules.get("sugar_high_with_symptoms")

        for sugar in sugar_readings:
            if sugar.ambiguous:
                if sugar_ambig_rule:
                    _add_fired(
                        "sugar_ambiguous_unit",
                        str(sugar_ambig_rule.get("severity", "red")).lower(),
                        bool(sugar_ambig_rule.get("notify_guardian", True)),
                    )
                continue

            if sugar.mgdl_value is None:
                continue

            if sugar_critical_rule:
                gt_val = float(sugar_critical_rule.get("gt", 400.0))
                lt_val = float(sugar_critical_rule.get("lt", 50.0))
                if sugar.mgdl_value > gt_val or sugar.mgdl_value < lt_val:
                    _add_fired(
                        "sugar_critical",
                        str(sugar_critical_rule.get("severity", "red")).lower(),
                        bool(sugar_critical_rule.get("notify_guardian", True)),
                    )

            if sugar_sym_rule and has_symptoms:
                sym_gt = float(sugar_sym_rule.get("gt", 300.0))
                if sugar.mgdl_value > sym_gt:
                    _add_fired(
                        "sugar_high_with_symptoms",
                        str(sugar_sym_rule.get("severity", "red")).lower(),
                        bool(sugar_sym_rule.get("notify_guardian", True)),
                    )

        # 4. Saved daily_summary reading within last 6 hours + symptoms
        if self._check_saved_readings(context=context, has_symptoms=has_symptoms):
            saved_rule = self.threshold_rules["saved_reading_with_symptoms"]
            _add_fired(
                "saved_reading_with_symptoms",
                str(saved_rule.get("severity", "red")).lower(),
                bool(saved_rule.get("notify_guardian", True)),
            )

        rule_ids = [r[0] for r in fired_rules]
        highest_sev = max_severity(*(r[1] for r in fired_rules))
        is_self_harm = "self_harm" in rule_ids

        if is_self_harm:
            notify_guardian = False
            reason_code = "self_harm"
        else:
            notify_guardian = any(r[2] for r in fired_rules)
            highest_rule = next(
                (r[0] for r in fired_rules if r[1] == highest_sev),
                None,
            )
            reason_code = highest_rule or "none"

        duration_ms = (time.perf_counter() - start) * 1000
        return RuleEvaluation(
            severity=highest_sev,
            rule_ids=rule_ids,
            notify_guardian=notify_guardian,
            is_self_harm=is_self_harm,
            reason_code=reason_code,
            duration_ms=duration_ms,
            matched_symptoms=has_symptoms,
        )

    def evaluate_reading(self, reading: dict[str, Any]) -> RuleEvaluation:
        """Evaluate a structured sugar or BP reading against threshold rules."""
        start = time.perf_counter()
        fired_rules: list[tuple[str, str, bool]] = []

        def _add_fired(rule_id: str, sev: str, notify: bool) -> None:
            if not any(r[0] == rule_id for r in fired_rules):
                fired_rules.append((rule_id, sev, notify))

        reading_type = str(reading.get("type") or "").strip().lower()
        if reading_type == "sugar":
            raw_val = reading.get("value")
            unit = reading.get("unit")
            if (
                isinstance(raw_val, (int, float))
                and not isinstance(raw_val, bool)
                and isinstance(unit, str)
                and unit in SUGAR_UNITS
            ):
                mgdl = convert_sugar(float(raw_val), unit, "mg/dL")
                sugar_critical_rule = self.threshold_rules.get("sugar_critical")
                if sugar_critical_rule:
                    gt_val = float(sugar_critical_rule.get("gt", 400.0))
                    lt_val = float(sugar_critical_rule.get("lt", 50.0))
                    if mgdl > gt_val or mgdl < lt_val:
                        _add_fired(
                            "sugar_critical",
                            str(sugar_critical_rule.get("severity", "red")).lower(),
                            bool(sugar_critical_rule.get("notify_guardian", True)),
                        )
        elif reading_type == "bp":
            sys_val = reading.get("systolic")
            dia_val = reading.get("diastolic")
            bp_rule = self.threshold_rules.get("bp_crisis")
            if (
                bp_rule
                and isinstance(sys_val, (int, float))
                and not isinstance(sys_val, bool)
                and isinstance(dia_val, (int, float))
                and not isinstance(dia_val, bool)
            ):
                sys_gt = int(bp_rule.get("systolic_gt", 180))
                dia_gt = int(bp_rule.get("diastolic_gt", 120))
                if int(sys_val) > sys_gt or int(dia_val) > dia_gt:
                    _add_fired(
                        "bp_crisis",
                        str(bp_rule.get("severity", "red")).lower(),
                        bool(bp_rule.get("notify_guardian", True)),
                    )

        rule_ids = [r[0] for r in fired_rules]
        highest_sev = max_severity(*(r[1] for r in fired_rules))
        notify_guardian = any(r[2] for r in fired_rules)
        highest_rule = next(
            (r[0] for r in fired_rules if r[1] == highest_sev),
            None,
        )
        duration_ms = (time.perf_counter() - start) * 1000
        return RuleEvaluation(
            severity=highest_sev,
            rule_ids=rule_ids,
            notify_guardian=notify_guardian,
            is_self_harm=False,
            reason_code=highest_rule or "none",
            duration_ms=duration_ms,
            matched_symptoms=False,
        )


_rule_engine: TriageRuleEngine | None = None


def get_rule_engine() -> TriageRuleEngine:
    """Singleton accessor for TriageRuleEngine."""
    global _rule_engine
    if _rule_engine is None:
        _rule_engine = TriageRuleEngine()
    return _rule_engine
