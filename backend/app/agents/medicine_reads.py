from dataclasses import dataclass, field
from datetime import datetime
from difflib import SequenceMatcher
import json
from pathlib import Path
import re
from typing import Any, Literal

from app.agents.safety_rules import convert_bangla_digits, normalize_text
from app.core.datetime_utils import parse_datetime_dhaka

TIME_WORDS_PATH = Path(__file__).resolve().parent / "time_words.json"
MEDICINE_INTENTS_PATH = Path(__file__).resolve().parent / "medicine_intents.json"

FUZZY_CONFIDENT_THRESHOLD = 0.88
FUZZY_UNCERTAIN_THRESHOLD = 0.65

_ASCII_TO_BANGLA_DIGITS = str.maketrans("0123456789", "০১২৩৪৫৬৭৮৯")
_TIME_24H_RE = re.compile(r"^(\d{1,2}):(\d{2})$")
_TIME_12H_RE = re.compile(
    r"^(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)$",
    re.IGNORECASE,
)


def to_bangla_digits(text: str) -> str:
    """Convert ASCII digits (0-9) to Bangla digits (০-৯)."""
    return text.translate(_ASCII_TO_BANGLA_DIGITS)


def is_english(language: str | None) -> bool:
    return isinstance(language, str) and language.strip().lower() == "en"


def localize_digits(text: str, language: str | None = "bn") -> str:
    """Convert ASCII digits to Bangla digits when language is Bangla."""
    if is_english(language):
        return text
    return to_bangla_digits(text)


def format_time_12h(time_hhmm: str, language: str | None = "bn") -> str:
    """Format a 24-hour 'HH:MM' string into 12-hour AM/PM with localized digits."""
    cleaned = convert_bangla_digits((time_hhmm or "").strip())
    match = _TIME_24H_RE.match(cleaned)
    if not match:
        return localize_digits(cleaned, language)
    hour = int(match.group(1))
    minute = int(match.group(2))
    if not (0 <= hour <= 23 and 0 <= minute <= 59):
        return localize_digits(cleaned, language)
    period = "AM" if hour < 12 else "PM"
    hour_12 = hour % 12
    if hour_12 == 0:
        hour_12 = 12
    formatted = f"{hour_12}:{minute:02d} {period}"
    return localize_digits(formatted, language)


def format_datetime_12h(dt_or_iso: Any, language: str | None = "bn") -> str:
    """Format a datetime or ISO 8601 string into 'YYYY-MM-DD, h:mm AM/PM' with localized digits."""
    dt = dt_or_iso if isinstance(dt_or_iso, datetime) else parse_datetime_dhaka(dt_or_iso)
    if dt is None:
        return localize_digits(str(dt_or_iso or ""), language)
    date_part = dt.strftime("%Y-%m-%d")
    time_part = format_time_12h(dt.strftime("%H:%M"), language=language)
    return f"{localize_digits(date_part, language)}, {time_part}"


def format_times_display(
    times: list[str],
    suggested_times: set[str] | list[str] | None,
    language: str | None = "bn",
) -> str:
    """Format a list of HH:MM times in 12-hour AM/PM, tagging suggested times."""
    suggested_set = set(suggested_times or [])
    en = is_english(language)
    tag = " (suggested)" if en else " (প্রস্তাবিত)"
    parts: list[str] = []
    for t in times:
        formatted = format_time_12h(t, language=language)
        if t in suggested_set:
            parts.append(f"{formatted}{tag}")
        else:
            parts.append(formatted)
    return ", ".join(parts)


def load_time_words(path: Path | None = None) -> dict[str, Any]:
    """Load vague time-word mappings from time_words.json."""
    target = path or TIME_WORDS_PATH
    with target.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError("time_words.json must contain a JSON object")
    return data


_TIME_WORD_MAP_CACHE: dict[str, str] | None = None


def _get_time_word_map() -> dict[str, str]:
    global _TIME_WORD_MAP_CACHE
    if _TIME_WORD_MAP_CACHE is None:
        data = load_time_words()
        mapping: dict[str, str] = {}
        for entry in data.get("entries", []):
            if not isinstance(entry, dict):
                continue
            target_time = str(entry.get("time") or "").strip()
            if not _TIME_24H_RE.match(target_time):
                continue
            for lang_key in ("bn", "en", "banglish"):
                for word in entry.get(lang_key, []) or []:
                    norm = normalize_text(str(word))
                    if norm:
                        mapping[norm] = target_time
        _TIME_WORD_MAP_CACHE = mapping
    return _TIME_WORD_MAP_CACHE


