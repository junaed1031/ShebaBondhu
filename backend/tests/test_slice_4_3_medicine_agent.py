from contextlib import contextmanager
from datetime import datetime, timedelta
import json
import logging
from pathlib import Path
import re
from typing import Any, Iterator
from unittest.mock import patch

from fastapi.testclient import TestClient
import pytest

from app.agents.interactions import (
    INTERACTIONS_FILE_PATH,
    INTERACTION_DISCLAIMER_BN,
    INTERACTION_DISCLAIMER_EN,
    format_interaction_answer,
    set_interaction_entries_provider,
)
from app.agents.llm.factory import set_llm_provider
from app.agents.llm.fake import FakeLLMProvider
from app.agents.medicine import MEDICINE_INTENTS_PATH, load_medicine_intents
from app.agents.prompts.triage_prompt import get_triage_system_prompt
from app.agents.registry import get_tool_registry
from app.core.config import get_settings
from app.core.datetime_utils import DHAKA_TZ, deterministic_dose_id, to_iso_dhaka
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 12, 6, 10, 0, 0, tzinfo=DHAKA_TZ)
TODAY_STR = FIXED_NOW.strftime("%Y-%m-%d")


def _setup_user(
    fake_db: FakeFirestore,
    uid: str = "patient-1",
    role: str = "patient",
    language: str = "en",
    name: str = "Rahela Begum",
) -> None:
    fake_db.store.setdefault("users", {})[uid] = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "role": role,
        "language": language,
        "phone": "+8801712345678",
        "is_active": True,
    }


def _seed_medicine(
    fake_db: FakeFirestore,
    *,
    uid: str = "patient-1",
    med_id: str = "med-001",
    name: str = "Metformin",
    dose: str = "500mg",
    times: list[str] | None = None,
    instructions: str | None = "After meals",
    is_active: bool = True,
) -> dict[str, Any]:
    times_list = times if times is not None else ["08:00", "20:00"]
    doc = {
        "id": med_id,
        "name": name,
        "dose": dose,
        "frequency": "twice" if len(times_list) == 2 else "once",
        "times": times_list,
        "instructions": instructions,
        "prescribed_by": "self",
        "start_date": TODAY_STR,
        "end_date": None,
        "is_active": is_active,
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=5)),
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(days=5)),
    }
    fake_db.store.setdefault(f"users/{uid}/medicines", {})[med_id] = doc
    return doc


def _seed_dose_log(
    fake_db: FakeFirestore,
    *,
    uid: str = "patient-1",
    med_id: str = "med-001",
    med_name: str = "Metformin",
    time_hhmm: str = "08:00",
    status: str = "pending",
) -> dict[str, Any]:
    dose_id = deterministic_dose_id(TODAY_STR, time_hhmm, med_id)
    h, m = [int(p) for p in time_hhmm.split(":")]
    sched_dt = FIXED_NOW.replace(hour=h, minute=m, second=0, microsecond=0)
    doc = {
        "id": dose_id,
        "medicine_id": med_id,
        "medicine_name": med_name,
        "scheduled_date": TODAY_STR,
        "scheduled_time": time_hhmm,
        "scheduled_at": to_iso_dhaka(sched_dt),
        "status": status,
        "taken_at": to_iso_dhaka(sched_dt) if status == "taken" else None,
        "recorded_at": to_iso_dhaka(sched_dt) if status == "taken" else None,
        "is_late": False,
        "taken_late": False,
        "recorded_after_alert": False,
        "marked_missed_at": to_iso_dhaka(sched_dt + timedelta(minutes=35))
        if status == "missed"
        else None,
        "missed_alert_sent_at": None,
        "prealert_sent_at": None,
        "undo_count": 0,
        "status_history": [],
        "created_at": to_iso_dhaka(FIXED_NOW.replace(hour=0, minute=0, second=0)),
    }
    fake_db.store.setdefault(f"users/{uid}/dose_logs", {})[dose_id] = doc
    return doc


@contextmanager
def _as_user(
    test_app: Any,
    uid: str = "patient-1",
    now: datetime = FIXED_NOW,
) -> Iterator[None]:
    from app.modules.chat.router import get_now as chat_get_now

    test_app.dependency_overrides[chat_get_now] = lambda: now
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": uid, "email": f"{uid}@example.com"},
        ):
            yield
    finally:
        test_app.dependency_overrides.pop(chat_get_now, None)


