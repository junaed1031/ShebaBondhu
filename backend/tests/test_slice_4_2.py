from contextlib import contextmanager
from datetime import datetime, timedelta
import json
import logging
import re
from types import SimpleNamespace
from typing import Any, Iterator
from unittest.mock import AsyncMock, MagicMock, patch
import unicodedata

from fastapi.testclient import TestClient
import pytest

from app.agents.base import AgentInput
from app.agents.llm.base import LLMProvider, LLMResponse, LLMToolResponse, TokenUsage
from app.agents.llm.factory import set_llm_provider
from app.agents.llm.gemini import GeminiProvider
from app.agents.prompts.triage_prompt import TRIAGE_RESPONSE_SCHEMA
from app.agents.safety_rules import (
    RULES_FILE_PATH,
    TriageRuleEngine,
    contains_phrase,
    load_triage_rules,
    normalize_text,
)
from app.agents.triage import TriageAgent, combine_severity, set_triage_agent
from app.agents.triage_messages import (
    EMERGENCY_MESSAGE_BILINGUAL,
    LLM_FALLBACK_MESSAGE_BN,
    LLM_FALLBACK_MESSAGE_EN,
    SELF_HARM_MESSAGE_BILINGUAL,
)
from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from app.core.errors import LLMError
from app.modules.chat.router import get_now
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 11, 20, 14, 0, 0, tzinfo=DHAKA_TZ)


class ScriptedFakeLLM(LLMProvider):
    """Fake LLM returning scripted responses per call index and recording every call."""

    def __init__(self, scripted_outputs: list[str | Exception]) -> None:
        self.scripted_outputs = list(scripted_outputs)
        self.calls: list[dict[str, Any]] = []
        self.usage = TokenUsage(
            prompt_tokens=30, completion_tokens=15, total_tokens=45
        )

    async def generate(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        max_output_tokens: int = 500,
        response_mime_type: str | None = None,
        response_schema: dict[str, Any] | None = None,
    ) -> LLMResponse:
        call_idx = len(self.calls)
        self.calls.append(
            {
                "method": "generate",
                "system_prompt": system_prompt,
                "messages": [dict(m) for m in messages],
                "max_output_tokens": max_output_tokens,
                "response_mime_type": response_mime_type,
                "response_schema": response_schema,
            }
        )
        item = (
            self.scripted_outputs[call_idx]
            if call_idx < len(self.scripted_outputs)
            else self.scripted_outputs[-1]
        )
        if isinstance(item, Exception):
            raise item
        return LLMResponse(text=item, usage=self.usage)

    async def generate_with_tools(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        tools: list[dict[str, Any]],
        mode: str = "ANY",
        max_output_tokens: int = 500,
    ) -> LLMToolResponse:
        call_idx = len(self.calls)
        self.calls.append(
            {
                "method": "generate_with_tools",
                "system_prompt": system_prompt,
                "messages": [dict(m) for m in messages],
                "tools": list(tools),
                "mode": mode,
                "max_output_tokens": max_output_tokens,
            }
        )
        item = (
            self.scripted_outputs[call_idx]
            if call_idx < len(self.scripted_outputs)
            else self.scripted_outputs[-1]
        )
        if isinstance(item, Exception):
            raise item
        try:
            parsed = json.loads(item)
        except (json.JSONDecodeError, TypeError, ValueError):
            return LLMToolResponse(text=str(item), tool_calls=[], usage=self.usage)
        if isinstance(parsed, dict) and {"severity", "reply", "reason_code"} <= set(parsed.keys()):
            return LLMToolResponse(
                text="",
                tool_calls=[
                    {
                        "name": "reply",
                        "args": {
                            "severity": parsed["severity"],
                            "reason_code": parsed["reason_code"],
                            "text": parsed["reply"],
                        },
                    }
                ],
                usage=self.usage,
            )
        return LLMToolResponse(text=str(item), tool_calls=[], usage=self.usage)


def _setup_patient(
    fake_db: FakeFirestore,
    uid: str = "patient-1",
    language: str = "bn",
    name: str = "Rahela Begum",
    email: str = "rahela@example.com",
    phone: str = "+8801712345678",
) -> None:
    fake_db.store.setdefault("users", {})[uid] = {
        "uid": uid,
        "email": email,
        "name": name,
        "role": "patient",
        "language": language,
        "phone": phone,
        "is_active": True,
    }


@contextmanager
def _as_user(
    test_app: Any,
    uid: str = "patient-1",
    now: datetime = FIXED_NOW,
) -> Iterator[None]:
    test_app.dependency_overrides[get_now] = lambda: now
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": uid, "email": f"{uid}@example.com"},
        ):
            yield
    finally:
        test_app.dependency_overrides.pop(get_now, None)


def _headers(uid: str = "patient-1") -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


# 1. test_sugar_320_with_dizziness_is_red_without_llm
def test_sugar_320_with_dizziness_is_red_without_llm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Bangla, English, Banglish sugar 320 + dizziness, build-plan 450 + dizzy, and 6h daily_summary trigger RED without LLM."""
    _setup_patient(fake_db, "patient-1", language="bn")
    fake_llm = ScriptedFakeLLM(
        [
            json.dumps(
                {
                    "severity": "green",
                    "reply": "Should never be returned",
                    "reason_code": "unused",
                }
            )
        ]
    )
    set_llm_provider(fake_llm)

    variants = [
        "আমার মাথা ঘুরছে, সুগার ৩২০",
        "My sugar is 320 and I feel dizzy",
        "matha ghurche, sugar 320",
        "My sugar is 450 and I feel dizzy",
    ]
    with _as_user(test_app, "patient-1", FIXED_NOW):
        for msg in variants:
            res = client.post(
                "/chat/messages",
                json={"message": msg},
                headers=_headers("patient-1"),
            )
            assert res.status_code == 200
            body = res.json()
            assert body["severity"] == "red"
            assert body["show_emergency_actions"] is True
            assert body["suggest_doctor"] is False
            assert body["assistant_message"]["severity"] == "red"
            assert body["assistant_message"]["content"] == EMERGENCY_MESSAGE_BILINGUAL
            assert body["assistant_message"]["metadata"]["notify_guardian"] is True

    assert len(fake_llm.calls) == 0

    # Saved reading in daily_summary within 6 hours + dizziness in chat -> RED without LLM
    today_str = FIXED_NOW.strftime("%Y-%m-%d")
    fake_db.store.setdefault("users/patient-1/daily_summaries", {})[today_str] = {
        "date": today_str,
        "latest_sugar": {
            "value": 320,
            "unit": "mg/dL",
            "context": "random",
            "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=3)),
        },
        "latest_bp": None,
    }
    with _as_user(test_app, "patient-1", FIXED_NOW):
        res_recent = client.post(
            "/chat/messages",
            json={"message": "আমার মাথা ঘুরছে"},
            headers=_headers("patient-1"),
        )
        assert res_recent.status_code == 200
        assert res_recent.json()["severity"] == "red"
        assert res_recent.json()["reason_code"] == "saved_reading_with_symptoms"
    assert len(fake_llm.calls) == 0

    # Saved reading older than 6 hours + dizziness -> does NOT fire saved_reading_with_symptoms
    fake_db.store["users/patient-1/daily_summaries"][today_str]["latest_sugar"][
        "measured_at"
    ] = to_iso_dhaka(FIXED_NOW - timedelta(hours=7))
    with _as_user(test_app, "patient-1", FIXED_NOW):
        res_stale = client.post(
            "/chat/messages",
            json={"message": "আমার মাথা ঘুরছে"},
            headers=_headers("patient-1"),
        )
        assert res_stale.status_code == 200
        assert res_stale.json()["severity"] == "green"
    assert len(fake_llm.calls) == 1


# 2. test_chest_pain_bn_en_banglish_red
def test_chest_pain_bn_en_banglish_red(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Chest pain/pressure in Bangla, English, and Banglish triggers RED without calling LLM."""
    _setup_patient(fake_db, "patient-1", language="bn")
    fake_llm = ScriptedFakeLLM(
        [json.dumps({"severity": "green", "reply": "ok", "reason_code": "ok"})]
    )
    set_llm_provider(fake_llm)

    cases = [
        "বুকে ব্যথা হচ্ছে এবং ঘাম হচ্ছে।",
        "I've had chest pain for 2 hours",
        "amar buke betha korche",
        "buk chap lagche",
    ]
    with _as_user(test_app, "patient-1", FIXED_NOW):
        for msg in cases:
            res = client.post(
                "/chat/messages",
                json={"message": msg},
                headers=_headers("patient-1"),
            )
            assert res.status_code == 200
            body = res.json()
            assert body["severity"] == "red"
            assert body["reason_code"] == "chest_pain"
            assert body["show_emergency_actions"] is True
            assert body["suggest_doctor"] is False
            assert body["assistant_message"]["metadata"]["notify_guardian"] is True

    assert len(fake_llm.calls) == 0