def parse_time_input(raw: str) -> tuple[str | None, bool]:
    """
    Parse a time string ('HH:MM', 12-hour AM/PM, or vague time word from time_words.json).
    Returns (hhmm, is_suggested). Returns (None, False) for invalid or frequency-only inputs.
    """
    if not isinstance(raw, str):
        return None, False
    cleaned = convert_bangla_digits(raw).strip()
    if not cleaned:
        return None, False

    m24 = _TIME_24H_RE.match(cleaned)
    if m24:
        hour = int(m24.group(1))
        minute = int(m24.group(2))
        if 0 <= hour <= 23 and 0 <= minute <= 59:
            return f"{hour:02d}:{minute:02d}", False
        return None, False

    m12 = _TIME_12H_RE.match(cleaned)
    if m12:
        hour = int(m12.group(1))
        minute = int(m12.group(2) or "0")
        period = m12.group(3).replace(".", "").lower()
        if 1 <= hour <= 12 and 0 <= minute <= 59:
            if period == "am":
                hour24 = 0 if hour == 12 else hour
            else:
                hour24 = 12 if hour == 12 else hour + 12
            return f"{hour24:02d}:{minute:02d}", False
        return None, False

    norm = normalize_text(cleaned)
    if not norm:
        return None, False
    mapped = _get_time_word_map().get(norm)
    if mapped is not None:
        return mapped, True

    return None, False


def parse_times_list(
    raw_times: list[str] | None,
) -> tuple[list[str], list[str], list[str]]:
    """
    Parse a list of time strings or time words.
    Returns (resolved_hhmm_deduped, suggested_hhmm_list, invalid_entries).
    """
    if not raw_times:
        return [], [], []
    resolved: list[str] = []
    suggested: list[str] = []
    invalid: list[str] = []
    seen_resolved: set[str] = set()
    seen_suggested: set[str] = set()

    for raw in raw_times:
        hhmm, is_sugg = parse_time_input(raw)
        if hhmm is None:
            invalid.append(str(raw))
            continue
        if hhmm not in seen_resolved:
            seen_resolved.add(hhmm)
            resolved.append(hhmm)
        if is_sugg and hhmm not in seen_suggested:
            seen_suggested.add(hhmm)
            suggested.append(hhmm)
    return resolved, suggested, invalid


_ALIAS_GROUPS_CACHE: list[frozenset[str]] | None = None


def _load_medicine_alias_groups() -> list[frozenset[str]]:
    """Load normalized bn/en/banglish medicine alias groups from medicine_intents.json."""
    global _ALIAS_GROUPS_CACHE
    if _ALIAS_GROUPS_CACHE is not None:
        return _ALIAS_GROUPS_CACHE
    groups: list[frozenset[str]] = []
    if MEDICINE_INTENTS_PATH.exists():
        try:
            with MEDICINE_INTENTS_PATH.open("r", encoding="utf-8") as fh:
                data = json.load(fh)
            raw_groups = (data.get("medicine_aliases") or {}).get("groups") or []
            for grp in raw_groups:
                if not isinstance(grp, dict):
                    continue
                variants: set[str] = set()
                canonical = normalize_text(str(grp.get("canonical") or ""))
                if canonical:
                    variants.add(canonical)
                for alias in grp.get("aliases") or []:
                    norm = normalize_text(str(alias))
                    if norm:
                        variants.add(norm)
                if variants:
                    groups.append(frozenset(variants))
        except Exception:
            groups = []
    _ALIAS_GROUPS_CACHE = groups
    return _ALIAS_GROUPS_CACHE


def expand_medicine_aliases(name_norm: str) -> set[str]:
    """Return normalized bn/en/banglish aliases matching a normalized medicine name or token."""
    if not name_norm:
        return set()
    expanded: set[str] = set()
    tokens = set(name_norm.split())
    for grp in _load_medicine_alias_groups():
        if name_norm in grp or any(tok in grp for tok in tokens):
            expanded.update(grp)
    return expanded


@dataclass
class MedicineMatchResult:
    """Result of fuzzy-matching a user-provided medicine reference against active medicines."""

    status: Literal["matched", "ambiguous", "uncertain", "not_found"]
    match: dict[str, Any] | None = None
    candidates: list[dict[str, Any]] = field(default_factory=list)
    score: float = 0.0