def _headers(uid: str = "patient-1") -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


# 1. test_fast_path_today_bn_en_banglish
def test_fast_path_today_bn_en_banglish(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="bn")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-1",
        name="Metformin",
        dose="500mg",
        times=["08:00", "20:00"],
    )
    _seed_dose_log(
        fake_db, uid="patient-1", med_id="med-1", med_name="Metformin", time_hhmm="08:00", status="taken"
    )
    _seed_dose_log(
        fake_db, uid="patient-1", med_id="med-1", med_name="Metformin", time_hhmm="20:00", status="pending"
    )

    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    prompts = [
        "আজকের ওষুধের সময়?",
        "What are my medicines today?",
        "Ajker oshudher somoy",
    ]
    with _as_user(test_app, "patient-1", FIXED_NOW):
        for msg in prompts:
            res = client.post(
                "/chat/messages",
                json={"message": msg},
                headers=_headers("patient-1"),
            )
            assert res.status_code == 200
            body = res.json()
            assert body["agent"] == "medicine"
            assert body["suggested_action"] == "open_medicine_tab"
            assert body["reason_code"] == "fast_path_schedule_today"
            assert "Metformin" in body["assistant_message"]["content"]
            assert "৮:০০ AM" in body["assistant_message"]["content"]
            assert "৮:০০ PM" in body["assistant_message"]["content"]

    assert len(fake_llm.calls) == 0


# 2. test_fast_path_next_dose
def test_fast_path_next_dose(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-1",
        name="Amlodipine",
        dose="5mg",
        times=["08:00", "21:00"],
    )
    _seed_dose_log(
        fake_db, uid="patient-1", med_id="med-1", med_name="Amlodipine", time_hhmm="08:00", status="taken"
    )
    _seed_dose_log(
        fake_db, uid="patient-1", med_id="med-1", med_name="Amlodipine", time_hhmm="21:00", status="pending"
    )

    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        for msg in ("When is my next dose?", "পরের ডোজ কখন?", "porer dose kokhon"):
            res = client.post(
                "/chat/messages",
                json={"message": msg},
                headers=_headers("patient-1"),
            )
            assert res.status_code == 200
            body = res.json()
            assert body["agent"] == "medicine"
            assert body["suggested_action"] == "open_medicine_tab"
            assert body["reason_code"] == "fast_path_next_dose"
            assert "Amlodipine" in body["assistant_message"]["content"]
            assert "9:00 PM" in body["assistant_message"]["content"]

    assert len(fake_llm.calls) == 0


# 3. test_fast_path_dose_status_named_medicine
def test_fast_path_dose_status_named_medicine(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-1",
        name="Metformin",
        dose="500mg",
        times=["08:00", "20:00"],
    )
    _seed_dose_log(
        fake_db, uid="patient-1", med_id="med-1", med_name="Metformin", time_hhmm="08:00", status="taken"
    )
    _seed_dose_log(
        fake_db, uid="patient-1", med_id="med-1", med_name="Metformin", time_hhmm="20:00", status="pending"
    )

    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        for msg in ("Did I take Metformin?", "আমি কি মেটফরমিন খেয়েছি?"):
            res = client.post(
                "/chat/messages",
                json={"message": msg},
                headers=_headers("patient-1"),
            )
            assert res.status_code == 200
            body = res.json()
            assert body["agent"] == "medicine"
            assert body["suggested_action"] == "open_medicine_tab"
            assert body["reason_code"] == "fast_path_dose_status"
            txt = body["assistant_message"]["content"]
            assert "Metformin" in txt
            assert "8:00 AM (taken)" in txt
            assert "8:00 PM (pending)" in txt

    assert len(fake_llm.calls) == 0


