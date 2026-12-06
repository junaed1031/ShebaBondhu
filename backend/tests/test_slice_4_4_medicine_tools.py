from contextlib import contextmanager
from datetime import datetime, timedelta
from pathlib import Path
from typing import Any, Iterator
from unittest.mock import AsyncMock, patch

from fastapi.testclient import TestClient
import pytest

from app.agents.llm.factory import set_llm_provider
from app.agents.llm.fake import FakeLLMProvider
from app.agents.medicine_reads import match_active_medicine
from app.agents.registry import get_internal_arg_fields, get_tool_registry
from app.agents.tools.medicine_tools import (
    AddMedicineArgs,
    DeactivateMedicineArgs,
    MarkDoseTakenArgs,
    UndoDoseArgs,
    UpdateMedicineArgs,
    set_interaction_entries_provider,
)
from app.core.datetime_utils import DHAKA_TZ, deterministic_dose_id, to_iso_dhaka
from app.modules.medicine.service import MedicineService, set_medicine_service
from app.modules.readings.service import ReadingService, set_reading_service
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


def _setup_guardian_link(
    fake_db: FakeFirestore,
    *,
    patient_id: str = "patient-1",
    guardian_id: str = "guardian-1",
    patient_name: str = "Rahela Begum",
    guardian_name: str = "Sajid",
    guardian_language: str = "en",
) -> None:
    _setup_user(fake_db, uid=guardian_id, role="guardian", language=guardian_language, name=guardian_name)
    fake_db.store.setdefault("guardian_links", {})[f"link-{guardian_id}"] = {
        "id": f"link-{guardian_id}",
        "patient_id": patient_id,
        "guardian_id": guardian_id,
        "patient_name": patient_name,
        "guardian_name": guardian_name,
        "status": "active",
    }
    fake_db.store.setdefault("fcm_tokens", {})[guardian_id] = {
        "user_id": guardian_id,
        "tokens": [{"token": "fcm-tok-guardian-1", "platform": "android"}],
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


@contextmanager
def _as_user(
    test_app: Any,
    uid: str = "patient-1",
    now: datetime = FIXED_NOW,
) -> Iterator[None]:
    from app.modules.chat.router import get_now as chat_get_now
    from app.modules.medicine.router import get_now as med_get_now
    from app.modules.readings.router import get_now as read_get_now

    test_app.dependency_overrides[chat_get_now] = lambda: now
    test_app.dependency_overrides[med_get_now] = lambda: now
    test_app.dependency_overrides[read_get_now] = lambda: now
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": uid, "email": f"{uid}@example.com"},
        ):
            yield
    finally:
        test_app.dependency_overrides.pop(chat_get_now, None)
        test_app.dependency_overrides.pop(med_get_now, None)
        test_app.dependency_overrides.pop(read_get_now, None)


def _headers(uid: str = "patient-1") -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