def _best_name_similarity(ref_norm: str, name_norm: str) -> float:
    if not ref_norm or not name_norm:
        return 0.0
    ref_variants = {ref_norm} | expand_medicine_aliases(ref_norm)
    name_variants = {name_norm} | expand_medicine_aliases(name_norm)
    name_tokens: set[str] = set()
    for nv in name_variants:
        name_tokens.update(tok for tok in nv.split() if tok)

    best = 0.0
    for rv in ref_variants:
        for nv in name_variants:
            ratio = SequenceMatcher(None, rv, nv).ratio()
            if ratio > best:
                best = ratio
        for tok in name_tokens:
            ratio = SequenceMatcher(None, rv, tok).ratio()
            if ratio > best:
                best = ratio
    return best


def match_active_medicine(
    ref: str,
    active_medicines: list[dict[str, Any]],
) -> MedicineMatchResult:
    """
    Fuzzy-match `ref` among the patient's active medicines using difflib + bn/en/banglish aliases.
    Returns 'matched', 'ambiguous', 'uncertain' (ask "Did you mean <name>?"), or 'not_found'.
    """
    ref_norm = normalize_text(ref or "")
    if not ref_norm or not active_medicines:
        return MedicineMatchResult(status="not_found")

    named_meds: list[tuple[dict[str, Any], str]] = []
    for med in active_medicines:
        name_norm = normalize_text(str(med.get("name") or ""))
        if name_norm:
            named_meds.append((med, name_norm))

    if not named_meds:
        return MedicineMatchResult(status="not_found")

    ref_aliases = {ref_norm} | expand_medicine_aliases(ref_norm)

    # 1. Exact normalized match or shared bn/en/banglish alias group match
    exact: list[dict[str, Any]] = []
    for med, name_norm in named_meds:
        name_aliases = {name_norm} | expand_medicine_aliases(name_norm)
        if name_norm == ref_norm or bool(ref_aliases & name_aliases):
            exact.append(med)
    if len(exact) == 1:
        return MedicineMatchResult(
            status="matched", match=exact[0], candidates=exact, score=1.0
        )
    if len(exact) > 1:
        return MedicineMatchResult(status="ambiguous", candidates=exact, score=1.0)

    # 2. Unambiguous prefix / token / substring match (requires at least 2 chars)
    if len(ref_norm) >= 2:
        partial_matches: list[dict[str, Any]] = []
        for med, name_norm in named_meds:
            tokens = name_norm.split()
            if (
                name_norm.startswith(ref_norm)
                or ref_norm.startswith(name_norm)
                or any(tok.startswith(ref_norm) for tok in tokens)
                or (len(ref_norm) >= 3 and ref_norm in name_norm)
            ):
                partial_matches.append(med)
        if len(partial_matches) > 1:
            return MedicineMatchResult(status="ambiguous", candidates=partial_matches)
        if len(partial_matches) == 1:
            chosen = partial_matches[0]
            close_others = [
                med
                for med, name_norm in named_meds
                if med is not chosen and _best_name_similarity(ref_norm, name_norm) >= 0.70
            ]
            if close_others:
                return MedicineMatchResult(
                    status="ambiguous",
                    candidates=[chosen, *close_others],
                )
            return MedicineMatchResult(
                status="matched", match=chosen, candidates=[chosen], score=0.95
            )

    # 3. High-threshold difflib similarity
    scored = sorted(
        ((_best_name_similarity(ref_norm, name_norm), med) for med, name_norm in named_meds),
        key=lambda item: item[0],
        reverse=True,
    )
    top_score, top_med = scored[0]
    if top_score < FUZZY_UNCERTAIN_THRESHOLD:
        return MedicineMatchResult(status="not_found", score=top_score)

    near_top = [
        med
        for score, med in scored
        if score >= 0.60 and (top_score - score) <= 0.12
    ]
    if len(near_top) > 1:
        return MedicineMatchResult(
            status="ambiguous", candidates=near_top, score=top_score
        )
    if top_score < FUZZY_CONFIDENT_THRESHOLD:
        return MedicineMatchResult(
            status="uncertain", candidates=[top_med], score=top_score
        )
    return MedicineMatchResult(
        status="matched", match=top_med, candidates=[top_med], score=top_score
    )


def _format_name_choice_list(names: list[str], language: str | None) -> str:
    if not names:
        return ""
    if len(names) == 1:
        return names[0]
    conj = " or " if is_english(language) else " নাকি "
    if len(names) == 2:
        return f"{names[0]}{conj}{names[1]}"
    return f"{', '.join(names[:-1])}{conj}{names[-1]}"


