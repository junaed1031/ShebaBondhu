from dataclasses import dataclass
import json
from pathlib import Path
from typing import Any, Callable, Literal

from app.agents.medicine_reads import expand_medicine_aliases, is_english
from app.agents.safety_rules import normalize_text
from app.core.config import get_settings

INTERACTIONS_FILE_PATH = Path(__file__).resolve().parent / "interactions.json"

INTERACTION_DISCLAIMER_EN = (
    "This list is small and not complete. No warning does not mean it is safe. "
    "Please ask your doctor or pharmacist."
)
INTERACTION_DISCLAIMER_BN = (
    "এই তালিকাটি ছোট এবং সম্পূর্ণ নয়। কোনো সতর্কতা না থাকার মানে এটি নিরাপদ নয়। "
    "অনুগ্রহ করে আপনার ডাক্তার বা ফার্মাসিস্টের সাথে পরামর্শ করুন।"
)

InteractionEntriesProvider = Callable[[], list[dict[str, Any]]]
_interaction_entries_provider: InteractionEntriesProvider | None = None

_VALID_SEVERITIES = ("info", "caution", "avoid")


def set_interaction_entries_provider(
    provider: InteractionEntriesProvider | None,
) -> None:
    """Configure or clear the drug-interaction entries provider (for tests or custom sources)."""
    global _interaction_entries_provider
    _interaction_entries_provider = provider


def get_interaction_entries_provider() -> InteractionEntriesProvider | None:
    """Return the active interaction entries provider override, if any."""
    return _interaction_entries_provider


def load_interaction_entries(path: Path | None = None) -> list[dict[str, Any]]:
    """Load interaction entries from interactions.json."""
    target = path or INTERACTIONS_FILE_PATH
    if not target.exists():
        return []
    with target.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError("interactions.json must contain a JSON object")
    entries = data.get("entries")
    if not isinstance(entries, list):
        return []
    return [e for e in entries if isinstance(e, dict)]


def get_interaction_entries() -> list[dict[str, Any]]:
    """Return interaction entries from override provider or interactions.json."""
    if _interaction_entries_provider is not None:
        return list(_interaction_entries_provider() or [])
    return load_interaction_entries()


@dataclass(frozen=True)
class InteractionMatch:
    """Matched drug interaction between an asked medicine and an active medicine."""

    asked_name: str
    active_medicine_name: str
    drug_a: str
    drug_b: str
    severity: Literal["info", "caution", "avoid"]
    note_bn: str
    note_en: str
    source: str
    verified: bool


def _entry_drug_names(entry: dict[str, Any]) -> tuple[set[str], set[str], str, str] | None:
    """Extract normalized name/alias sets and canonical drug names from an interaction entry."""
    if isinstance(entry.get("drugs"), (list, tuple)) and len(entry["drugs"]) >= 2:
        raw_a = str(entry["drugs"][0] or "").strip()
        raw_b = str(entry["drugs"][1] or "").strip()
    elif entry.get("drug_a") and entry.get("drug_b"):
        raw_a = str(entry["drug_a"] or "").strip()
        raw_b = str(entry["drug_b"] or "").strip()
    else:
        return None

    norm_a = normalize_text(raw_a)
    norm_b = normalize_text(raw_b)
    if not norm_a or not norm_b:
        return None

    a_names: set[str] = {norm_a} | expand_medicine_aliases(norm_a)
    b_names: set[str] = {norm_b} | expand_medicine_aliases(norm_b)

    for key in ("aliases_a", "drug_a_aliases"):
        for alias in entry.get(key) or []:
            norm = normalize_text(str(alias))
            if norm:
                a_names.add(norm)
                a_names |= expand_medicine_aliases(norm)

    for key in ("aliases_b", "drug_b_aliases"):
        for alias in entry.get(key) or []:
            norm = normalize_text(str(alias))
            if norm:
                b_names.add(norm)
                b_names |= expand_medicine_aliases(norm)

    a_names.discard("")
    b_names.discard("")
    if not a_names or not b_names:
        return None
    return a_names, b_names, raw_a, raw_b


def _name_matches_group(med_name_norm: str, group: set[str]) -> bool:
    """Check whether a normalized medicine name (or any of its aliases/tokens) matches a drug group."""
    if not med_name_norm:
        return False
    candidates = {med_name_norm} | expand_medicine_aliases(med_name_norm)
    tokens: set[str] = set()
    for cand_name in candidates:
        tokens.update(tok for tok in cand_name.split() if tok)

    for item in group:
        if item in candidates or item in tokens:
            return True
    return False