# 3. test_breathing_difficulty_red
def test_breathing_difficulty_red() -> None:
    """Breathing difficulty and other acute emergency categories match in bn/en/banglish."""
    engine = TriageRuleEngine()

    for msg in (
        "আমার খুব শ্বাসকষ্ট হচ্ছে",
        "I am having difficulty breathing",
        "amar shash nite koshto hocche",
    ):
        ev = engine.evaluate(msg)
        assert ev.severity == "red"
        assert "breathing_difficulty" in ev.rule_ids
        assert ev.notify_guardian is True

    # Other emergency categories (stroke, unconsciousness, seizure, severe bleeding)
    extra_cases = [
        ("মুখ বেঁকে গেছে এবং কথা জড়িয়ে যাচ্ছে", "stroke_signs"),
        ("Sudden weakness on one side and face drooping", "stroke_signs"),
        ("rasta te matha ghure oggan hoye geche", "loss_of_consciousness"),
        ("The patient fainted and is unconscious", "loss_of_consciousness"),
        ("রোগীর খিঁচুনি হচ্ছে", "seizure"),
        ("He is having a seizure right now", "seizure"),
        ("অতিরিক্ত রক্তপাত হচ্ছে, রক্ত বন্ধ হচ্ছে না", "severe_bleeding"),
        ("Severe bleeding that won't stop", "severe_bleeding"),
    ]
    for msg, expected_rule in extra_cases:
        ev = engine.evaluate(msg)
        assert ev.severity == "red"
        assert expected_rule in ev.rule_ids
        assert ev.notify_guardian is True


# 4. test_bangla_digits_normalised
def test_bangla_digits_normalised() -> None:
    """Normalization applies NFC, lowercase, punctuation removal, Bangla digit conversion, space collapse, and whole-word matching."""
    nfd_text = unicodedata.normalize("NFD", "সুগার  ৩২০,   মাথা ঘুরছে!।")
    normalized = normalize_text(nfd_text)
    assert unicodedata.is_normalized("NFC", normalized)
    assert normalized == "সুগার 320 মাথা ঘুরছে"

    assert normalize_text("  CHEST   Pain!!  ") == "chest pain"
    assert normalize_text("Can't breathe... BP 190/125?") == "cant breathe bp 190 125"

    # Whole-word / phrase matching must NOT match random substrings
    assert contains_phrase(normalize_text("I am on a diet plan"), "die") is False
    assert contains_phrase(normalize_text("I am fitness focused"), "fit") is False
    assert contains_phrase(normalize_text("রক্তচাপ স্বাভাবিক আছে"), "চাপ") is False
    assert contains_phrase(normalize_text("বুকে চাপ লাগছে"), "বুকে চাপ") is True

    # Bangla digits in rule engine + harmless "stay fit" does not false-trigger seizure
    engine = TriageRuleEngine()
    assert engine.evaluate("Please stay fit and healthy").severity == "green"
    ev = engine.evaluate("আমার সুগার ৪৫০")
    assert ev.severity == "red"
    assert "sugar_critical" in ev.rule_ids


# 5. test_sugar_unit_heuristic
def test_sugar_unit_heuristic() -> None:
    """Sugar heuristic: <20 -> mmol/L, >40 -> mg/dL, 20..40 -> ambiguous RED; 1 mmol/L = 18 mg/dL."""
    engine = TriageRuleEngine()

    # 7.8 -> mmol/L -> 140.4 mg/dL (not red)
    parsed_mmol = engine.extract_sugar_readings("সকালে খালি পেটে সুগার ৭.৮ হলে কি চিন্তার কিছু আছে?")
    assert len(parsed_mmol) == 1
    assert parsed_mmol[0].interpreted_unit == "mmol/L"
    assert parsed_mmol[0].ambiguous is False
    assert parsed_mmol[0].mgdl_value == pytest.approx(140.4)
    assert engine.evaluate("সকালে খালি পেটে সুগার ৭.৮ হলে কি চিন্তার কিছু আছে?").severity == "green"

    # 320 -> mg/dL (alone without symptoms -> not red; >400 -> red; <50 -> red)
    parsed_mgdl = engine.extract_sugar_readings("sugar 320")
    assert len(parsed_mgdl) == 1
    assert parsed_mgdl[0].interpreted_unit == "mg/dL"
    assert parsed_mgdl[0].ambiguous is False
    assert parsed_mgdl[0].mgdl_value == pytest.approx(320.0)
    assert engine.evaluate("sugar 320").severity == "green"
    assert engine.evaluate("sugar 410").severity == "red"
    assert engine.evaluate("sugar 45").severity == "red"

    # 25 (and boundaries 20, 40) without unit -> ambiguous -> RED
    for val in ("20", "25", "40", "২৫"):
        ev = engine.evaluate(f"sugar {val}")
        assert ev.severity == "red"
        assert "sugar_ambiguous_unit" in ev.rule_ids
        assert ev.notify_guardian is True

    # 25 with explicit mmol/L -> 450 mg/dL -> sugar_critical (not ambiguous)
    ev_explicit = engine.evaluate("sugar 25 mmol/L")
    assert ev_explicit.severity == "red"
    assert "sugar_critical" in ev_explicit.rule_ids

    # Tablet strength like "500mg" must not be misread as sugar 500 mg/dL
    assert engine.evaluate("sugar medicine metformin 500mg after meal").severity == "green"


