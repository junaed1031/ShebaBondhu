from functools import lru_cache
import json
from pathlib import Path
from typing import Any

SPECIALTIES_PATH = Path(__file__).resolve().parents[2] / "data" / "specialties.json"


@lru_cache(maxsize=1)
def load_specialties() -> tuple[dict[str, Any], ...]:
    """Load curated doctor specialties from backend/app/data/specialties.json."""
    with SPECIALTIES_PATH.open("r", encoding="utf-8") as fh:
        raw = json.load(fh)
    entries = raw.get("specialties") if isinstance(raw, dict) else None
    if not isinstance(entries, list):
        raise ValueError("specialties.json must contain a 'specialties' list")
    return tuple(entry for entry in entries if isinstance(entry, dict) and entry.get("id"))


def get_specialty_map() -> dict[str, dict[str, Any]]:
    """Return a mapping of canonical specialty id -> specialty entry."""
    return {str(entry["id"]): entry for entry in load_specialties()}


def get_valid_specialty_ids() -> frozenset[str]:
    """Return the frozenset of allowed canonical specialty IDs."""
    return frozenset(get_specialty_map().keys())


def is_valid_specialty_id(value: str | None) -> bool:
    """Return True if value (trimmed) matches an allowed canonical specialty id."""
    if not isinstance(value, str):
        return False
    cleaned = value.strip()
    return bool(cleaned) and cleaned in get_valid_specialty_ids()


def resolve_specialty_display(
    specialty_id: str | None,
    specialty_other: str | None = None,
    language: str | None = "en",
) -> tuple[str | None, str | None, str | None]:
    """
    Resolve (display_for_language, en_display, bn_display) for a stored specialty.

    When specialty_id == 'other' and specialty_other is provided, uses specialty_other
    as the display name. Falls back gracefully for legacy non-id values.
    """
    cleaned_id = specialty_id.strip() if isinstance(specialty_id, str) and specialty_id.strip() else None
    if cleaned_id is None:
        return None, None, None

    cleaned_other = (
        specialty_other.strip()
        if isinstance(specialty_other, str) and specialty_other.strip()
        else None
    )
    specialty_map = get_specialty_map()
    is_en = isinstance(language, str) and language.strip().lower() == "en"

    if cleaned_id.lower() == "other":
        entry = specialty_map.get("other", {})
        if cleaned_other:
            return cleaned_other, cleaned_other, cleaned_other
        en_val = str(entry.get("en") or "Other")
        bn_val = str(entry.get("bn") or "অন্যান্য")
        return (en_val if is_en else bn_val), en_val, bn_val

    entry = specialty_map.get(cleaned_id) or specialty_map.get(cleaned_id.lower())
    if entry is not None:
        en_val = str(entry.get("en") or cleaned_id)
        bn_val = str(entry.get("bn") or en_val)
        return (en_val if is_en else bn_val), en_val, bn_val

    return cleaned_id, cleaned_id, cleaned_id


def build_specialty_tool_prompt_lines() -> str:
    """Format canonical specialty IDs and aliases for the search_doctors tool description."""
    lines: list[str] = []
    for entry in load_specialties():
        sid = str(entry.get("id") or "")
        en = str(entry.get("en") or sid)
        bn = str(entry.get("bn") or "")
        aliases = entry.get("aliases") if isinstance(entry.get("aliases"), dict) else {}
        alias_parts: list[str] = []
        for lang_key in ("en", "bn", "banglish"):
            vals = aliases.get(lang_key)
            if isinstance(vals, list):
                alias_parts.extend(str(v) for v in vals if isinstance(v, str) and v.strip())
        deduped_aliases: list[str] = []
        seen: set[str] = set()
        for a in alias_parts:
            low = a.lower()
            if low not in seen:
                seen.add(low)
                deduped_aliases.append(a)
        lines.append(f"- {sid} ({en} / {bn}): {', '.join(deduped_aliases)}")
    return "\n".join(lines)
