import json
from pathlib import Path
from typing import Any, Literal

from app.agents.safety_rules import normalize_text

CONFIRMATION_WORDS_PATH = Path(__file__).resolve().parent / "confirmation_words.json"


def load_confirmation_words(path: Path | None = None) -> dict[str, Any]:
    """Load yes/no confirmation word lists from confirmation_words.json."""
    target = path or CONFIRMATION_WORDS_PATH
    with target.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError("confirmation_words.json must contain a JSON object")
    return data


def _extract_normalized_phrases(section: dict[str, Any] | None) -> frozenset[str]:
    phrases: set[str] = set()
    if not isinstance(section, dict):
        return frozenset()
    for lang_key in ("bn", "en", "banglish"):
        raw_list = section.get(lang_key) or []
        for item in raw_list:
            norm = normalize_text(str(item))
            if norm:
                phrases.add(norm)
    return frozenset(phrases)


class ConfirmationMatcher:
    """Deterministic exact-phrase yes/no matcher for pending action confirmations."""

    def __init__(self, words: dict[str, Any] | None = None) -> None:
        data = words if words is not None else load_confirmation_words()
        self.review: str = str(data.get("review") or "")
        self.yes_phrases: frozenset[str] = _extract_normalized_phrases(data.get("yes"))
        self.no_phrases: frozenset[str] = _extract_normalized_phrases(data.get("no"))

    def match(self, message: str) -> Literal["yes", "no"] | None:
        """
        Return 'yes' or 'no' ONLY when the entire normalized message matches a curated phrase.
        Any longer sentence or unrelated text returns None so it is handled as a new message.
        """
        norm = normalize_text(message)
        if not norm:
            return None
        if norm in self.yes_phrases:
            return "yes"
        if norm in self.no_phrases:
            return "no"
        return None


_confirmation_matcher: ConfirmationMatcher | None = None


def get_confirmation_matcher() -> ConfirmationMatcher:
    """Singleton accessor for ConfirmationMatcher."""
    global _confirmation_matcher
    if _confirmation_matcher is None:
        _confirmation_matcher = ConfirmationMatcher()
    return _confirmation_matcher


def match_confirmation(message: str) -> Literal["yes", "no"] | None:
    """Match a user message against deterministic yes/no confirmation words."""
    return get_confirmation_matcher().match(message)