def _normalize_severity(raw: Any) -> Literal["info", "caution", "avoid"]:
    val = str(raw or "caution").strip().lower()
    if val in _VALID_SEVERITIES:
        return val  # type: ignore[return-value]
    return "caution"


def _is_entry_allowed(entry: dict[str, Any], *, allow_unverified_in_dev: bool) -> bool:
    if not isinstance(entry, dict):
        return False
    if entry.get("verified") is True:
        return True
    if not allow_unverified_in_dev:
        return False
    env = get_settings().APP_ENV.strip().lower()
    return env == "development"


def find_interactions(
    medicine_name: str,
    active_medicines: list[dict[str, Any]],
    *,
    entries: list[dict[str, Any]] | None = None,
    allow_unverified_in_dev: bool = False,
) -> tuple[list[InteractionMatch], bool]:
    """
    Shared verified-only interaction engine.
    Returns (matches, medicine_known_in_eligible_entries).
    In non-development APP_ENV (e.g. production), unverified entries are ALWAYS ignored.
    """
    asked_clean = (medicine_name or "").strip()
    asked_norm = normalize_text(asked_clean)
    if not asked_norm:
        return [], False

    source_entries = entries if entries is not None else get_interaction_entries()
    matches: list[InteractionMatch] = []
    seen_keys: set[tuple[str, str, str]] = set()
    medicine_known = False

    for entry in source_entries:
        if not _is_entry_allowed(entry, allow_unverified_in_dev=allow_unverified_in_dev):
            continue
        parsed = _entry_drug_names(entry)
        if parsed is None:
            continue
        group_a, group_b, raw_a, raw_b = parsed

        asked_in_a = _name_matches_group(asked_norm, group_a)
        asked_in_b = _name_matches_group(asked_norm, group_b)
        if not asked_in_a and not asked_in_b:
            continue

        medicine_known = True
        is_verified = entry.get("verified") is True
        sev = _normalize_severity(entry.get("severity"))
        note_bn = str(entry.get("note_bn") or "").strip()
        note_en = str(entry.get("note_en") or "").strip()
        src = str(entry.get("source") or "").strip()

        for med in active_medicines:
            med_name = str(med.get("name") or "").strip()
            med_norm = normalize_text(med_name)
            if not med_norm:
                continue
            matched = (asked_in_a and _name_matches_group(med_norm, group_b)) or (
                asked_in_b and _name_matches_group(med_norm, group_a)
            )
            if not matched:
                continue

            pair_key = tuple(sorted((normalize_text(raw_a), normalize_text(raw_b))))
            dedup_key = (med_norm, pair_key[0], pair_key[1])
            if dedup_key in seen_keys:
                continue
            seen_keys.add(dedup_key)

            matches.append(
                InteractionMatch(
                    asked_name=asked_clean,
                    active_medicine_name=med_name,
                    drug_a=raw_a,
                    drug_b=raw_b,
                    severity=sev,
                    note_bn=note_bn,
                    note_en=note_en,
                    source=src,
                    verified=is_verified,
                )
            )

    return matches, medicine_known


def interaction_disclaimer(language: str | None = "bn") -> str:
    """Return the fixed mandatory interaction disclaimer in Bangla or English."""
    return INTERACTION_DISCLAIMER_EN if is_english(language) else INTERACTION_DISCLAIMER_BN


def _severity_label(severity: str, en: bool) -> str:
    if en:
        return {"info": "Info", "caution": "Caution", "avoid": "Avoid"}.get(
            severity, "Caution"
        )
    return {"info": "তথ্য", "caution": "সতর্কতা", "avoid": "এড়িয়ে চলুন"}.get(
        severity, "সতর্কতা"
    )


def _match_note_text(match: InteractionMatch, language: str | None) -> str:
    en = is_english(language)
    if en:
        return (
            match.note_en
            or match.note_bn
            or (
                f"Please confirm with your doctor or pharmacist before taking "
                f"{match.asked_name} together with {match.active_medicine_name}."
            )
        )
    return (
        match.note_bn
        or match.note_en
        or (
            f"{match.asked_name} এবং {match.active_medicine_name} একসাথে খাওয়ার আগে "
            f"ডাক্তার বা ফার্মাসিস্টের পরামর্শ নিন।"
        )
    )