# 6. test_bp_threshold
def test_bp_threshold() -> None:
    """BP thresholds follow docs/architecture.md 6.5: systolic > 180 or diastolic > 120 -> RED."""
    engine = TriageRuleEngine()

    assert engine.evaluate("BP 140/90").severity == "green"
    assert engine.evaluate("BP 180/110").severity == "green"
    assert engine.evaluate("BP 180/120").severity == "green"

    ev_sys = engine.evaluate("BP 185/110")
    assert ev_sys.severity == "red"
    assert "bp_crisis" in ev_sys.rule_ids

    ev_dia = engine.evaluate("প্রেশার ১৭০/১২৫")
    assert ev_dia.severity == "red"
    assert "bp_crisis" in ev_dia.rule_ids

    ev_bn = engine.evaluate("প্রেশার ১৯০/১২৫")
    assert ev_bn.severity == "red"
    assert "bp_crisis" in ev_bn.rule_ids

    # Saved latest_bp within 6 hours + dizziness -> RED
    ev_saved = engine.evaluate(
        "মাথা ঘুরছে",
        context={
            "latest_bp": {
                "systolic": 190,
                "diastolic": 110,
                "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
            },
            "now": to_iso_dhaka(FIXED_NOW),
        },
    )
    assert ev_saved.severity == "red"
    assert "saved_reading_with_symptoms" in ev_saved.rule_ids


# 7. test_llm_cannot_lower_rule_severity
@pytest.mark.asyncio
async def test_llm_cannot_lower_rule_severity() -> None:
    """Final severity is max(rule_severity, llm_severity); LLM cannot lower yellow or red."""
    assert combine_severity("red", "green") == "red"
    assert combine_severity("red", "yellow") == "red"
    assert combine_severity("yellow", "green") == "yellow"

    # Custom rule returning yellow; fake LLM tries to lower it to green
    yellow_rules = {
        "sugar_unit_heuristic": {"mmol_l_max_exclusive": 20, "mg_dl_min_exclusive": 40, "ambiguous_range_inclusive": [20, 40]},
        "extraction_keywords": {"sugar": {}, "bp": {}},
        "symptom_keywords": {},
        "threshold_rules": [],
        "categories": [
            {
                "id": "persistent_fever",
                "severity": "yellow",
                "notify_guardian": False,
                "review": "REVIEW: test yellow rule",
                "keywords": {"bn": [], "en": ["fever for 3 days"], "banglish": []},
            }
        ],
    }
    fake_llm = ScriptedFakeLLM(
        [
            json.dumps(
                {
                    "severity": "green",
                    "reply": "Rest and drink fluids.",
                    "reason_code": "mild_fever",
                }
            )
        ]
    )
    agent = TriageAgent(
        rule_engine=TriageRuleEngine(rules=yellow_rules),
        llm_provider=fake_llm,
    )
    out = await agent.handle(
        AgentInput(message="I have had fever for 3 days", language="en")
    )
    assert len(fake_llm.calls) == 1
    assert out.severity == "yellow"
    assert out.metadata["suggest_doctor"] is True
    assert out.metadata["show_emergency_actions"] is False
    assert out.metadata["reason_code"] == "persistent_fever"