# 4. test_unknown_medicine_named
def test_unknown_medicine_named(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Did I take Atorvastatin?"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["agent"] == "medicine"
    assert "could not find" in body["assistant_message"]["content"].lower()
    assert "atorvastatin" in body["assistant_message"]["content"].lower()
    assert "Metformin" in body["assistant_message"]["content"]
    assert len(fake_llm.calls) == 0


# 5. test_no_medicines_message
def test_no_medicines_message(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r_list = client.post(
            "/chat/messages",
            json={"message": "Show my medicines"},
            headers=_headers("patient-1"),
        )
        r_today = client.post(
            "/chat/messages",
            json={"message": "What are my doses today?"},
            headers=_headers("patient-1"),
        )

    assert r_list.status_code == 200
    assert "do not have any active medicines" in r_list.json()["assistant_message"]["content"].lower()
    assert r_today.status_code == 200
    assert "no medicine doses scheduled for today" in r_today.json()["assistant_message"]["content"].lower()
    assert len(fake_llm.calls) == 0


# 6. test_missed_dose_no_advice_given
def test_missed_dose_no_advice_given(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"]
    )
    _seed_dose_log(
        fake_db, uid="patient-1", med_id="med-1", med_name="Metformin", time_hhmm="08:00", status="missed"
    )
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Did I take Metformin?"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        text = res.json()["assistant_message"]["content"].lower()

    assert "missed" in text
    for forbidden in ("double", "skip", "take it now", "take two", "compensate", "make up"):
        assert forbidden not in text
    assert len(fake_llm.calls) == 0


# 7. test_times_12_hour
def test_times_12_hour(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-1",
        name="Metformin",
        times=["08:00", "13:30", "21:00"],
    )
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "My doses today"},
            headers=_headers("patient-1"),
        )
        r2 = client.post(
            "/chat/messages",
            json={"message": "List my medicines"},
            headers=_headers("patient-1"),
        )

    for r in (r1, r2):
        txt = r.json()["assistant_message"]["content"]
        assert "8:00 AM" in txt
        assert "1:30 PM" in txt
        assert "9:00 PM" in txt
        assert "13:30" not in txt
        assert "21:00" not in txt
    assert len(fake_llm.calls) == 0


