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
from app.agents.llm.base import LLMProvider, LLMResponse, TokenUsage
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
    assert fake_llm.calls[0]["response_mime_type"] == "application/json"
    assert fake_llm.calls[0]["response_schema"] == TRIAGE_RESPONSE_SCHEMA
    assert body["severity"] == "yellow"
    assert body["reason_code"] == "persistent_fever"
    assert body["suggest_doctor"] is True
    assert body["show_emergency_actions"] is False
    assert body["assistant_message"]["severity"] == "yellow"


# 9. test_invalid_json_falls_back
def test_invalid_json_falls_back(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Invalid JSON retries ONCE as plain text and uses rule severity only."""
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
    assert fake_llm.calls[0]["response_mime_type"] == "application/json"
    assert fake_llm.calls[1]["response_mime_type"] is None
    assert fake_llm.calls[1]["response_schema"] is None
    assert body["severity"] == "green"
    assert body["reason_code"] == "rule_fallback_invalid_json"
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