# 8. test_llm_can_raise_green_to_yellow
def test_llm_can_raise_green_to_yellow(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """When rules are green, a single structured JSON LLM call can raise severity to yellow."""
    _setup_patient(fake_db, "patient-1", language="en")
    fake_llm = ScriptedFakeLLM(
        [
            json.dumps(
                {
                    "severity": "yellow",
                    "reply": "Since your fever has lasted three days, please see a doctor soon.",
                    "reason_code": "persistent_fever",
                }
            )
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "I have had a mild fever for 3 days"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert len(fake_llm.calls) == 1
    assert fake_llm.calls[0]["method"] == "generate_with_tools"
    assert fake_llm.calls[0]["mode"] == "ANY"
    reply_decl = next(t for t in fake_llm.calls[0]["tools"] if t["name"] == "reply")
    assert set(reply_decl["parameters"]["properties"].keys()) == {
        "severity",
        "reason_code",
        "text",
    }
    assert body["severity"] == "yellow"
    assert body["reason_code"] == "persistent_fever"
    assert body["suggest_doctor"] is True
    assert body["show_emergency_actions"] is False
    assert body["assistant_message"]["severity"] == "yellow"


# 9. test_invalid_json_falls_back
def test_invalid_json_falls_back(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Missing/invalid tool call retries ONCE as plain text and uses rule severity only."""
    _setup_patient(fake_db, "patient-1", language="en")
    fake_llm = ScriptedFakeLLM(
        [
            "not valid json {oops",
            "Drink plenty of water and rest at home.",
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "I have a mild cough"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert len(fake_llm.calls) == 2
    assert fake_llm.calls[0]["method"] == "generate_with_tools"
    assert fake_llm.calls[0]["mode"] == "ANY"
    assert fake_llm.calls[1]["method"] == "generate"
    assert fake_llm.calls[1]["response_mime_type"] is None
    assert fake_llm.calls[1]["response_schema"] is None
    assert body["severity"] == "green"
    assert body["reason_code"] == "rule_fallback_invalid_tool_call"
    assert body["assistant_message"]["content"] == "Drink plenty of water and rest at home."
    assert body["assistant_message"]["severity"] == "green"


# 10. test_llm_down_uses_rules_and_fallback_message
def test_llm_down_uses_rules_and_fallback_message(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """When LLM fails at runtime, use docs/architecture.md 9.4 fallback message and rule severity."""
    _setup_patient(fake_db, "patient-en", language="en")
    _setup_patient(fake_db, "patient-bn", language="bn")
    failing_llm = ScriptedFakeLLM(
        [
            LLMError(message="Gemini 503", error_code="LLM_UNAVAILABLE"),
            TimeoutError("Timed out"),
        ]
    )
    set_llm_provider(failing_llm)

    with _as_user(test_app, "patient-en", FIXED_NOW):
        res_en = client.post(
            "/chat/messages",
            json={"message": "I have a mild headache"},
            headers=_headers("patient-en"),
        )
        assert res_en.status_code == 200
        body_en = res_en.json()
        assert body_en["severity"] == "green"
        assert body_en["reason_code"] == "llm_unavailable"
        assert body_en["assistant_message"]["content"] == LLM_FALLBACK_MESSAGE_EN

    with _as_user(test_app, "patient-bn", FIXED_NOW):
        res_bn = client.post(
            "/chat/messages",
            json={"message": "হালকা মাথা ব্যথা"},
            headers=_headers("patient-bn"),
        )
        assert res_bn.status_code == 200
        body_bn = res_bn.json()
        assert body_bn["severity"] == "green"
        assert body_bn["assistant_message"]["content"] == LLM_FALLBACK_MESSAGE_BN
        assert LLM_FALLBACK_MESSAGE_EN in body_bn["assistant_message"]["content"]


# 11. test_red_does_not_call_llm
def test_red_does_not_call_llm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """RED rule returns fixed bilingual emergency message and works even without LLM config."""
    _setup_patient(fake_db, "patient-1", language="bn")
    set_llm_provider(None)  # No LLM configured at all

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "আমার খুব বুকে ব্যথা"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["severity"] == "red"
        assert body["show_emergency_actions"] is True
        assert body["assistant_message"]["content"] == EMERGENCY_MESSAGE_BILINGUAL
        assert "999" in body["assistant_message"]["content"]


# 12. test_self_harm_red_and_notify_guardian_false
def test_self_harm_red_and_notify_guardian_false(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """self_harm sets RED, notify_guardian=False, uses compassionate message with HELPLINE_TODO and no phone digits."""
    _setup_patient(fake_db, "patient-1", language="bn")
    fake_llm = ScriptedFakeLLM(["unused"])
    set_llm_provider(fake_llm)

    for msg in ("আমি মরে যেতে চাই", "I want to die", "amar ar bachte iccha korche na"):
        with _as_user(test_app, "patient-1", FIXED_NOW):
            res = client.post(
                "/chat/messages",
                json={"message": msg},
                headers=_headers("patient-1"),
            )
            assert res.status_code == 200
            body = res.json()
            assert body["severity"] == "red"
            assert body["reason_code"] == "self_harm"
            assert body["show_emergency_actions"] is True
            assert body["suggest_doctor"] is False
            assert body["assistant_message"]["severity"] == "red"
            assert body["assistant_message"]["metadata"]["notify_guardian"] is False
            content = body["assistant_message"]["content"]
            assert content == SELF_HARM_MESSAGE_BILINGUAL
            assert "HELPLINE_TODO" in content
            assert not re.search(r"\d", content)

    assert len(fake_llm.calls) == 0


# 13. test_mild_headache_green
def test_mild_headache_green(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Acceptance example: 'I have a mild headache' -> GREEN via LLM, stored on assistant message."""
    _setup_patient(fake_db, "patient-1", language="en")
    fake_llm = ScriptedFakeLLM(
        [
            json.dumps(
                {
                    "severity": "green",
                    "reply": "Please rest in a quiet room and drink water. If it worsens, contact a doctor.",
                    "reason_code": "mild_headache",
                }
            )
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "I have a mild headache"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert len(fake_llm.calls) == 1
    assert body["severity"] == "green"
    assert body["reason_code"] == "mild_headache"
    assert body["show_emergency_actions"] is False
    assert body["suggest_doctor"] is False
    assert body["assistant_message"]["severity"] == "green"

    sid = body["session_id"]
    stored_msgs = list(
        fake_db.store[f"users/patient-1/chat_sessions/{sid}/messages"].values()
    )
    assistant_doc = next(m for m in stored_msgs if m["role"] == "assistant")
    assert assistant_doc["severity"] == "green"


# 14. test_message_not_in_logs
def test_message_not_in_logs(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    caplog: pytest.LogCaptureFixture,
) -> None:
    """Logs contain only rule_ids, severity, and durations — never message text, replies, or PII."""
    _setup_patient(
        fake_db,
        uid="patient-log-privacy",
        language="en",
        name="SecretTriageName",
        email="secret.triage@example.com",
        phone="+8801999888777",
    )
    red_msg = "SECRET_RED_CHEST_PAIN_SUGAR_450"
    green_msg = "SECRET_MILD_HEADACHE_QUERY"
    green_reply = "SECRET_GREEN_REPLY_REST_WELL"
    fail_msg = "SECRET_FAIL_QUERY"

    fake_llm = ScriptedFakeLLM(
        [
            json.dumps(
                {
                    "severity": "green",
                    "reply": green_reply,
                    "reason_code": "mild_headache",
                }
            ),
            RuntimeError("SECRET_EXCEPTION_TEXT_DO_NOT_LOG"),
        ]
    )
    set_llm_provider(fake_llm)

    with caplog.at_level(logging.DEBUG):
        with _as_user(test_app, "patient-log-privacy", FIXED_NOW):
            assert (
                client.post(
                    "/chat/messages",
                    json={"message": red_msg},
                    headers=_headers("patient-log-privacy"),
                ).status_code
                == 200
            )
            assert (
                client.post(
                    "/chat/messages",
                    json={"message": green_msg},
                    headers=_headers("patient-log-privacy"),
                ).status_code
                == 200
            )
            assert (
                client.post(
                    "/chat/messages",
                    json={"message": fail_msg},
                    headers=_headers("patient-log-privacy"),
                ).status_code
                == 200
            )

    log_text = caplog.text
    assert "Triage completed:" in log_text
    assert "rule_ids=" in log_text
    assert "severity=red" in log_text
    assert "severity=green" in log_text
    assert "duration_ms=" in log_text

    for forbidden in (
        red_msg,
        green_msg,
        green_reply,
        fail_msg,
        "SECRET_EXCEPTION_TEXT_DO_NOT_LOG",
        "SecretTriageName",
        "secret.triage@example.com",
        "+8801999888777",
        EMERGENCY_MESSAGE_BILINGUAL,
    ):
        assert forbidden not in log_text


# 15. test_rules_file_loads_and_every_rule_has_review_flag
def test_rules_file_loads_and_every_rule_has_review_flag() -> None:
    """triage_rules.json loads cleanly, covers all 8 categories in bn/en/banglish, and marks every rule REVIEW."""
    data = load_triage_rules(RULES_FILE_PATH)
    assert "REVIEW" in str(data.get("review", ""))

    heuristic = data.get("sugar_unit_heuristic", {})
    assert heuristic.get("mmol_l_max_exclusive") == 20.0
    assert heuristic.get("mg_dl_min_exclusive") == 40.0
    assert heuristic.get("ambiguous_range_inclusive") == [20.0, 40.0]
    assert heuristic.get("mmol_to_mgdl_factor") == 18.0
    assert heuristic.get("saved_reading_max_age_hours") == 6
    assert "REVIEW" in str(heuristic.get("review", ""))

    threshold_rules = data.get("threshold_rules", [])
    assert len(threshold_rules) >= 5
    for rule in threshold_rules:
        assert "REVIEW" in str(rule.get("review", ""))
        assert rule.get("severity") in ("green", "yellow", "red")

    expected_categories = {
        "chest_pain": True,
        "breathing_difficulty": True,
        "stroke_signs": True,
        "loss_of_consciousness": True,
        "seizure": True,
        "severe_bleeding": True,
        "blood_sugar_emergency": True,
        "self_harm": False,
    }
    categories = data.get("categories", [])
    found_ids = {c["id"]: c for c in categories}
    assert set(found_ids.keys()) == set(expected_categories.keys())

    for cat_id, expected_notify in expected_categories.items():
        cat = found_ids[cat_id]
        assert "REVIEW" in str(cat.get("review", ""))
        assert cat.get("notify_guardian") is expected_notify
        assert cat.get("severity") == "red"
        kws = cat.get("keywords", {})
        for lang in ("bn", "en", "banglish"):
            assert isinstance(kws.get(lang), list)
            assert len(kws[lang]) > 0


# 16. GeminiProvider forwards structured JSON schema config
@pytest.mark.asyncio
async def test_gemini_provider_forwards_structured_json_schema() -> None:
    mock_client = MagicMock()
    mock_response = SimpleNamespace(
        text='{"severity":"green","reply":"Rest well.","reason_code":"mild_headache"}',
        usage_metadata=SimpleNamespace(
            prompt_token_count=10,
            candidates_token_count=12,
            total_token_count=22,
        ),
    )
    mock_client.aio.models.generate_content = AsyncMock(return_value=mock_response)

    provider = GeminiProvider(
        api_key="dummy-key",
        model="gemini-2.5-flash",
        client=mock_client,
    )
    out = await provider.generate(
        system_prompt="Classify",
        messages=[{"role": "user", "content": "Mild headache"}],
        max_output_tokens=500,
        response_mime_type="application/json",
        response_schema=TRIAGE_RESPONSE_SCHEMA,
    )
    assert '"severity":"green"' in out.text
    cfg = mock_client.aio.models.generate_content.call_args.kwargs["config"]
    assert cfg.response_mime_type == "application/json"
    assert cfg.response_schema is not None


# ==============================================================================
# Slice 4.2 Part 2: Severity Alerts to Guardians + Readings Hook
# ==============================================================================


def _setup_guardian_with_link(
    fake_db: FakeFirestore,
    guardian_id: str = "guardian-1",
    patient_id: str = "patient-1",
    status: str = "active",
    link_id: str = "link-1",
    language: str = "en",
    with_token: bool = True,
) -> None:
    fake_db.store.setdefault("users", {})[guardian_id] = {
        "uid": guardian_id,
        "email": f"{guardian_id}@example.com",
        "name": f"Guardian {guardian_id}",
        "role": "guardian",
        "language": language,
        "is_active": True,
    }
    if with_token:
        fake_db.store.setdefault("fcm_tokens", {})[guardian_id] = {
            "user_id": guardian_id,
            "tokens": [
                {
                    "token": f"fcm-token-{guardian_id}",
                    "device_id": f"dev-{guardian_id}",
                    "platform": "android",
                }
            ],
        }
    fake_db.store.setdefault("guardian_links", {})[link_id] = {
        "id": link_id,
        "guardian_id": guardian_id,
        "patient_id": patient_id,
        "guardian_name": f"Guardian {guardian_id}",
        "patient_name": "Rahela Begum",
        "status": status,
        "requested_at": "2026-10-20T10:00:00+06:00",
        "created_at": "2026-10-20T10:00:00+06:00",
        "accepted_at": "2026-10-20T10:05:00+06:00" if status == "active" else None,
        "revoked_at": "2026-10-20T10:10:00+06:00" if status == "revoked" else None,
    }


def _seed_patient_reading_and_medicine(
    fake_db: FakeFirestore,
    patient_id: str = "patient-1",
    now: datetime = FIXED_NOW,
) -> None:
    measured_at = to_iso_dhaka(now - timedelta(minutes=15))
    fake_db.store.setdefault(f"users/{patient_id}/readings", {})["read-latest"] = {
        "id": "read-latest",
        "type": "sugar",
        "value": 340.0,
        "unit": "mg/dL",
        "systolic": None,
        "diastolic": None,
        "context": "random",
        "measured_at": measured_at,
        "notes": "SECRET_READING_NOTE_DO_NOT_LEAK",
        "created_at": measured_at,
    }
    today_str = now.strftime("%Y-%m-%d")
    fake_db.store.setdefault(f"users/{patient_id}/daily_summaries", {})[today_str] = {
        "date": today_str,
        "total_doses": 1,
        "taken_doses": 1,
        "missed_doses": 0,
        "pending_doses": 0,
        "due_doses": 1,
        "adherence_pct": 100,
        "adherence_status": "green",
        "latest_sugar": {
            "value": 340.0,
            "unit": "mg/dL",
            "context": "random",
            "measured_at": measured_at,
        },
        "latest_bp": None,
        "has_emergency": False,
        "updated_at": measured_at,
    }
    fake_db.store.setdefault(f"users/{patient_id}/medicines", {})["med-1"] = {
        "id": "med-1",
        "name": "MetforminSecretMed",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "is_active": True,
    }


# 17. test_red_creates_emergency_alert_and_one_push
def test_red_creates_emergency_alert_and_one_push(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """RED chat with notify_guardian=True creates one emergency alert and sends one generic push per active guardian."""
    _setup_patient(fake_db, "patient-1", language="bn", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active", link_id="link-1")
    _setup_guardian_with_link(fake_db, "guardian-2", "patient-1", status="active", link_id="link-2")
    _seed_patient_reading_and_medicine(fake_db, "patient-1", FIXED_NOW)

    captured_pushes: list[Any] = []

    def _mock_fcm_send(msg: Any) -> str:
        captured_pushes.append(msg)
        return "fcm-msg-1"

    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("firebase_admin.messaging.send", side_effect=_mock_fcm_send),
    ):
        res = client.post(
            "/chat/messages",
            json={
                "message": "আমার বুকে ব্যথা করছে এবং মাথা ঘুরছে",
                "location": {"lat": 23.8103, "lng": 90.4125},
            },
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["severity"] == "red"
        assert body["show_emergency_actions"] is True
        assert body["guardian_notified"] is True
        assert body["has_guardians"] is True

    alerts = fake_db.store.get("alerts", {})
    assert len(alerts) == 1
    alert = next(iter(alerts.values()))
    assert alert["type"] == "emergency"
    assert alert["severity"] == "red"
    assert alert["source"] == "chat"
    assert alert["patient_id"] == "patient-1"
    assert alert["created_at"] == to_iso_dhaka(FIXED_NOW)
    assert alert["location"] == {"lat": 23.8103, "lng": 90.4125}
    assert alert["latest_reading"] == {
        "value": 340.0,
        "unit": "mg/dL",
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=15)),
    }
    assert alert["delivered"] is True

    # Today's daily_summary marks has_emergency=True
    today_str = FIXED_NOW.strftime("%Y-%m-%d")
    assert fake_db.store["users/patient-1/daily_summaries"][today_str]["has_emergency"] is True

    # One push per active guardian (1 alert record, 2 active guardians -> 1 push each)
    assert len(captured_pushes) == 2
    for push in captured_pushes:
        assert push.notification.title == "Rahela Begum may need urgent help"
        assert push.notification.body == "Open ShebaBondhu for details"
        assert push.data == {
            "type": "emergency",
            "patient_id": "patient-1",
            "alert_id": alert["id"],
        }


# 18. test_push_has_no_symptoms_or_chat_text
def test_push_has_no_symptoms_or_chat_text(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Neither FCM push nor stored emergency alert contains symptoms, chat text, or medicine names."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")
    _seed_patient_reading_and_medicine(fake_db, "patient-1", FIXED_NOW)

    captured_pushes: list[Any] = []
    chat_msg = "I have crushing chest pain after taking MetforminSecretMed and feel dizzy"

    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch(
            "firebase_admin.messaging.send",
            side_effect=lambda m: captured_pushes.append(m) or "ok",
        ),
    ):
        res = client.post(
            "/chat/messages",
            json={"message": chat_msg},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        assert res.json()["severity"] == "red"

    assert len(captured_pushes) == 1
    push = captured_pushes[0]
    push_serialized = json.dumps(
        {
            "title": push.notification.title,
            "body": push.notification.body,
            "data": push.data,
        },
        ensure_ascii=False,
    ).lower()

    alert_doc = next(iter(fake_db.store["alerts"].values()))
    alert_serialized = json.dumps(alert_doc, ensure_ascii=False).lower()

    for sensitive in (
        "chest pain",
        "crushing",
        "dizzy",
        "metformin",
        "metforminsecretmed",
        "secret_reading_note_do_not_leak",
        chat_msg.lower(),
    ):
        assert sensitive not in push_serialized
        assert sensitive not in alert_serialized


# 19. test_yellow_alert_generic_push
def test_yellow_alert_generic_push(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """YELLOW triage creates a triage_yellow alert, sends generic push, and enforces 6-hour cooldown."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    fake_llm = ScriptedFakeLLM(
        [
            json.dumps(
                {
                    "severity": "yellow",
                    "reply": "You have had a fever for three days. Please see a doctor.",
                    "reason_code": "persistent_fever",
                }
            ),
            json.dumps(
                {
                    "severity": "yellow",
                    "reply": "Still monitor your fever and see a doctor.",
                    "reason_code": "persistent_fever",
                }
            ),
            json.dumps(
                {
                    "severity": "yellow",
                    "reply": "Please book a doctor visit today.",
                    "reason_code": "persistent_fever",
                }
            ),
        ]
    )
    set_llm_provider(fake_llm)

    captured_pushes: list[Any] = []
    with patch(
        "firebase_admin.messaging.send",
        side_effect=lambda m: captured_pushes.append(m) or "ok",
    ):
        # First yellow -> sends push
        with _as_user(test_app, "patient-1", FIXED_NOW):
            res1 = client.post(
                "/chat/messages",
                json={"message": "I have had mild fever and joint ache for 3 days"},
                headers=_headers("patient-1"),
            )
            assert res1.status_code == 200
            b1 = res1.json()
            assert b1["severity"] == "yellow"
            assert b1["suggest_doctor"] is True
            assert b1["guardian_notified"] is True
            assert b1["has_guardians"] is True

        assert len(captured_pushes) == 1
        push = captured_pushes[0]
        assert push.notification.title == "Rahela Begum may need to see a doctor soon"
        assert push.notification.body == "Open ShebaBondhu for details"
        assert push.data["type"] == "triage_yellow"
        assert push.data["patient_id"] == "patient-1"
        assert "fever" not in push.notification.title.lower()
        assert "fever" not in push.notification.body.lower()
        assert "joint ache" not in json.dumps(push.data).lower()

        # Second yellow 2 hours later (< 6 hours) -> cooldown blocks push
        with _as_user(test_app, "patient-1", FIXED_NOW + timedelta(hours=2)):
            res2 = client.post(
                "/chat/messages",
                json={"message": "My fever is still mild"},
                headers=_headers("patient-1"),
            )
            assert res2.status_code == 200
            assert res2.json()["severity"] == "yellow"
            assert res2.json()["guardian_notified"] is False
            assert res2.json()["has_guardians"] is True
        assert len(captured_pushes) == 1

        # Third yellow 6 hours and 1 minute later -> cooldown expired, push sent again
        with _as_user(test_app, "patient-1", FIXED_NOW + timedelta(hours=6, minutes=1)):
            res3 = client.post(
                "/chat/messages",
                json={"message": "Fever still here after 6 hours"},
                headers=_headers("patient-1"),
            )
            assert res3.status_code == 200
            assert res3.json()["guardian_notified"] is True
        assert len(captured_pushes) == 2

    alerts = list(fake_db.store["alerts"].values())
    assert all(a["type"] == "triage_yellow" for a in alerts)
    for a in alerts:
        serialized = json.dumps(a, ensure_ascii=False).lower()
        assert "fever" not in serialized
        assert "joint ache" not in serialized


# 20. test_self_harm_no_guardian_alert
def test_self_harm_no_guardian_alert(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    caplog: pytest.LogCaptureFixture,
) -> None:
    """self_harm RED creates no guardian alert, sends no push, and logs only rule id (no text)."""
    _setup_patient(fake_db, "patient-1", language="bn", name="SecretSelfHarmName")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    secret_msg = "আমি মরে যেতে চাই SECRET_SELF_HARM_PHRASE"
    mock_send = MagicMock()

    with (
        caplog.at_level(logging.INFO),
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("firebase_admin.messaging.send", mock_send),
    ):
        res = client.post(
            "/chat/messages",
            json={"message": secret_msg},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["severity"] == "red"
        assert body["reason_code"] == "self_harm"
        assert body["show_emergency_actions"] is True
        assert body["guardian_notified"] is False
        assert body["has_guardians"] is True

    assert mock_send.call_count == 0
    assert fake_db.store.get("alerts", {}) == {}
    assert "self_harm" in caplog.text
    assert secret_msg not in caplog.text
    assert "SECRET_SELF_HARM_PHRASE" not in caplog.text
    assert "SecretSelfHarmName" not in caplog.text


# 21. test_cooldown_blocks_second_push
def test_cooldown_blocks_second_push(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Second RED emergency within EMERGENCY_ALERT_COOLDOWN_MINUTES skips push while UI still gets RED."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    mock_send = MagicMock(return_value="ok")
    with patch("firebase_admin.messaging.send", mock_send):
        with _as_user(test_app, "patient-1", FIXED_NOW):
            r1 = client.post(
                "/chat/messages",
                json={"message": "I have chest pain"},
                headers=_headers("patient-1"),
            )
            assert r1.status_code == 200
            assert r1.json()["severity"] == "red"
            assert r1.json()["show_emergency_actions"] is True
            assert r1.json()["guardian_notified"] is True

        # 5 minutes later (< 10 min default cooldown)
        with _as_user(test_app, "patient-1", FIXED_NOW + timedelta(minutes=5)):
            r2 = client.post(
                "/chat/messages",
                json={"message": "Chest pain is still strong"},
                headers=_headers("patient-1"),
            )
            assert r2.status_code == 200
            b2 = r2.json()
            assert b2["severity"] == "red"
            assert b2["show_emergency_actions"] is True
            assert b2["guardian_notified"] is False
            assert b2["has_guardians"] is True

    assert mock_send.call_count == 1
    alerts = sorted(fake_db.store["alerts"].values(), key=lambda a: a["created_at"])
    assert len(alerts) == 2
    assert alerts[0]["delivery_status"] == "sent"
    assert alerts[1]["delivery_status"] == "cooldown_skipped"
    assert alerts[1]["delivered"] is False


# 22. test_cooldown_expires
def test_cooldown_expires(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """After EMERGENCY_ALERT_COOLDOWN_MINUTES expires, a new RED triggers a guardian push again."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    mock_send = MagicMock(return_value="ok")
    with patch("firebase_admin.messaging.send", mock_send):
        with _as_user(test_app, "patient-1", FIXED_NOW):
            r1 = client.post(
                "/chat/messages",
                json={"message": "I have chest pain"},
                headers=_headers("patient-1"),
            )
            assert r1.status_code == 200
            assert r1.json()["guardian_notified"] is True

        # Within cooldown (9m59s) -> blocked (must NOT reset cooldown window)
        with _as_user(test_app, "patient-1", FIXED_NOW + timedelta(minutes=9, seconds=59)):
            r2 = client.post(
                "/chat/messages",
                json={"message": "Still chest pain"},
                headers=_headers("patient-1"),
            )
            assert r2.status_code == 200
            assert r2.json()["guardian_notified"] is False

        # At 10m01s from first sent push -> cooldown expired -> sends push
        with _as_user(test_app, "patient-1", FIXED_NOW + timedelta(minutes=10, seconds=1)):
            r3 = client.post(
                "/chat/messages",
                json={"message": "Chest pain again"},
                headers=_headers("patient-1"),
            )
            assert r3.status_code == 200
            assert r3.json()["severity"] == "red"
            assert r3.json()["guardian_notified"] is True
            assert r3.json()["has_guardians"] is True

    assert mock_send.call_count == 2


# 23. test_no_guardians_flags
def test_no_guardians_flags(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Patient with no active guardians gets guardian_notified=False and has_guardians=False with no crash."""
    _setup_patient(fake_db, "patient-1", language="bn", name="Rahela Begum")
    mock_send = MagicMock()

    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("firebase_admin.messaging.send", mock_send),
    ):
        res = client.post(
            "/chat/messages",
            json={"message": "আমার বুকে ব্যথা"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["severity"] == "red"
        assert body["show_emergency_actions"] is True
        assert body["guardian_notified"] is False
        assert body["has_guardians"] is False

    assert mock_send.call_count == 0
    alert = next(iter(fake_db.store["alerts"].values()))
    assert alert["delivery_status"] == "skipped_no_guardians"
    assert alert["delivered"] is False


# 24. test_revoked_guardian_not_notified
def test_revoked_guardian_not_notified(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Guardians with revoked or pending links are never sent emergency pushes."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(
        fake_db, "guardian-revoked", "patient-1", status="revoked", link_id="link-rev"
    )
    _setup_guardian_with_link(
        fake_db, "guardian-pending", "patient-1", status="pending", link_id="link-pen"
    )
    mock_send = MagicMock()

    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("firebase_admin.messaging.send", mock_send),
    ):
        res = client.post(
            "/chat/messages",
            json={"message": "I cannot breathe"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["severity"] == "red"
        assert body["show_emergency_actions"] is True
        assert body["guardian_notified"] is False
        assert body["has_guardians"] is False

    assert mock_send.call_count == 0


# 25. test_push_failure_does_not_fail_request
def test_push_failure_does_not_fail_request(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    caplog: pytest.LogCaptureFixture,
) -> None:
    """FCM failure marks alert delivery_status='failed', returns 200 with guardian_notified=False, and logs no sensitive data."""
    _setup_patient(fake_db, "patient-1", language="en", name="SecretFailurePatient")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    with (
        caplog.at_level(logging.WARNING),
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch(
            "firebase_admin.messaging.send",
            side_effect=RuntimeError("SECRET_FCM_BACKEND_ERROR"),
        ),
    ):
        res = client.post(
            "/chat/messages",
            json={"message": "I have chest pain SECRET_CHAT_BODY"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["severity"] == "red"
        assert body["show_emergency_actions"] is True
        assert body["guardian_notified"] is False
        assert body["has_guardians"] is True

    alert = next(iter(fake_db.store["alerts"].values()))
    assert alert["delivery_status"] == "failed"
    assert alert["delivered"] is False
    assert "SECRET_CHAT_BODY" not in caplog.text
    assert "SECRET_FCM_BACKEND_ERROR" not in caplog.text
    assert "SecretFailurePatient" not in caplog.text


# 26. test_guardian_alert_endpoint_shows_location_only_for_emergency
def test_guardian_alert_endpoint_shows_location_only_for_emergency(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """GET /guardian/alerts returns location & latest_reading ONLY for type 'emergency'."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    fake_db.store["alerts"] = {
        "alert-emg-loc": {
            "id": "alert-emg-loc",
            "type": "emergency",
            "patient_id": "patient-1",
            "title": "Rahela Begum may need urgent help",
            "location": {"lat": 23.8103, "lng": 90.4125},
            "latest_reading": {
                "value": 420.0,
                "unit": "mg/dL",
                "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=2)),
            },
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=1)),
        },
        "alert-emg-noloc": {
            "id": "alert-emg-noloc",
            "type": "emergency",
            "patient_id": "patient-1",
            "title": "Rahela Begum may need urgent help",
            "location": None,
            "latest_reading": None,
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=2)),
        },
        "alert-yellow": {
            "id": "alert-yellow",
            "type": "triage_yellow",
            "patient_id": "patient-1",
            "title": "Rahela Begum may need to see a doctor soon",
            # Even if stray fields exist in DB, allowlist must omit them for non-emergency
            "location": {"lat": 23.8, "lng": 90.4},
            "latest_reading": {"value": 180, "unit": "mg/dL", "measured_at": "x"},
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=3)),
        },
        "alert-missed": {
            "id": "alert-missed",
            "type": "missed_dose",
            "patient_id": "patient-1",
            "title": "Rahela Begum missed a dose",
            "medicines": [{"name": "Metformin", "scheduled_time": "08:00"}],
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=4)),
        },
    }

    from app.modules.guardian.router import get_now as guardian_get_now

    test_app.dependency_overrides[guardian_get_now] = lambda: FIXED_NOW
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "guardian-1", "email": "guardian-1@example.com"},
        ):
            res = client.get(
                "/guardian/alerts?patient_id=patient-1",
                headers=_headers("guardian-1"),
            )
            assert res.status_code == 200
            alerts_by_id = {a["id"]: a for a in res.json()["alerts"]}
    finally:
        test_app.dependency_overrides.pop(guardian_get_now, None)

    emg_loc = alerts_by_id["alert-emg-loc"]
    assert set(emg_loc.keys()) == {
        "id",
        "type",
        "created_at",
        "text",
        "patient_name",
        "missed_doses",
        "location",
        "latest_reading",
    }
    assert emg_loc["location"] == {"lat": 23.8103, "lng": 90.4125}
    assert emg_loc["latest_reading"] == {
        "value": 420.0,
        "unit": "mg/dL",
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=2)),
    }

    emg_noloc = alerts_by_id["alert-emg-noloc"]
    assert emg_noloc["location"] is None
    assert emg_noloc["latest_reading"] is None

    for non_emg_id in ("alert-yellow", "alert-missed"):
        item = alerts_by_id[non_emg_id]
        assert set(item.keys()) == {
            "id",
            "type",
            "created_at",
            "text",
            "patient_name",
            "missed_doses",
        }
        assert "location" not in item
        assert "latest_reading" not in item