def format_medicine_ref_question(
    ref: str,
    result: MedicineMatchResult,
    active_medicines: list[dict[str, Any]],
    language: str | None = "bn",
) -> str:
    """Build a friendly plain-text clarifying question for ambiguous, uncertain, or unknown medicine_ref."""
    en = is_english(language)
    if result.status in ("ambiguous", "uncertain") and result.candidates:
        names = [str(m.get("name") or "") for m in result.candidates if m.get("name")]
        choices = _format_name_choice_list(names, language)
        if en:
            return f"Did you mean {choices}?"
        return f"আপনি কি {choices} বোঝাতে চেয়েছেন?"

    active_names = [str(m.get("name") or "") for m in active_medicines if m.get("name")]
    if active_names:
        names_text = ", ".join(active_names)
        if en:
            return (
                f"I could not find an active medicine matching '{ref}'. "
                f"Your active medicines are: {names_text}. Which one did you mean?"
            )
        return (
            f"'{ref}' নামে কোনো সক্রিয় ওষুধ খুঁজে পাইনি। "
            f"আপনার সক্রিয় ওষুধগুলো হলো: {names_text}। আপনি কোনটির কথা বলছেন?"
        )

    if en:
        return (
            f"I could not find '{ref}' because you do not have any active medicines recorded yet. "
            "Would you like to add a medicine?"
        )
    return (
        f"আপনার কোনো সক্রিয় ওষুধ সংরক্ষিত না থাকায় '{ref}' খুঁজে পাওয়া যায়নি। "
        "আপনি কি নতুন একটি ওষুধ যোগ করতে চান?"
    )


def _dose_status_label(status: str, language: str | None) -> str:
    en = is_english(language)
    norm = (status or "pending").strip().lower()
    if en:
        return {
            "taken": "taken",
            "missed": "missed",
            "pending": "pending",
            "skipped": "skipped",
        }.get(norm, norm)
    return {
        "taken": "নেওয়া হয়েছে",
        "missed": "বাদ পড়েছে",
        "pending": "বাকি আছে",
        "skipped": "এড়ানো হয়েছে",
    }.get(norm, norm)


def format_today_doses(
    today_data: dict[str, Any],
    language: str | None = "bn",
) -> str:
    """Format today's dose schedule and status in plain text (no markdown)."""
    en = is_english(language)
    doses = list(today_data.get("doses") or [])
    if not doses:
        if en:
            return "You have no medicine doses scheduled for today."
        return "আজকের জন্য আপনার কোনো ওষুধের ডোজ নির্ধারিত নেই।"

    lines: list[str] = []
    for d in doses:
        med_name = str(d.get("medicine_name") or "")
        sched = format_time_12h(str(d.get("scheduled_time") or ""), language=language)
        status_label = _dose_status_label(str(d.get("status") or "pending"), language)
        if en:
            lines.append(f"{med_name} at {sched} ({status_label})")
        else:
            lines.append(f"{med_name} — {sched} ({status_label})")

    summary = today_data.get("summary") or {}
    taken = int(summary.get("taken", 0) or 0)
    total = int(summary.get("total", len(doses)) or len(doses))
    pending = int(summary.get("pending", 0) or 0)
    missed = int(summary.get("missed", 0) or 0)

    if en:
        header = (
            f"Today's doses ({taken}/{total} taken, {pending} pending, {missed} missed):"
        )
    else:
        header = (
            f"আজকের ডোজ ({localize_digits(str(taken), 'bn')}/{localize_digits(str(total), 'bn')} নেওয়া হয়েছে, "
            f"{localize_digits(str(pending), 'bn')}টি বাকি, {localize_digits(str(missed), 'bn')}টি বাদ পড়েছে):"
        )
    return header + "\n" + "\n".join(lines)


def format_next_pending_dose(
    today_data: dict[str, Any],
    language: str | None = "bn",
    now: datetime | None = None,
) -> str:
    """Format the next upcoming/pending dose for today in plain text."""
    en = is_english(language)
    doses = list(today_data.get("doses") or [])
    pending_doses = [d for d in doses if d.get("status") == "pending"]
    if not pending_doses:
        if en:
            return "You have no pending medicine doses remaining for today."
        return "আজকের জন্য আর কোনো বাকি থাকা ওষুধের ডোজ নেই।"

    sorted_pending = sorted(pending_doses, key=lambda d: str(d.get("scheduled_time") or ""))
    chosen = sorted_pending[0]
    if now is not None:
        now_hhmm = now.strftime("%H:%M")
        upcoming = [d for d in sorted_pending if str(d.get("scheduled_time") or "") >= now_hhmm]
        if upcoming:
            chosen = upcoming[0]

    med_name = str(chosen.get("medicine_name") or "")
    sched = format_time_12h(str(chosen.get("scheduled_time") or ""), language=language)
    if en:
        return f"Your next pending dose is {med_name} at {sched}."
    return f"আপনার পরবর্তী বাকি ডোজ হলো {med_name}, সময় {sched}।"