def format_interaction_answer(
    medicine_name: str | None,
    active_medicines: list[dict[str, Any]],
    *,
    language: str | None = "bn",
    entries: list[dict[str, Any]] | None = None,
    allow_unverified_in_dev: bool = False,
) -> str:
    """
    Format a deterministic plain-text drug interaction answer.
    Always appends the fixed safety disclaimer and never claims a combination is safe.
    """
    en = is_english(language)
    disclaimer = interaction_disclaimer(language)
    med_clean = (medicine_name or "").strip()

    if not med_clean:
        body = (
            "Please tell me the name of the medicine you want to check against your active medicines."
            if en
            else "আপনার চলমান ওষুধগুলোর সাথে কোন ওষুধটি মিলিয়ে দেখতে চান, অনুগ্রহ করে ওষুধটির নাম বলুন।"
        )
        return f"{body}\n\n{disclaimer}"

    if not active_medicines:
        body = (
            f"You do not have any active medicines recorded yet to check with {med_clean}."
            if en
            else f"{med_clean}-এর সাথে মিলিয়ে দেখার জন্য আপনার কোনো সক্রিয় ওষুধ সংরক্ষিত নেই।"
        )
        return f"{body}\n\n{disclaimer}"

    matches, medicine_known = find_interactions(
        med_clean,
        active_medicines,
        entries=entries,
        allow_unverified_in_dev=allow_unverified_in_dev,
    )

    if matches:
        lines: list[str] = []
        for m in matches:
            prefix = "[UNVERIFIED] " if not m.verified else ""
            sev_lbl = _severity_label(m.severity, en)
            note = _match_note_text(m, language)
            lines.append(
                f"{prefix}{m.asked_name} + {m.active_medicine_name} ({sev_lbl}): {note}"
            )
        header = (
            f"Interaction notes found for {med_clean} with your active medicines:"
            if en
            else f"আপনার সক্রিয় ওষুধগুলোর সাথে {med_clean}-এর জন্য নিম্নলিখিত মিথস্ক্রিয়া তথ্য পাওয়া গেছে:"
        )
        body = header + "\n" + "\n".join(lines)
        return f"{body}\n\n{disclaimer}"

    if not medicine_known:
        body = (
            f"I do not have verified interaction data for '{med_clean}' in our medicine interaction list."
            if en
            else f"আমাদের তালিকায় '{med_clean}' ওষুধটির জন্য কোনো যাচাইকৃত মিথস্ক্রিয়া তথ্য নেই।"
        )
        return f"{body}\n\n{disclaimer}"

    body = (
        f"No verified interaction entry was found between {med_clean} and your current active medicines."
        if en
        else f"আপনার বর্তমান সক্রিয় ওষুধগুলোর সাথে {med_clean}-এর কোনো যাচাইকৃত মিথস্ক্রিয়া তথ্য পাওয়া যায়নি।"
    )
    return f"{body}\n\n{disclaimer}"


def check_interactions_for_card(
    new_name: str,
    active_medicines: list[dict[str, Any]],
    language: str | None = "bn",
    *,
    allow_unverified_in_dev: bool = False,
) -> list[str]:
    """
    Build concise interaction warning strings for add_medicine confirmation cards
    using the exact same interaction engine as check_interactions.
    """
    en = is_english(language)
    matches, _ = find_interactions(
        new_name,
        active_medicines,
        allow_unverified_in_dev=allow_unverified_in_dev,
    )
    warnings: list[str] = []
    seen: set[str] = set()
    for m in matches:
        prefix = "[UNVERIFIED] " if not m.verified else ""
        note = (m.note_en if en else m.note_bn) or (m.note_bn if en else m.note_en)
        if note:
            msg = (
                f"{prefix}Interaction check ({m.asked_name} + {m.active_medicine_name}): {note}"
                if en
                else f"{prefix}ওষুধের মিথস্ক্রিয়া সতর্কতা ({m.asked_name} + {m.active_medicine_name}): {note}"
            )
        else:
            msg = (
                f"{prefix}Interaction check: please confirm with your doctor or pharmacist before "
                f"taking {m.asked_name} together with {m.active_medicine_name}."
                if en
                else f"{prefix}ওষুধের মিথস্ক্রিয়া সতর্কতা: {m.asked_name} এবং {m.active_medicine_name} "
                f"একসাথে খাওয়ার আগে অনুগ্রহ করে ডাক্তার বা ফার্মাসিস্টের পরামর্শ নিন।"
            )
        if msg not in seen:
            seen.add(msg)
            warnings.append(msg)
    return warnings