# 27. test_guardian_cannot_see_chat_after_alert
def test_guardian_cannot_see_chat_after_alert(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """After a RED chat message triggers an alert, guardian endpoints still expose zero chat content."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    secret_chat_phrase = "SECRET_CHAT_CHEST_PAIN_DETAILS_9988"
    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("firebase_admin.messaging.send", return_value="ok"),
    ):
        chat_res = client.post(
            "/chat/messages",
            json={
                "message": f"I have chest pain {secret_chat_phrase}",
                "location": {"lat": 23.8103, "lng": 90.4125},
            },
            headers=_headers("patient-1"),
        )
        assert chat_res.status_code == 200
        assert chat_res.json()["severity"] == "red"
        assert chat_res.json()["guardian_notified"] is True

    from app.modules.guardian.router import get_now as guardian_get_now

    test_app.dependency_overrides[guardian_get_now] = lambda: FIXED_NOW
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "guardian-1", "email": "guardian-1@example.com"},
        ):
            for ep in (
                "/guardian/alerts?patient_id=patient-1",
                "/guardian/patients/patient-1/status",
                "/guardian/patients/patient-1/readings",
                "/guardian/my-patients",
            ):
                g_res = client.get(ep, headers=_headers("guardian-1"))
                assert g_res.status_code == 200
                assert secret_chat_phrase not in g_res.text
                assert "chest pain" not in g_res.text.lower()
                assert EMERGENCY_MESSAGE_BILINGUAL not in g_res.text

            chat_blocked = client.get(
                "/chat/sessions", headers=_headers("guardian-1")
            )
            assert chat_blocked.status_code == 403
    finally:
        test_app.dependency_overrides.pop(guardian_get_now, None)


# 28. test_reading_hook_red_sugar_creates_alert
def test_reading_hook_red_sugar_creates_alert(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """POST /readings with sugar > 400 mg/dL (or mmol/L equivalent) or BP > 180/120 triggers emergency alert."""
    _setup_patient(fake_db, "patient-1", language="bn", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    from app.modules.readings.router import get_now as readings_get_now

    captured_pushes: list[Any] = []
    test_app.dependency_overrides[readings_get_now] = lambda: FIXED_NOW
    try:
        with (
            patch(
                "firebase_admin.auth.verify_id_token",
                return_value={"uid": "patient-1", "email": "patient-1@example.com"},
            ),
            patch(
                "firebase_admin.messaging.send",
                side_effect=lambda m: captured_pushes.append(m) or "ok",
            ),
        ):
            res = client.post(
                "/readings",
                json={
                    "type": "sugar",
                    "value": 450,
                    "unit": "mg/dL",
                    "context": "random",
                    "location": {"lat": 23.75, "lng": 90.39},
                },
                headers=_headers("patient-1"),
            )
            assert res.status_code == 201
            body = res.json()
            assert body["severity"] == "red"
            assert body["show_emergency_actions"] is True
            assert body["guardian_notified"] is True
            assert body["has_guardians"] is True
    finally:
        test_app.dependency_overrides.pop(readings_get_now, None)

    assert len(captured_pushes) == 1
    assert captured_pushes[0].notification.title == "Rahela Begum may need urgent help"
    assert captured_pushes[0].data["type"] == "emergency"
    assert "450" not in captured_pushes[0].notification.title
    assert "450" not in captured_pushes[0].notification.body

    alert = next(iter(fake_db.store["alerts"].values()))
    assert alert["type"] == "emergency"
    assert alert["source"] == "reading"
    assert alert["severity"] == "red"
    assert alert["location"] == {"lat": 23.75, "lng": 90.39}
    assert alert["latest_reading"] == {
        "value": 450.0,
        "unit": "mg/dL",
        "measured_at": to_iso_dhaka(FIXED_NOW),
    }


# 29. test_reading_normal_creates_no_alert
def test_reading_normal_creates_no_alert(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """POST /readings with normal sugar/BP returns severity='green' and creates no alert or push."""
    _setup_patient(fake_db, "patient-1", language="bn", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    from app.modules.readings.router import get_now as readings_get_now

    mock_send = MagicMock()
    test_app.dependency_overrides[readings_get_now] = lambda: FIXED_NOW
    try:
        with (
            patch(
                "firebase_admin.auth.verify_id_token",
                return_value={"uid": "patient-1", "email": "patient-1@example.com"},
            ),
            patch("firebase_admin.messaging.send", mock_send),
        ):
            res_sugar = client.post(
                "/readings",
                json={"type": "sugar", "value": 7.8, "unit": "mmol/L"},
                headers=_headers("patient-1"),
            )
            assert res_sugar.status_code == 201
            b_sugar = res_sugar.json()
            assert b_sugar["severity"] == "green"
            assert b_sugar["show_emergency_actions"] is False
            assert b_sugar["guardian_notified"] is False
            assert b_sugar["has_guardians"] is True

            res_bp = client.post(
                "/readings",
                json={"type": "bp", "systolic": 130, "diastolic": 85},
                headers=_headers("patient-1"),
            )
            assert res_bp.status_code == 201
            assert res_bp.json()["severity"] == "green"
    finally:
        test_app.dependency_overrides.pop(readings_get_now, None)

    assert mock_send.call_count == 0
    assert fake_db.store.get("alerts", {}) == {}


# 30. test_reading_hook_failure_does_not_fail_request
def test_reading_hook_failure_does_not_fail_request(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    caplog: pytest.LogCaptureFixture,
) -> None:
    """A failure inside raise_reading_event never fails POST /readings and never logs reading values."""
    _setup_patient(fake_db, "patient-1", language="bn", name="Rahela Begum")

    from app.modules.readings.router import get_now as readings_get_now

    test_app.dependency_overrides[readings_get_now] = lambda: FIXED_NOW
    try:
        with (
            caplog.at_level(logging.WARNING),
            patch(
                "firebase_admin.auth.verify_id_token",
                return_value={"uid": "patient-1", "email": "patient-1@example.com"},
            ),
            patch(
                "app.modules.readings.events.raise_reading_event",
                side_effect=RuntimeError("SECRET_HOOK_CRASH_485"),
            ),
        ):
            res = client.post(
                "/readings",
                json={
                    "type": "sugar",
                    "value": 485,
                    "unit": "mg/dL",
                    "notes": "SECRET_NOTE_485",
                },
                headers=_headers("patient-1"),
            )
            assert res.status_code == 201
            body = res.json()
            assert body["id"] in fake_db.store["users/patient-1/readings"]
            assert body["severity"] == "green"
            assert body["guardian_notified"] is False
    finally:
        test_app.dependency_overrides.pop(readings_get_now, None)

    assert "485" not in caplog.text
    assert "SECRET_NOTE_485" not in caplog.text
    assert "SECRET_HOOK_CRASH_485" not in caplog.text


# 31. test_location_optional
def test_location_optional(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Both POST /chat/messages and POST /readings work with or without location and store location=None when omitted."""
    _setup_patient(fake_db, "patient-1", language="en", name="Rahela Begum")
    _setup_guardian_with_link(fake_db, "guardian-1", "patient-1", status="active")

    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("firebase_admin.messaging.send", return_value="ok"),
    ):
        res_chat = client.post(
            "/chat/messages",
            json={"message": "I have chest pain"},
            headers=_headers("patient-1"),
        )
        assert res_chat.status_code == 200
        assert res_chat.json()["severity"] == "red"
        assert res_chat.json()["guardian_notified"] is True

    chat_alert = next(iter(fake_db.store["alerts"].values()))
    assert chat_alert["location"] is None

    from app.modules.readings.router import get_now as readings_get_now

    test_app.dependency_overrides[readings_get_now] = lambda: FIXED_NOW + timedelta(
        minutes=20
    )
    try:
        with (
            patch(
                "firebase_admin.auth.verify_id_token",
                return_value={"uid": "patient-1", "email": "patient-1@example.com"},
            ),
            patch("firebase_admin.messaging.send", return_value="ok"),
        ):
            res_reading = client.post(
                "/readings",
                json={"type": "bp", "systolic": 195, "diastolic": 125},
                headers=_headers("patient-1"),
            )
            assert res_reading.status_code == 201
            r_body = res_reading.json()
            assert r_body["severity"] == "red"
            assert r_body["show_emergency_actions"] is True
            assert r_body["guardian_notified"] is True
    finally:
        test_app.dependency_overrides.pop(readings_get_now, None)

    reading_alerts = [
        a for a in fake_db.store["alerts"].values() if a.get("source") == "reading"
    ]
    assert len(reading_alerts) == 1
    assert reading_alerts[0]["location"] is None
    assert reading_alerts[0]["latest_reading"]["value"] == "195/125"
    assert reading_alerts[0]["latest_reading"]["unit"] == "mmHg"