def format_medicine_status(
    medicine_name: str,
    doses_for_medicine: list[dict[str, Any]],
    language: str | None = "bn",
) -> str:
    """Format today's dose status for a specific named medicine in plain text."""
    en = is_english(language)
    if not doses_for_medicine:
        if en:
            return f"No doses are scheduled today for {medicine_name}."
        return f"আজ {medicine_name}-এর কোনো ডোজ নির্ধারিত নেই।"

    parts: list[str] = []
    for d in doses_for_medicine:
        sched = format_time_12h(str(d.get("scheduled_time") or ""), language=language)
        status_label = _dose_status_label(str(d.get("status") or "pending"), language)
        parts.append(f"{sched} ({status_label})")

    joined = ", ".join(parts)
    if en:
        return f"Today's doses for {medicine_name}: {joined}."
    return f"আজ {medicine_name}-এর ডোজ: {joined}।"


def format_active_medicines(
    medicines: list[dict[str, Any]],
    language: str | None = "bn",
    active_only: bool = True,
) -> str:
    """Format the patient's active (or all) medicines list in plain text."""
    en = is_english(language)
    if not medicines:
        if en:
            return (
                "You do not have any active medicines recorded."
                if active_only
                else "You do not have any medicines recorded."
            )
        return (
            "আপনার কোনো সক্রিয় ওষুধ সংরক্ষিত নেই।"
            if active_only
            else "আপনার কোনো ওষুধ সংরক্ষিত নেই।"
        )

    lines: list[str] = []
    for med in medicines:
        name = str(med.get("name") or "")
        dose = str(med.get("dose") or "").strip()
        dose_display = dose if dose else ("Not specified" if en else "উল্লেখ করা হয়নি")
        times = [str(t) for t in (med.get("times") or [])]
        times_display = (
            format_times_display(times, None, language)
            if times
            else ("Not specified" if en else "উল্লেখ করা হয়নি")
        )
        instructions = str(med.get("instructions") or "").strip()
        inactive_tag = ""
        if not med.get("is_active", True):
            inactive_tag = " [inactive]" if en else " [নিষ্ক্রিয়]"
        line = f"{name} ({dose_display}) - {times_display}{inactive_tag}"
        if instructions:
            line += f", {instructions}"
        lines.append(line)

    header = (
        "Your active medicines:"
        if active_only and en
        else "Your medicines:"
        if en
        else "আপনার সক্রিয় ওষুধসমূহ:"
        if active_only
        else "আপনার ওষুধসমূহ:"
    )
    return header + "\n" + "\n".join(lines)


def format_latest_readings(
    readings_data: dict[str, Any],
    reading_type: str | None = None,
    language: str | None = "bn",
) -> str:
    """Format recent sugar/BP readings in plain text with 12-hour AM/PM times."""
    en = is_english(language)
    readings = list(readings_data.get("readings") or [])
    if not readings:
        if reading_type == "sugar":
            return (
                "No recent blood sugar readings found."
                if en
                else "সাম্প্রতিক কোনো সুগারের রিডিং পাওয়া যায়নি।"
            )
        if reading_type == "bp":
            return (
                "No recent blood pressure readings found."
                if en
                else "সাম্প্রতিক কোনো রক্তচাপের রিডিং পাওয়া যায়নি।"
            )
        return (
            "No recent health readings found."
            if en
            else "সাম্প্রতিক কোনো স্বাস্থ্য রিডিং পাওয়া যায়নি।"
        )

    lines: list[str] = []
    for r in readings[:5]:
        rtype = str(r.get("type") or "").strip().lower()
        when = format_datetime_12h(r.get("measured_at"), language=language)
        if rtype == "sugar":
            val = localize_digits(str(r.get("value")), language)
            unit = str(r.get("unit") or "")
            ctx = str(r.get("context") or "").strip()
            ctx_part = f" ({ctx})" if ctx else ""
            if en:
                lines.append(f"Sugar: {val} {unit}{ctx_part} at {when}")
            else:
                lines.append(f"সুগার: {val} {unit}{ctx_part} ({when})")
        else:
            sys_v = localize_digits(str(r.get("systolic")), language)
            dia_v = localize_digits(str(r.get("diastolic")), language)
            if en:
                lines.append(f"Blood pressure: {sys_v}/{dia_v} mmHg at {when}")
            else:
                lines.append(f"রক্তচাপ: {sys_v}/{dia_v} mmHg ({when})")

    header = "Your recent readings:" if en else "আপনার সাম্প্রতিক রিডিংসমূহ:"
    return header + "\n" + "\n".join(lines)