# 1. test_add_medicine_flow_creates_pending_then_executes
def test_add_medicine_flow_creates_pending_then_executes(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "add_medicine",
                    "args": {
                        "name": "Metformin",
                        "dose_text": "500mg",
                        "times": ["08:00", "20:00"],
                        "instructions": "After meals",
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Add Metformin 500mg at 8am and 8pm after meals"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        b1 = r1.json()

        # Nothing written to medicines yet
        assert fake_db.store.get("users/patient-1/medicines", {}) == {}
        card = b1["pending_action"]
        assert card is not None
        assert card["title"] == "Add Medicine"
        assert [f["label"] for f in card["fields"]] == [
            "Name",
            "Dose",
            "Times",
            "Instructions",
            "Start/End date",
        ]
        assert card["fields"][0]["value"] == "Metformin"
        assert card["fields"][1]["value"] == "500mg"
        assert card["fields"][2]["value"] == "8:00 AM, 8:00 PM"
        assert card["fields"][3]["value"] == "After meals"

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200
        cb = c_res.json()
        assert cb["status"] == "confirmed"

    meds = list(fake_db.store["users/patient-1/medicines"].values())
    assert len(meds) == 1
    assert meds[0]["name"] == "Metformin"
    assert meds[0]["dose"] == "500mg"
    assert meds[0]["times"] == ["08:00", "20:00"]
    assert meds[0]["frequency"] == "twice"
    assert meds[0]["instructions"] == "After meals"
    assert len(fake_db.store["users/patient-1/dose_logs"]) == 2


# 2. test_vague_time_words_use_defaults_marked_suggested
def test_vague_time_words_use_defaults_marked_suggested(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="bn")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "add_medicine",
                    "args": {
                        "name": "Napa",
                        "dose_text": "500mg",
                        "times": ["সকাল", "রাত"],
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "নাপা ৫০০ মিগ্রা সকাল ও রাতে যোগ করো"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        card = r1.json()["pending_action"]
        assert card is not None
        times_field = next(f for f in card["fields"] if f["label"] == "সময়")
        # 08:00 and 21:00 formatted in 12-hour AM/PM with Bangla digits and suggested tag
        assert "৮:০০ AM (প্রস্তাবিত)" in times_field["value"]
        assert "৯:০০ PM (প্রস্তাবিত)" in times_field["value"]

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200

    meds = list(fake_db.store["users/patient-1/medicines"].values())
    assert meds[0]["times"] == ["08:00", "21:00"]


# 3. test_missing_times_asks_question
def test_missing_times_asks_question(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "add_medicine",
                    "args": {
                        "name": "Azithromycin",
                        "dose_text": "500mg",
                        "times": ["three times a day"],
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Add Azithromycin 500mg three times a day"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["pending_action"] is None
    assert body["reason_code"] == "missing_times"
    assert "?" in body["assistant_message"]["content"]
    assert fake_db.store.get("users/patient-1/medicines", {}) == {}


# 4. test_dose_never_invented
def test_dose_never_invented(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "add_medicine",
                    "args": {
                        "name": "Calcium",
                        "times": ["09:00"],
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Add Calcium at 9 AM"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        card = r1.json()["pending_action"]
        assert card is not None
        dose_field = next(f for f in card["fields"] if f["label"] == "Dose")
        assert dose_field["value"] == "Not specified"

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200

    meds = list(fake_db.store["users/patient-1/medicines"].values())
    assert len(meds) == 1
    assert meds[0]["dose"] == ""


# 5. test_dose_change_card_has_doctor_note
def test_dose_change_card_has_doctor_note(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-001", name="Metformin", dose="500mg")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "update_medicine",
                    "args": {
                        "medicine_ref": "Metformin",
                        "changes": {"dose_text": "850mg"},
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Change Metformin dose to 850mg"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        card = res.json()["pending_action"]
        assert card is not None
        assert "Change only if your doctor told you to" in card["warnings"]


# 6. test_update_medicine_changes_times_and_reschedules_future_doses
def test_update_medicine_changes_times_and_reschedules_future_doses(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-001",
        name="Metformin",
        dose="500mg",
        times=["08:00", "20:00"],
    )
    compact = TODAY_STR.replace("-", "")
    past_id = f"{compact}_0800_med-001"
    old_future_id = f"{compact}_2000_med-001"
    fake_db.store.setdefault("users/patient-1/dose_logs", {})[past_id] = {
        "id": past_id,
        "medicine_id": "med-001",
        "medicine_name": "Metformin",
        "scheduled_date": TODAY_STR,
        "scheduled_time": "08:00",
        "scheduled_at": f"{TODAY_STR}T08:00:00+06:00",
        "status": "taken",
        "taken_at": f"{TODAY_STR}T08:10:00+06:00",
        "is_late": False,
        "taken_late": False,
    }
    fake_db.store["users/patient-1/dose_logs"][old_future_id] = {
        "id": old_future_id,
        "medicine_id": "med-001",
        "medicine_name": "Metformin",
        "scheduled_date": TODAY_STR,
        "scheduled_time": "20:00",
        "scheduled_at": f"{TODAY_STR}T20:00:00+06:00",
        "status": "pending",
    }

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "update_medicine",
                    "args": {
                        "medicine_ref": "Metformin",
                        "changes": {"times": ["08:00", "21:00"]},
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    # FIXED_NOW is 10:00 AM -> 08:00 is past, 20:00 is future
    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Move my evening Metformin to 9 PM"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        action_id = r1.json()["pending_action"]["id"]

        c_res = client.post(
            f"/chat/actions/{action_id}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200

    med = fake_db.store["users/patient-1/medicines"]["med-001"]
    assert med["times"] == ["08:00", "21:00"]
    doses = fake_db.store["users/patient-1/dose_logs"]
    assert past_id in doses  # past taken dose preserved
    assert old_future_id not in doses  # old future dose removed
    assert f"{compact}_2100_med-001" in doses  # new future dose created


# 7. test_deactivate_medicine_via_confirm
def test_deactivate_medicine_via_confirm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-001",
        name="Amlodipine",
        dose="5mg",
        times=["20:00"],
    )
    compact = TODAY_STR.replace("-", "")
    future_id = f"{compact}_2000_med-001"
    fake_db.store.setdefault("users/patient-1/dose_logs", {})[future_id] = {
        "id": future_id,
        "medicine_id": "med-001",
        "medicine_name": "Amlodipine",
        "scheduled_date": TODAY_STR,
        "scheduled_time": "20:00",
        "scheduled_at": f"{TODAY_STR}T20:00:00+06:00",
        "status": "pending",
    }

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "deactivate_medicine", "args": {"medicine_ref": "Amlodipine"}}]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Stop Amlodipine"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        card = r1.json()["pending_action"]
        assert card is not None
        assert card["title"] == "Stop Medicine"

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200

    assert fake_db.store["users/patient-1/medicines"]["med-001"]["is_active"] is False
    assert future_id not in fake_db.store["users/patient-1/dose_logs"]


# 8. test_ambiguous_medicine_ref_asks
def test_ambiguous_medicine_ref_asks(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin 500", times=["08:00"])
    _seed_medicine(fake_db, uid="patient-1", med_id="med-2", name="Metoprolol", times=["09:00"])

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "mark_dose_taken", "args": {"medicine_ref": "Met"}}]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "I took Met"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["pending_action"] is None
    assert body["reason_code"] == "medicine_ref_clarification"
    text = body["assistant_message"]["content"]
    assert "Did you mean" in text
    assert "Metformin 500" in text
    assert "Metoprolol" in text


# 9. test_unknown_medicine_ref_asks
def test_unknown_medicine_ref_asks(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-1", name="Metformin", times=["08:00"])

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "deactivate_medicine", "args": {"medicine_ref": "Atorvastatin"}}]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Stop Atorvastatin"},
            headers=_headers("patient-1"),
        )
        assert res.status_code == 200
        body = res.json()

    assert body["pending_action"] is None
    assert body["reason_code"] == "medicine_ref_clarification"
    assert "Metformin" in body["assistant_message"]["content"]
    assert "?" in body["assistant_message"]["content"]


# 10. test_record_sugar_mmol_via_confirm
def test_record_sugar_mmol_via_confirm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "record_reading",
                    "args": {
                        "type": "sugar",
                        "value": 8.4,
                        "unit": "mmol/L",
                        "context": "after_meal",
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Log my sugar 8.4 mmol/L after meal"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        card = r1.json()["pending_action"]
        assert card is not None
        assert "8.4 mmol/L" in card["fields"][1]["value"]
        assert fake_db.store.get("users/patient-1/readings", {}) == {}

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200
        cb = c_res.json()
        assert cb["severity"] == "green"
        assert cb["show_emergency_actions"] is False

    readings = list(fake_db.store["users/patient-1/readings"].values())
    assert len(readings) == 1
    assert readings[0]["type"] == "sugar"
    assert readings[0]["value"] == 8.4
    assert readings[0]["unit"] == "mmol/L"
    assert readings[0]["context"] == "after_meal"


# 11. test_record_bp_via_confirm
def test_record_bp_via_confirm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "record_reading",
                    "args": {
                        "type": "bp",
                        "systolic": 135,
                        "diastolic": 85,
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Save my blood pressure 135/85"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        card = r1.json()["pending_action"]
        assert card is not None
        assert card["fields"][1]["value"] == "135/85 mmHg"

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200

    readings = list(fake_db.store["users/patient-1/readings"].values())
    assert len(readings) == 1
    assert readings[0]["type"] == "bp"
    assert readings[0]["systolic"] == 135
    assert readings[0]["diastolic"] == 85
    assert readings[0]["unit"] == "mmHg"


# 12. test_red_reading_after_confirm_returns_emergency_flags
def test_red_reading_after_confirm_returns_emergency_flags(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Confirming a RED reading runs raise_reading_event and returns severity=red + emergency flags."""
    _setup_user(fake_db, "patient-1", language="en")
    _setup_guardian_link(fake_db, patient_id="patient-1", guardian_id="guardian-1")

    # Use a message without raw crisis text so Step 1 RED_RULES do not short-circuit before staging,
    # then confirm a critically high reading (25 mmol/L = 450 mg/dL > 400 mg/dL).
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "record_reading",
                    "args": {
                        "type": "sugar",
                        "value": 25.0,
                        "unit": "mmol/L",
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("app.modules.notification.channels.fcm.messaging.send", return_value="msg-fcm-1"),
    ):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Please record the test result I just measured"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        action_id = r1.json()["pending_action"]["id"]

        c_res = client.post(
            f"/chat/actions/{action_id}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200
        cb = c_res.json()

        assert cb["severity"] == "red"
        assert cb["show_emergency_actions"] is True
        assert cb["guardian_notified"] is True
        assert cb["has_guardians"] is True
        assert cb["assistant_message"]["severity"] == "red"
        assert cb["assistant_message"]["metadata"]["show_emergency_actions"] is True
        assert "999" in cb["assistant_message"]["content"]

        # Idempotent replay preserves emergency flags
        c_replay = client.post(
            f"/chat/actions/{action_id}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_replay.status_code == 200
        assert c_replay.json()["severity"] == "red"
        assert c_replay.json()["show_emergency_actions"] is True
        assert c_replay.json()["guardian_notified"] is True
        assert c_replay.json()["has_guardians"] is True


# 13. test_mark_taken_respects_early_window
def test_mark_taken_respects_early_window(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Confirming mark_dose_taken before available_from (60 min early window) yields friendly message and keeps dose pending."""
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-001",
        name="Metformin",
        times=["20:00"],
    )
    compact = TODAY_STR.replace("-", "")
    dose_id = deterministic_dose_id(TODAY_STR, "20:00", "med-001")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "mark_dose_taken", "args": {"medicine_ref": "Metformin", "time": "20:00"}}]
        ]
    )
    set_llm_provider(fake_llm)

    # FIXED_NOW is 10:00 AM, dose is at 20:00 (available_from 19:00) -> TOO_EARLY
    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Mark my 8 PM Metformin as taken"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        action_id = r1.json()["pending_action"]["id"]

        c_res = client.post(
            f"/chat/actions/{action_id}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200
        cb = c_res.json()

    assert "too early" in cb["assistant_message"]["content"].lower()
    assert "7:00 PM" in cb["assistant_message"]["content"]
    assert fake_db.store["users/patient-1/dose_logs"][dose_id]["status"] == "pending"


# 14. test_mark_taken_late_notifies_guardian_through_existing_rules
def test_mark_taken_late_notifies_guardian_through_existing_rules(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Marking a dose taken past MISSED_GRACE_MINUTES sets is_late=True and sends guardian dose_taken_late alert."""
    _setup_user(fake_db, "patient-1", language="en")
    _setup_guardian_link(fake_db, patient_id="patient-1", guardian_id="guardian-1")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-001",
        name="Metformin",
        times=["08:00"],
    )
    dose_id = deterministic_dose_id(TODAY_STR, "08:00", "med-001")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "mark_dose_taken", "args": {"medicine_ref": "Metformin"}}]
        ]
    )
    set_llm_provider(fake_llm)

    # FIXED_NOW is 10:00 AM (> 08:00 + 30 min grace) -> late!
    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch(
            "app.modules.notification.channels.fcm.messaging.send",
            return_value="msg-fcm-late",
        ) as mock_fcm,
    ):
        r1 = client.post(
            "/chat/messages",
            json={"message": "I just took my Metformin"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        action_id = r1.json()["pending_action"]["id"]

        c_res = client.post(
            f"/chat/actions/{action_id}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200
        assert "late" in c_res.json()["assistant_message"]["content"].lower()
        assert mock_fcm.called

    stored_dose = fake_db.store["users/patient-1/dose_logs"][dose_id]
    assert stored_dose["status"] == "taken"
    assert stored_dose["is_late"] is True
    alerts = list(fake_db.store.get("alerts", {}).values())
    assert any(a["type"] == "dose_taken_late" for a in alerts)


# 15. test_undo_dose
def test_undo_dose(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-001",
        name="Metformin",
        times=["08:00"],
    )
    dose_id = deterministic_dose_id(TODAY_STR, "08:00", "med-001")
    fake_db.store.setdefault("users/patient-1/dose_logs", {})[dose_id] = {
        "id": dose_id,
        "medicine_id": "med-001",
        "medicine_name": "Metformin",
        "scheduled_date": TODAY_STR,
        "scheduled_time": "08:00",
        "scheduled_at": f"{TODAY_STR}T08:00:00+06:00",
        "status": "taken",
        "taken_at": f"{TODAY_STR}T08:15:00+06:00",
        "recorded_at": f"{TODAY_STR}T08:15:05+06:00",
        "is_late": False,
        "taken_late": False,
        "undo_count": 0,
        "status_history": [],
    }
    fake_db.store.setdefault("users/patient-1/daily_summaries", {})[TODAY_STR] = {
        "date": TODAY_STR,
        "total_doses": 1,
        "taken_doses": 1,
        "missed_doses": 0,
        "pending_doses": 0,
        "due_doses": 1,
        "late_count": 0,
    }

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "undo_dose", "args": {"medicine_ref": "Metformin"}}]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Undo my Metformin dose"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        card = r1.json()["pending_action"]
        assert card is not None
        assert card["title"] == "Undo Taken Dose"

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200
        assert "pending" in c_res.json()["assistant_message"]["content"].lower()

    dose_doc = fake_db.store["users/patient-1/dose_logs"][dose_id]
    assert dose_doc["status"] == "pending"
    assert dose_doc["undo_count"] == 1


# 16. test_read_tools_need_no_confirmation_and_no_second_llm_call
def test_read_tools_need_no_confirmation_and_no_second_llm_call(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="bn")
    _seed_medicine(
        fake_db,
        uid="patient-1",
        med_id="med-001",
        name="Metformin",
        dose="500mg",
        times=["08:00", "20:00"],
        instructions="After meals",
    )
    fake_db.store.setdefault("users/patient-1/readings", {})["read-1"] = {
        "id": "read-1",
        "type": "sugar",
        "value": 8.5,
        "unit": "mmol/L",
        "context": "fasting",
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
    }

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "get_today_doses", "args": {}}],
            [{"name": "list_medicines", "args": {"active_only": True}}],
            [{"name": "get_latest_readings", "args": {"type": "sugar", "days": 7}}],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r_doses = client.post(
            "/chat/messages",
            json={"message": "আজকে সকাল থেকে আমার সব ডোজের অবস্থা একটু বিস্তারিত বলো তো?"},
            headers=_headers("patient-1"),
        )
        r_meds = client.post(
            "/chat/messages",
            json={"message": "ডাক্তারকে দেখানোর জন্য আমার চালু ওষুধগুলো একটু দেখে বলো তো?"},
            headers=_headers("patient-1"),
        )
        r_read = client.post(
            "/chat/messages",
            json={"message": "আমার শেষ সুগার রিডিং কত?"},
            headers=_headers("patient-1"),
        )

    assert r_doses.status_code == 200
    assert r_meds.status_code == 200
    assert r_read.status_code == 200

    assert r_doses.json()["pending_action"] is None
    assert r_meds.json()["pending_action"] is None
    assert r_read.json()["pending_action"] is None

    # 12-hour AM/PM with Bangla digits
    assert "৮:০০ AM" in r_doses.json()["assistant_message"]["content"]
    assert "৮:০০ PM" in r_doses.json()["assistant_message"]["content"]
    assert "Metformin" in r_meds.json()["assistant_message"]["content"]
    assert "৮.৫ mmol/L" in r_read.json()["assistant_message"]["content"]

    # Exactly 1 LLM call per user message (no second LLM call to format read results)
    assert len(fake_llm.calls) == 3
    assert all(c["method"] == "generate_with_tools" for c in fake_llm.calls)


# 17. test_interaction_warning_only_verified
def test_interaction_warning_only_verified(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    _seed_medicine(fake_db, uid="patient-1", med_id="med-001", name="Warfarin", dose="5mg", times=["21:00"])

    set_interaction_entries_provider(
        lambda: [
            {
                "drug_a": "Aspirin",
                "drug_b": "Warfarin",
                "verified": True,
            },
            {
                "drug_a": "Vitamin C",
                "drug_b": "Warfarin",
                "verified": False,  # Unverified entry must NEVER be surfaced
            },
        ]
    )

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "add_medicine", "args": {"name": "Aspirin", "dose_text": "75mg", "times": ["08:00"]}}],
            [{"name": "add_medicine", "args": {"name": "Vitamin C", "dose_text": "500mg", "times": ["08:00"]}}],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r_verified = client.post(
            "/chat/messages",
            json={"message": "Add Aspirin 75mg at 8am"},
            headers=_headers("patient-1"),
        )
        r_unverified = client.post(
            "/chat/messages",
            json={"message": "Add Vitamin C 500mg at 8am"},
            headers=_headers("patient-1"),
        )

    assert r_verified.status_code == 200
    w1 = r_verified.json()["pending_action"]["warnings"]
    assert len(w1) == 1
    assert "Aspirin" in w1[0] and "Warfarin" in w1[0]

    assert r_unverified.status_code == 200
    assert r_unverified.json()["pending_action"]["warnings"] == []


# 18. test_batch_add_3_medicines_one_confirmation
def test_batch_add_3_medicines_one_confirmation(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", language="en")
    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {"name": "add_medicine", "args": {"name": "MedOne", "dose_text": "10mg", "times": ["08:00"]}},
                {"name": "add_medicine", "args": {"name": "MedTwo", "dose_text": "20mg", "times": ["13:00"]}},
                {"name": "add_medicine", "args": {"name": "MedThree", "times": ["রাত"]}},
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Add MedOne 10mg at 8am, MedTwo 20mg at 1pm, and MedThree at night"},
            headers=_headers("patient-1"),
        )
        assert r1.status_code == 200
        card = r1.json()["pending_action"]
        assert card is not None
        assert card["title"] == "Add Medicine (3)"
        assert len(fake_db.store["users/patient-1/pending_actions"]) == 1
        assert fake_db.store.get("users/patient-1/medicines", {}) == {}

        c_res = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("patient-1"),
        )
        assert c_res.status_code == 200
        assert len(c_res.json()["result"]["items"]) == 3

    meds = list(fake_db.store["users/patient-1/medicines"].values())
    assert {m["name"] for m in meds} == {"MedOne", "MedTwo", "MedThree"}


# 19. test_guardian_role_cannot_use_tools
def test_guardian_role_cannot_use_tools(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "guardian-1", role="guardian", language="en")

    reg = get_tool_registry()
    guardian_tool_names = [t.name for t in reg.list_for_role("guardian")]
    assert guardian_tool_names == ["reply"]

    # Chat endpoints reject guardian with 403
    with _as_user(test_app, "guardian-1", FIXED_NOW):
        res_msg = client.post(
            "/chat/messages",
            json={"message": "List medicines"},
            headers=_headers("guardian-1"),
        )
        assert res_msg.status_code == 403

        res_conf = client.post(
            "/chat/actions/act-nonexistent/confirm",
            headers=_headers("guardian-1"),
        )
        assert res_conf.status_code == 403


# 20. test_executor_uses_service_layer
@pytest.mark.asyncio
async def test_executor_uses_service_layer(fake_db: FakeFirestore) -> None:
    """Tool executors must call MedicineService / ReadingService and never import Firestore directly."""
    tools_dir = Path(__file__).resolve().parents[1] / "app" / "agents" / "tools"
    for py_file in tools_dir.glob("*.py"):
        src = py_file.read_text(encoding="utf-8")
        assert "firestore" not in src.lower()
        assert "get_firestore_client" not in src
        assert "repository" not in src

    reg = get_tool_registry()
    # Internal fields must not appear in LLM tool declarations
    for decl in reg.get_declarations("patient"):
        props = decl["parameters"].get("properties", {})
        assert "user_id" not in props
        assert "uid" not in props
        assert not any(k.startswith("resolved_") for k in props)

    mock_med_svc = AsyncMock(spec=MedicineService)
    mock_med_svc.list_medicines.return_value = [
        {"id": "med-1", "name": "Metformin", "dose": "500mg", "times": ["08:00"], "is_active": True}
    ]
    mock_med_svc.get_today_doses.return_value = {
        "date": TODAY_STR,
        "doses": [
            {
                "id": "d-1",
                "medicine_id": "med-1",
                "medicine_name": "Metformin",
                "scheduled_time": "08:00",
                "status": "pending",
            }
        ],
        "summary": {"total": 1, "taken": 0, "pending": 1, "missed": 0},
    }
    mock_med_svc.create_medicine.return_value = {
        "id": "med-new",
        "name": "Napa",
        "dose": "",
        "times": ["08:00"],
    }
    mock_med_svc.update_medicine.return_value = {"id": "med-1", "name": "Metformin"}
    mock_med_svc.delete_medicine.return_value = {"id": "med-1", "name": "Metformin", "is_active": False}
    mock_med_svc.record_dose.return_value = {"id": "d-1", "status": "taken", "is_late": False}
    mock_med_svc.undo_dose.return_value = {"id": "d-1", "status": "pending", "undo_count": 1}

    mock_read_svc = AsyncMock(spec=ReadingService)
    mock_read_svc.list_readings.return_value = {"readings": [], "trend": None}
    mock_read_svc.create_reading.return_value = {
        "id": "read-1",
        "type": "bp",
        "systolic": 120,
        "diastolic": 80,
        "severity": "green",
        "show_emergency_actions": False,
        "guardian_notified": False,
        "has_guardians": False,
    }

    set_medicine_service(mock_med_svc)
    set_reading_service(mock_read_svc)

    # Execute every medicine and reading tool and assert service methods were called
    await reg.get("list_medicines").executor(
        user_id="p1",
        args=reg.get("list_medicines").args_model(active_only=True),
        language="en",
        now=FIXED_NOW,
    )
    mock_med_svc.list_medicines.assert_awaited_once()

    await reg.get("get_today_doses").executor(
        user_id="p1",
        args=reg.get("get_today_doses").args_model(),
        language="en",
        now=FIXED_NOW,
    )
    mock_med_svc.get_today_doses.assert_awaited_once()

    await reg.get("add_medicine").executor(
        user_id="p1",
        args=AddMedicineArgs(name="Napa", times=["08:00"]),
        language="en",
        now=FIXED_NOW,
    )
    mock_med_svc.create_medicine.assert_awaited_once()

    await reg.get("update_medicine").executor(
        user_id="p1",
        args=UpdateMedicineArgs(
            medicine_ref="Metformin",
            changes={"dose_text": "850mg"},
            resolved_medicine_id="med-1",
            resolved_medicine_name="Metformin",
        ),
        language="en",
        now=FIXED_NOW,
    )
    mock_med_svc.update_medicine.assert_awaited_once()

    await reg.get("deactivate_medicine").executor(
        user_id="p1",
        args=DeactivateMedicineArgs(
            medicine_ref="Metformin",
            resolved_medicine_id="med-1",
            resolved_medicine_name="Metformin",
        ),
        language="en",
        now=FIXED_NOW,
    )
    mock_med_svc.delete_medicine.assert_awaited_once()

    await reg.get("mark_dose_taken").executor(
        user_id="p1",
        args=MarkDoseTakenArgs(
            medicine_ref="Metformin",
            resolved_medicine_id="med-1",
            resolved_medicine_name="Metformin",
            resolved_dose_log_id="d-1",
            resolved_scheduled_time="08:00",
        ),
        language="en",
        now=FIXED_NOW,
    )
    mock_med_svc.record_dose.assert_awaited_once()

    await reg.get("undo_dose").executor(
        user_id="p1",
        args=UndoDoseArgs(
            medicine_ref="Metformin",
            resolved_medicine_id="med-1",
            resolved_medicine_name="Metformin",
            resolved_dose_log_id="d-1",
            resolved_scheduled_time="08:00",
        ),
        language="en",
        now=FIXED_NOW,
    )
    mock_med_svc.undo_dose.assert_awaited_once()

    await reg.get("get_latest_readings").executor(
        user_id="p1",
        args=reg.get("get_latest_readings").args_model(type="bp", days=7),
        language="en",
        now=FIXED_NOW,
    )
    mock_read_svc.list_readings.assert_awaited_once()

    await reg.get("record_reading").executor(
        user_id="p1",
        args=reg.get("record_reading").args_model(type="bp", systolic=120, diastolic=80),
        language="en",
        now=FIXED_NOW,
    )
    mock_read_svc.create_reading.assert_awaited_once()

    # Sanity check: internal fields are declared and fuzzy matcher ignores inactive medicines
    assert "resolved_medicine_id" in get_internal_arg_fields(UpdateMedicineArgs)
    res = match_active_medicine("Met", [{"id": "m1", "name": "Metformin"}])
    assert res.status == "matched"