# 8. test_symptom_message_skips_fast_path
def test_symptom_message_skips_fast_path(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "reply",
                    "args": {
                        "severity": "yellow",
                        "reason_code": "symptom_with_medicine",
                        "text": "Since you have a headache and fever, please consult a doctor.",
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "My medicines today and I have a headache"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert len(fake_llm.calls) == 1
    assert body["agent"] == "triage"
    assert body["severity"] == "yellow"


# 9. test_red_rules_before_fast_path
def test_red_rules_before_fast_path(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "What are my medicines today? I have chest pain"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["severity"] == "red"
    assert body["agent"] == "triage"
    assert body["show_emergency_actions"] is True
    assert len(fake_llm.calls) == 0


# 10. test_bare_word_does_not_trigger
def test_bare_word_does_not_trigger(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="bn")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "reply",
                    "args": {
                        "severity": "green",
                        "reason_code": "clarify_bare_word",
                        "text": "আপনি কোন ওষুধের কথা জানতে চাইছেন?",
                    },
                }
            ],
            [
                {
                    "name": "reply",
                    "args": {
                        "severity": "green",
                        "reason_code": "clarify_bare_word",
                        "text": "আপনি ওষুধ সম্পর্কে কী জানতে চান?",
                    },
                }
            ],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post("/chat/messages", json={"message": "ওষুধ"}, headers=_headers("patient-1"))
        r2 = client.post("/chat/messages", json={"message": "medicine"}, headers=_headers("patient-1"))

    assert r1.status_code == 200
    assert r2.status_code == 200
    assert len(fake_llm.calls) == 2
    assert r1.json()["reason_code"] == "clarify_bare_word"
    assert r2.json()["reason_code"] == "clarify_bare_word"


# 11. test_ambiguous_message_goes_to_llm
def test_ambiguous_message_goes_to_llm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "reply",
                    "args": {
                        "severity": "green",
                        "reason_code": "general_guidance",
                        "text": "Please ask your doctor about taking medicine after dinner.",
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Should I take my medicine before or after heavy dinner?"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert len(fake_llm.calls) == 1
    assert body["reason_code"] == "general_guidance"


# 12. test_fuzzy_match_did_you_mean
def test_fuzzy_match_did_you_mean(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Did I take Metfrm?"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["agent"] == "medicine"
    assert body["assistant_message"]["content"] == "Did you mean Metformin?"
    assert len(fake_llm.calls) == 0


# 13. test_fast_path_works_when_llm_down
def test_fast_path_works_when_llm_down(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    # No LLM configured at all (LLM_PROVIDER/KEY/MODEL are empty in fake_db fixture)
    set_llm_provider(None)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "What are my doses today?"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["agent"] == "medicine"
    assert "Metformin" in body["assistant_message"]["content"]

    # Also works when configured LLM provider raises an error
    set_llm_provider(FakeLLMProvider(tool_responses=[RuntimeError("LLM down")]))
    with _as_user(test_app, "patient-1", FIXED_NOW):
        res2 = client.post(
            "/chat/messages",
            json={"message": "List my medicines"},
            headers=_headers("patient-1"),
        )
        assert res2.status_code == 200
        assert "Metformin" in res2.json()["assistant_message"]["content"]


# 14. test_fast_path_no_llm_call_and_counter_not_incremented
def test_fast_path_no_llm_call_and_counter_not_incremented(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    # Pre-set daily counter at the 50/day limit -> fast path still succeeds and does not touch counter
    fake_db.store.setdefault("users/patient-1/usage", {})[TODAY_STR] = {
        "date": TODAY_STR,
        "chat_messages": 50,
    }

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Show my medicine list"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200

    assert len(fake_llm.calls) == 0
    assert fake_db.store["users/patient-1/usage"][TODAY_STR]["chat_messages"] == 50


# 15. test_interaction_uses_only_verified_entries
def test_interaction_uses_only_verified_entries(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Warfarin", times=["21:00"])

    set_interaction_entries_provider(
        lambda: [
            {
                "drug_a": "Aspirin",
                "drug_b": "Warfarin",
                "aliases_a": ["ecosprin"],
                "aliases_b": ["warf"],
                "severity": "avoid",
                "note_bn": "রক্তপাতের ঝুঁকি বাড়তে পারে।",
                "note_en": "May increase risk of bleeding.",
                "source": "BNF",
                "verified": True,
                "reviewed_by": "Dr. Test",
                "reviewed_at": "2026-10-22T00:00:00Z",
            },
            {
                "drug_a": "Vitamin C",
                "drug_b": "Warfarin",
                "aliases_a": [],
                "aliases_b": [],
                "severity": "caution",
                "note_bn": "অযাচাইকৃত নোট",
                "note_en": "Unverified note should not be used.",
                "source": "TEST",
                "verified": False,
                "reviewed_by": None,
                "reviewed_at": None,
            },
        ]
    )

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r_verified = client.post(
            "/chat/messages",
            json={"message": "Check a medicine Aspirin"},
            headers=_headers("patient-1"),
        )
        r_unverified = client.post(
            "/chat/messages",
            json={"message": "Check a medicine Vitamin C"},
            headers=_headers("patient-1"),
        )

    assert r_verified.status_code == 200
    txt1 = r_verified.json()["assistant_message"]["content"]
    assert "May increase risk of bleeding." in txt1
    assert INTERACTION_DISCLAIMER_EN in txt1

    assert r_unverified.status_code == 200
    txt2 = r_unverified.json()["assistant_message"]["content"]
    assert "Unverified note should not be used." not in txt2
    assert INTERACTION_DISCLAIMER_EN in txt2


# 16. test_unverified_ignored_in_production
def test_unverified_ignored_in_production(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    entries = [
        {
            "drug_a": "TestDrugA",
            "drug_b": "TestDrugB",
            "aliases_a": [],
            "aliases_b": [],
            "severity": "caution",
            "note_bn": "টেস্ট নোট",
            "note_en": "Unverified dev-only interaction note.",
            "source": "DEV",
            "verified": False,
            "reviewed_by": None,
            "reviewed_at": None,
        }
    ]
    active = [{"id": "m1", "name": "TestDrugB"}]

    monkeypatch.setenv("APP_ENV", "development")
    get_settings.cache_clear()
    dev_ans = format_interaction_answer(
        "TestDrugA", active, language="en", entries=entries, allow_unverified_in_dev=True
    )
    assert "[UNVERIFIED]" in dev_ans
    assert "Unverified dev-only interaction note." in dev_ans

    monkeypatch.setenv("APP_ENV", "production")
    get_settings.cache_clear()
    prod_ans = format_interaction_answer(
        "TestDrugA", active, language="en", entries=entries, allow_unverified_in_dev=True
    )
    assert "[UNVERIFIED]" not in prod_ans
    assert "Unverified dev-only interaction note." not in prod_ans
    assert INTERACTION_DISCLAIMER_EN in prod_ans
    get_settings.cache_clear()


# 17. test_interaction_no_data_answer_has_advice
def test_interaction_no_data_answer_has_advice(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="bn")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "ওষুধ মিলিয়ে দেখুন UnknownDrugXYZ"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["agent"] == "medicine"
    txt = body["assistant_message"]["content"]
    assert "unknowndrugxyz" in txt.lower()
    assert INTERACTION_DISCLAIMER_BN in txt


# 18. test_every_interaction_answer_has_advice
def test_every_interaction_answer_has_advice() -> None:
    verified_entry = {
        "drug_a": "Aspirin",
        "drug_b": "Warfarin",
        "aliases_a": [],
        "aliases_b": [],
        "severity": "avoid",
        "note_bn": "সতর্কতা নোট।",
        "note_en": "Avoid combining without medical supervision.",
        "source": "BNF",
        "verified": True,
        "reviewed_by": "Dr. X",
        "reviewed_at": "2026-10-22T00:00:00Z",
    }
    cases = [
        (None, [], "en"),
        ("", [{"id": "1", "name": "Warfarin"}], "bn"),
        ("Aspirin", [], "en"),
        ("Aspirin", [{"id": "1", "name": "Warfarin"}], "en"),
        ("Aspirin", [{"id": "1", "name": "Warfarin"}], "bn"),
        ("Aspirin", [{"id": "1", "name": "Metformin"}], "en"),
        ("UnknownMed", [{"id": "1", "name": "Metformin"}], "en"),
    ]
    for med_name, active, lang in cases:
        ans = format_interaction_answer(
            med_name, active, language=lang, entries=[verified_entry]
        )
        expected = INTERACTION_DISCLAIMER_EN if lang == "en" else INTERACTION_DISCLAIMER_BN
        assert ans.endswith(expected)


# 19. test_never_says_safe
def test_never_says_safe(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])
    set_interaction_entries_provider(
        lambda: [
            {
                "drug_a": "Aspirin",
                "drug_b": "Warfarin",
                "aliases_a": [],
                "aliases_b": [],
                "severity": "avoid",
                "note_bn": "সতর্কতা।",
                "note_en": "Increased bleeding risk.",
                "source": "BNF",
                "verified": True,
                "reviewed_by": "Dr. X",
                "reviewed_at": "2026-10-22T00:00:00Z",
            }
        ]
    )

    with _as_user(test_app, "patient-1", FIXED_NOW):
        for msg in ("Check a medicine Aspirin", "Check a medicine Napa"):
            res = client.post(
                "/chat/messages",
                json={"message": msg},
                headers=_headers("patient-1"),
            )
            txt = res.json()["assistant_message"]["content"]
            stripped = txt.replace(INTERACTION_DISCLAIMER_EN, "").lower()
            assert "safe" not in stripped
            assert not re.search(r"\bno\s+interaction\b", stripped)
            assert "নিরাপদ" not in stripped

    # Also verify system prompt instructs LLM never to answer interactions from own knowledge
    assert "check_interactions" in get_triage_system_prompt("en")
    assert "do not answer from your own knowledge" in get_triage_system_prompt("en").lower()
    assert "check_interactions" in get_triage_system_prompt("bn")


# 20. test_check_interactions_tool_registered_as_read
def test_check_interactions_tool_registered_as_read(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    reg = get_tool_registry()
    tool_def = reg.get("check_interactions")
    assert tool_def is not None
    assert tool_def.kind == "read"
    assert "patient" in tool_def.allowed_roles

    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Warfarin", times=["21:00"])
    set_interaction_entries_provider(
        lambda: [
            {
                "drug_a": "Aspirin",
                "drug_b": "Warfarin",
                "aliases_a": [],
                "aliases_b": [],
                "severity": "avoid",
                "note_bn": "রক্তপাতের ঝুঁকি।",
                "note_en": "Increased risk of bleeding when combined.",
                "source": "BNF",
                "verified": True,
                "reviewed_by": "Dr. X",
                "reviewed_at": "2026-10-22T00:00:00Z",
            }
        ]
    )
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "check_interactions", "args": {"medicine_name": "Aspirin"}}]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Can I take Aspirin along with my current pills?"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["pending_action"] is None
    assert body["agent"] == "medicine"
    assert body["suggested_action"] == "open_medicine_tab"
    assert "Increased risk of bleeding" in body["assistant_message"]["content"]
    assert INTERACTION_DISCLAIMER_EN in body["assistant_message"]["content"]
    assert len(fake_llm.calls) == 1


# 21. test_add_medicine_card_uses_same_engine
def test_add_medicine_card_uses_same_engine(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Warfarin", times=["21:00"])

    # Use Bangla alias "অ্যাসপিরিন" to verify add_medicine card uses the same alias-aware engine
    set_interaction_entries_provider(
        lambda: [
            {
                "drug_a": "Aspirin",
                "drug_b": "Warfarin",
                "aliases_a": [],
                "aliases_b": [],
                "severity": "avoid",
                "note_bn": "রক্তপাতের ঝুঁকি।",
                "note_en": "Shared engine bleeding caution.",
                "source": "BNF",
                "verified": True,
                "reviewed_by": "Dr. X",
                "reviewed_at": "2026-10-22T00:00:00Z",
            }
        ]
    )

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "add_medicine",
                    "args": {
                        "name": "অ্যাসপিরিন",
                        "dose_text": "75mg",
                        "times": ["08:00"],
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Add Aspirin 75mg at 8am"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    warnings = body["pending_action"]["warnings"]
    assert len(warnings) == 1
    assert "Shared engine bleeding caution." in warnings[0]
    assert "Warfarin" in warnings[0]


# 22. test_other_users_medicines_never_used
def test_other_users_medicines_never_used(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _setup_user(fake_db, "patient-2", language="en")
    _seed_medicine(
        fake_db, uid="patient-2", med_id="med-p2", name="SecretOtherMed", times=["09:00"]
    )
    _seed_dose_log(
        fake_db, uid="patient-2", med_id="med-p2", med_name="SecretOtherMed", time_hhmm="09:00"
    )
    set_interaction_entries_provider(
        lambda: [
            {
                "drug_a": "Aspirin",
                "drug_b": "SecretOtherMed",
                "aliases_a": [],
                "aliases_b": [],
                "severity": "avoid",
                "note_bn": "সতর্কতা",
                "note_en": "Should never match patient-1.",
                "source": "BNF",
                "verified": True,
                "reviewed_by": "Dr. X",
                "reviewed_at": "2026-10-22T00:00:00Z",
            }
        ]
    )
    fake_llm = FakeLLMProvider()
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r_list = client.post(
            "/chat/messages",
            json={"message": "Show my medicines"},
            headers=_headers("patient-1"),
        )
        r_today = client.post(
            "/chat/messages",
            json={"message": "What are my doses today?"},
            headers=_headers("patient-1"),
        )
        r_inter = client.post(
            "/chat/messages",
            json={"message": "Check a medicine Aspirin"},
            headers=_headers("patient-1"),
        )

    for r in (r_list, r_today, r_inter):
        txt = r.json()["assistant_message"]["content"]
        assert "SecretOtherMed" not in txt
        assert "Should never match patient-1." not in txt
    assert len(fake_llm.calls) == 0


def test_data_files_structure_and_fast_path_logs_privacy(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    caplog: pytest.LogCaptureFixture,
) -> None:
    with INTERACTIONS_FILE_PATH.open("r", encoding="utf-8") as fh:
        inter_data = json.load(fh)
    entries = inter_data["entries"]
    assert len(entries) == 3
    for entry in entries:
        assert entry["drug_a"] == "EXAMPLE_DO_NOT_USE"
        assert entry["drug_b"] == "EXAMPLE_DO_NOT_USE"
        assert entry["verified"] is False
        for k in (
            "aliases_a",
            "aliases_b",
            "severity",
            "note_bn",
            "note_en",
            "source",
            "verified",
            "reviewed_by",
            "reviewed_at",
        ):
            assert k in entry

    intents_data = load_medicine_intents(MEDICINE_INTENTS_PATH)
    assert "REVIEW" in intents_data["review"]
    assert "REVIEW" in intents_data["symptom_keywords"]["review"]
    for intent_key in (
        "schedule_today",
        "next_dose",
        "medicine_list",
        "dose_status",
        "check_interactions",
    ):
        assert "REVIEW" in intents_data["intents"][intent_key]["review"]

    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db, uid="patient-1", med_id="med-1", name="SecretMedName99", times=["08:00"]
    )
    caplog.set_level(logging.INFO)
    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Did I take SecretMedName99?"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200

    log_text = caplog.text
    assert "SecretMedName99" not in log_text
    assert "Did I take" not in log_text
    assert "intent=dose_status" in log_text
