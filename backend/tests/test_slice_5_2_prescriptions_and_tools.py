from contextlib import contextmanager
from datetime import datetime, timedelta
from typing import Any, Iterator
from unittest.mock import AsyncMock, patch

from fastapi.testclient import TestClient

from app.agents.interactions import (
    INTERACTION_DISCLAIMER_EN,
    set_interaction_entries_provider,
)
from app.agents.llm.factory import set_llm_provider
from app.agents.llm.fake import FakeLLMProvider
from app.agents.prompts.triage_prompt import get_triage_system_prompt
from app.agents.registry import get_tool_registry, pydantic_model_to_json_schema
from app.agents.tools.appointment_tools import RequestAppointmentArgs
from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from app.modules.appointment.router import get_now as appointment_get_now
from app.modules.chat.router import get_now as chat_get_now
from app.modules.medicine.router import get_now as medicine_get_now
from app.modules.medicine.service import MedicineService, set_medicine_service
from app.modules.notification.channels.base import NotificationChannel
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import (
    NotificationService,
    set_notification_service,
)
from app.modules.prescription.router import get_now as prescription_get_now
from app.modules.prescription.schemas import PRESCRIPTION_DISCLAIMER_EN
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 12, 8, 10, 0, 0, tzinfo=DHAKA_TZ)  # Tuesday
TODAY_STR = FIXED_NOW.strftime("%Y-%m-%d")


class RecordingChannel(NotificationChannel):
    """Test NotificationChannel capturing every sent push."""

    def __init__(self) -> None:
        self.sent: list[tuple[str, NotificationMessage]] = []

    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        self.sent.append((recipient_id, message))
        return True


def _seed_user(
    fake_db: FakeFirestore,
    uid: str,
    *,
    role: str = "patient",
    name: str = "Rahela Begum",
    language: str = "en",
    is_active: bool = True,
    **extra: Any,
) -> dict[str, Any]:
    doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "name_lower": name.strip().lower(),
        "date_of_birth": "1964-03-15",
        "gender": "female",
        "role": role,
        "language": language,
        "phone": "+8801712345678",
        "consent_given": True,
        "consent_given_at": "2026-10-22T10:00:00+06:00",
        "created_at": "2026-10-22T10:00:00+06:00",
        "updated_at": "2026-10-22T10:00:00+06:00",
        "is_active": is_active,
        **extra,
    }
    fake_db.store.setdefault("users", {})[uid] = doc
    return doc


def _seed_doctor(
    fake_db: FakeFirestore,
    uid: str = "doc-1",
    *,
    name: str = "Dr. Nasrin Akter",
    specialty: str = "medicine",
    verification_status: str = "approved",
    is_active: bool = True,
    language: str = "en",
    **extra: Any,
) -> dict[str, Any]:
    return _seed_user(
        fake_db,
        uid,
        role="doctor",
        name=name,
        language=language,
        is_active=is_active,
        specialty=specialty,
        verification_status=verification_status,
        bmdc_number="A-12345",
        city="Dhaka",
        area="Dhanmondi",
        chamber_address="Lab Aid Hospital",
        consultation_fee="800 BDT",
        **extra,
    )


def _seed_fcm_token(fake_db: FakeFirestore, uid: str) -> None:
    fake_db.store.setdefault("fcm_tokens", {})[uid] = {
        "user_id": uid,
        "tokens": [
            {
                "token": f"fcm-token-{uid}",
                "device_id": f"dev-{uid}",
                "platform": "android",
            }
        ],
    }


def _seed_appointment(
    fake_db: FakeFirestore,
    *,
    appt_id: str = "appt-1",
    patient_id: str = "pat-1",
    doctor_id: str = "doc-1",
    patient_name: str = "Rahela Begum",
    doctor_name: str = "Dr. Nasrin Akter",
    status: str = "confirmed",
    preferred_date: str = "2026-12-10",
    scheduled_at: str | None = "2026-12-10T10:00:00+06:00",
) -> dict[str, Any]:
    doc = {
        "id": appt_id,
        "patient_id": patient_id,
        "doctor_id": doctor_id,
        "patient_name": patient_name,
        "doctor_name": doctor_name,
        "specialty": "medicine",
        "specialty_other": None,
        "status": status,
        "preferred_date": preferred_date,
        "preferred_time": "morning",
        "scheduled_at": scheduled_at,
        "reason": "Routine follow-up",
        "allow_summary": False,
        "status_reason": None,
        "cancelled_by": None,
        "status_history": [
            {"status": "requested", "at": to_iso_dhaka(FIXED_NOW), "by": "patient"}
        ],
        "created_at": to_iso_dhaka(FIXED_NOW),
        "updated_at": to_iso_dhaka(FIXED_NOW),
    }
    fake_db.store.setdefault("appointments", {})[appt_id] = doc
    return doc


def _seed_active_medicine(
    fake_db: FakeFirestore,
    *,
    uid: str = "pat-1",
    med_id: str = "med-existing-1",
    name: str = "Metformin",
    dose: str = "500mg",
    is_active: bool = True,
) -> dict[str, Any]:
    doc = {
        "id": med_id,
        "name": name,
        "dose": dose,
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "instructions": "After meals",
        "prescribed_by": "self",
        "start_date": TODAY_STR,
        "end_date": None,
        "is_active": is_active,
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=3)),
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(days=3)),
    }
    fake_db.store.setdefault(f"users/{uid}/medicines", {})[med_id] = doc
    return doc


@contextmanager
def _as_user(
    test_app: Any,
    uid: str,
    now: datetime = FIXED_NOW,
) -> Iterator[None]:
    test_app.dependency_overrides[appointment_get_now] = lambda: now
    test_app.dependency_overrides[prescription_get_now] = lambda: now
    test_app.dependency_overrides[chat_get_now] = lambda: now
    test_app.dependency_overrides[medicine_get_now] = lambda: now
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": uid, "email": f"{uid}@example.com"},
        ):
            yield
    finally:
        test_app.dependency_overrides.pop(appointment_get_now, None)
        test_app.dependency_overrides.pop(prescription_get_now, None)
        test_app.dependency_overrides.pop(chat_get_now, None)
        test_app.dependency_overrides.pop(medicine_get_now, None)


def _headers(uid: str) -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


# 1. test_doctor_creates_prescription_for_confirmed_appointment
def test_doctor_creates_prescription_for_confirmed_appointment(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", name="Rahela Begum")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter")
    _seed_appointment(fake_db, appt_id="appt-confirmed", status="confirmed")
    _seed_appointment(fake_db, appt_id="appt-completed", status="completed")

    payload = {
        "items": [
            {
                "medicine_name": "Amlodipine",
                "dose_text": "5mg",
                "times": ["08:00"],
                "instructions": "Before breakfast",
                "duration_days": 30,
            },
            {
                "medicine_name": "Atorvastatin",
                "times": "0+0+1",
                "end_date": "2026-12-20",
            },
        ],
        "doctor_note": "Monitor blood pressure daily.",
    }

    with _as_user(test_app, "doc-1", FIXED_NOW):
        res1 = client.post(
            "/appointments/appt-confirmed/prescriptions",
            json=payload,
            headers=_headers("doc-1"),
        )
        assert res1.status_code == 201
        body1 = res1.json()
        assert body1["status"] == "sent"
        assert body1["appointment_id"] == "appt-confirmed"
        assert body1["doctor_name"] == "Dr. Nasrin Akter"
        assert body1["appointment_date"] == "2026-12-10"
        assert len(body1["items"]) == 2
        assert body1["items"][0]["id"] == "item-1"
        assert body1["items"][1]["resolved_times"] == ["21:00"]
        assert body1["doctor_note"] == "Monitor blood pressure daily."

        res2 = client.post(
            "/appointments/appt-completed/prescriptions",
            json={
                "items": [
                    {"medicine_name": "Losartan", "times": ["09:00"]}
                ]
            },
            headers=_headers("doc-1"),
        )
        assert res2.status_code == 201
        assert res2.json()["status"] == "sent"

        list_res = client.get("/prescriptions", headers=_headers("doc-1"))
        assert list_res.status_code == 200
        assert len(list_res.json()["prescriptions"]) == 2


# 2. test_not_for_requested_or_cancelled_appointment
def test_not_for_requested_or_cancelled_appointment(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-req", status="requested")
    _seed_appointment(fake_db, appt_id="appt-can", status="cancelled")
    _seed_appointment(fake_db, appt_id="appt-rej", status="rejected")
    _seed_appointment(
        fake_db,
        appt_id="appt-exp",
        status="requested",
        preferred_date="2026-12-01",
        scheduled_at=None,
    )

    body = {"items": [{"medicine_name": "Amlodipine", "times": ["08:00"]}]}
    with _as_user(test_app, "doc-1", FIXED_NOW):
        for appt_id in ("appt-req", "appt-can", "appt-rej", "appt-exp"):
            res = client.post(
                f"/appointments/{appt_id}/prescriptions",
                json=body,
                headers=_headers("doc-1"),
            )
            assert res.status_code == 409
            assert res.json()["error"]["code"] == "INVALID_TRANSITION"


# 3. test_other_doctor_403
def test_other_doctor_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter")
    _seed_doctor(fake_db, "doc-2", name="Dr. Karim")
    _seed_appointment(fake_db, appt_id="appt-1", doctor_id="doc-1", status="confirmed")

    with _as_user(test_app, "doc-2", FIXED_NOW):
        res = client.post(
            "/appointments/appt-1/prescriptions",
            json={"items": [{"medicine_name": "Amlodipine", "times": ["08:00"]}]},
            headers=_headers("doc-2"),
        )
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"


# 4. test_max_10_items
def test_max_10_items(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")

    ten_items = [
        {"medicine_name": f"Med-{i}", "times": ["08:00"]}
        for i in range(1, 11)
    ]
    eleven_items = ten_items + [{"medicine_name": "Med-11", "times": ["08:00"]}]

    with _as_user(test_app, "doc-1", FIXED_NOW):
        ok_res = client.post(
            "/appointments/appt-1/prescriptions",
            json={"items": ten_items, "doctor_note": "x" * 500},
            headers=_headers("doc-1"),
        )
        assert ok_res.status_code == 201

        bad_11 = client.post(
            "/appointments/appt-1/prescriptions",
            json={"items": eleven_items},
            headers=_headers("doc-1"),
        )
        assert bad_11.status_code == 422

        bad_0 = client.post(
            "/appointments/appt-1/prescriptions",
            json={"items": []},
            headers=_headers("doc-1"),
        )
        assert bad_0.status_code == 422

        bad_note = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [{"medicine_name": "Med-1", "times": ["08:00"]}],
                "doctor_note": "x" * 501,
            },
            headers=_headers("doc-1"),
        )
        assert bad_note.status_code == 422


# 5. test_patient_confirm_adds_medicines_via_service
def test_patient_confirm_adds_medicines_via_service(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", name="Rahela Begum")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")

    with _as_user(test_app, "doc-1", FIXED_NOW):
        create_res = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [
                    {
                        "medicine_name": "Amlodipine",
                        "dose_text": "5mg",
                        "times": ["08:00", "20:00"],
                        "instructions": "After meals",
                        "duration_days": 7,
                    },
                    {
                        "medicine_name": "Napa",
                        "times": "1+0+1",
                    },
                ],
                "doctor_note": "Take regularly",
            },
            headers=_headers("doc-1"),
        )
        assert create_res.status_code == 201
        rx_id = create_res.json()["id"]

    with patch.object(
        MedicineService,
        "create_medicine",
        wraps=MedicineService().create_medicine,
    ) as spy_create:
        with _as_user(test_app, "pat-1", FIXED_NOW):
            confirm_res = client.post(
                f"/prescriptions/{rx_id}/confirm",
                headers=_headers("pat-1"),
            )
        assert confirm_res.status_code == 200
        body = confirm_res.json()
        assert body["status"] == "confirmed"
        assert len(body["added"]) == 2
        assert body["skipped"] == []
        assert spy_create.call_count == 2

    # Medicines, today's dose logs, and daily summary created via MedicineService
    meds = fake_db.store.get("users/pat-1/medicines", {})
    assert len(meds) == 2
    amlo = next(m for m in meds.values() if m["name"] == "Amlodipine")
    assert amlo["dose"] == "5mg"
    assert amlo["times"] == ["08:00", "20:00"]
    assert amlo["prescribed_by"] == "Dr. Nasrin Akter"
    assert amlo["start_date"] == TODAY_STR
    assert amlo["end_date"] == "2026-12-14"

    doses = fake_db.store.get("users/pat-1/dose_logs", {})
    assert len(doses) == 4  # 2 times for Amlodipine + 2 times for Napa (1+0+1 -> 08:00, 20:00)
    assert f"users/pat-1/daily_summaries" in fake_db.store


# 6. test_selected_items_only
def test_selected_items_only(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [
                    {"medicine_name": "Amlodipine", "dose_text": "5mg", "times": ["08:00"]},
                    {"medicine_name": "Losartan", "dose_text": "50mg", "times": ["20:00"]},
                ]
            },
            headers=_headers("doc-1"),
        ).json()["id"]

    with _as_user(test_app, "pat-1", FIXED_NOW):
        res = client.post(
            f"/prescriptions/{rx_id}/confirm",
            json={"selected_item_ids": ["item-2"]},
            headers=_headers("pat-1"),
        )
    assert res.status_code == 200
    body = res.json()
    assert body["selected_item_ids"] == ["item-2"]
    assert [a["medicine_name"] for a in body["added"]] == ["Losartan"]
    meds = list(fake_db.store.get("users/pat-1/medicines", {}).values())
    assert [m["name"] for m in meds] == ["Losartan"]


# 7. test_duplicate_skipped
def test_duplicate_skipped(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")
    _seed_active_medicine(fake_db, uid="pat-1", med_id="med-1", name="Metformin", is_active=True)
    _seed_active_medicine(fake_db, uid="pat-1", med_id="med-2", name="Atorvastatin", is_active=False)

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [
                    {"medicine_name": "  metformin ", "dose_text": "500mg", "times": ["08:00"]},
                    {"medicine_name": "Atorvastatin", "dose_text": "10mg", "times": ["21:00"]},
                ]
            },
            headers=_headers("doc-1"),
        ).json()["id"]

    with _as_user(test_app, "pat-1", FIXED_NOW):
        res = client.post(
            f"/prescriptions/{rx_id}/confirm",
            headers=_headers("pat-1"),
        )
    assert res.status_code == 200
    body = res.json()
    assert [a["medicine_name"] for a in body["added"]] == ["Atorvastatin"]
    assert len(body["skipped"]) == 1
    assert body["skipped"][0]["item_id"] == "item-1"
    assert body["skipped"][0]["status"] == "skipped_duplicate"
    assert body["skipped"][0]["reason"]


# 8. test_confirm_idempotent
def test_confirm_idempotent(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_fcm_token(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")

    channel = RecordingChannel()
    set_notification_service(NotificationService(channels=[channel]))

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [
                    {"medicine_name": "Amlodipine", "dose_text": "5mg", "times": ["08:00"]}
                ]
            },
            headers=_headers("doc-1"),
        ).json()["id"]

    channel.sent.clear()
    with _as_user(test_app, "pat-1", FIXED_NOW):
        first = client.post(f"/prescriptions/{rx_id}/confirm", headers=_headers("pat-1"))
        assert first.status_code == 200
        with patch.object(
            MedicineService, "create_medicine", new_callable=AsyncMock
        ) as mock_create:
            second = client.post(
                f"/prescriptions/{rx_id}/confirm", headers=_headers("pat-1")
            )
            assert second.status_code == 200
            assert second.json() == first.json()
            mock_create.assert_not_called()

    # Only 1 push sent to doctor for the initial confirmation
    assert len(channel.sent) == 1
    assert len(fake_db.store.get("users/pat-1/medicines", {})) == 1


# 9. test_decline
def test_decline(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_fcm_token(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")

    channel = RecordingChannel()
    set_notification_service(NotificationService(channels=[channel]))

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={"items": [{"medicine_name": "Amlodipine", "times": ["08:00"]}]},
            headers=_headers("doc-1"),
        ).json()["id"]

    channel.sent.clear()
    with _as_user(test_app, "pat-1", FIXED_NOW):
        dec = client.post(f"/prescriptions/{rx_id}/decline", headers=_headers("pat-1"))
        assert dec.status_code == 200
        assert dec.json()["status"] == "declined"

        # Confirming after decline is rejected
        conf = client.post(f"/prescriptions/{rx_id}/confirm", headers=_headers("pat-1"))
        assert conf.status_code == 409

    assert fake_db.store.get("users/pat-1/medicines", {}) == {}
    assert len(channel.sent) == 1
    assert channel.sent[0][0] == "doc-1"


# 10. test_doctor_cannot_add_medicines_directly
def test_doctor_cannot_add_medicines_directly(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")

    with _as_user(test_app, "doc-1", FIXED_NOW):
        direct_add = client.post(
            "/medicines",
            json={
                "name": "Amlodipine",
                "dose": "5mg",
                "frequency": "once",
                "times": ["08:00"],
            },
            headers=_headers("doc-1"),
        )
        assert direct_add.status_code == 403

        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={"items": [{"medicine_name": "Amlodipine", "times": ["08:00"]}]},
            headers=_headers("doc-1"),
        ).json()["id"]

        assert fake_db.store.get("users/pat-1/medicines", {}) == {}

        doc_confirm = client.post(
            f"/prescriptions/{rx_id}/confirm",
            headers=_headers("doc-1"),
        )
        assert doc_confirm.status_code == 403


# 11. test_other_patient_cannot_confirm
def test_other_patient_cannot_confirm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", name="Patient One")
    _seed_user(fake_db, "pat-2", role="patient", name="Patient Two")
    _seed_doctor(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", patient_id="pat-1", status="confirmed")

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={"items": [{"medicine_name": "Amlodipine", "times": ["08:00"]}]},
            headers=_headers("doc-1"),
        ).json()["id"]

    with _as_user(test_app, "pat-2", FIXED_NOW):
        assert (
            client.get(f"/prescriptions/{rx_id}", headers=_headers("pat-2")).status_code
            == 403
        )
        assert (
            client.post(
                f"/prescriptions/{rx_id}/confirm", headers=_headers("pat-2")
            ).status_code
            == 403
        )
        assert (
            client.post(
                f"/prescriptions/{rx_id}/decline", headers=_headers("pat-2")
            ).status_code
            == 403
        )


# 12. test_review_has_interaction_notes_verified_only
def test_review_has_interaction_notes_verified_only(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    monkeypatch: Any,
) -> None:
    monkeypatch.setenv("APP_ENV", "development")
    from app.core.config import get_settings

    get_settings.cache_clear()

    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")
    _seed_active_medicine(fake_db, uid="pat-1", med_id="med-1", name="Warfarin")
    _seed_active_medicine(fake_db, uid="pat-1", med_id="med-2", name="Metformin")

    set_interaction_entries_provider(
        lambda: [
            {
                "drug_a": "Aspirin",
                "drug_b": "Warfarin",
                "severity": "avoid",
                "note_en": "Increased bleeding risk when taken together.",
                "note_bn": "একসাথে খেলে রক্তপাতের ঝুঁকি বাড়ে।",
                "source": "Verified Clinical Reference",
                "verified": True,
            },
            {
                "drug_a": "Aspirin",
                "drug_b": "Metformin",
                "severity": "caution",
                "note_en": "UNVERIFIED PLACEHOLDER NOTE",
                "source": "EXAMPLE_DO_NOT_USE",
                "verified": False,
            },
        ]
    )

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [
                    {"medicine_name": "Aspirin", "dose_text": "75mg", "times": ["08:00"]}
                ]
            },
            headers=_headers("doc-1"),
        ).json()["id"]

    with _as_user(test_app, "pat-1", FIXED_NOW):
        review = client.get(f"/prescriptions/{rx_id}", headers=_headers("pat-1"))
    assert review.status_code == 200
    body = review.json()
    notes = body["interaction_notes"]
    assert len(notes) == 1
    assert notes[0]["medicine_name"] == "Aspirin"
    assert notes[0]["active_medicine_name"] == "Warfarin"
    assert "bleeding" in notes[0]["note"].lower()
    assert "UNVERIFIED" not in str(body)
    assert body["interaction_advice"] == INTERACTION_DISCLAIMER_EN
    assert "does not mean it is safe" in body["interaction_advice"].lower()
    assert "is safe" not in str(notes).lower()


# 13. test_review_has_disclaimer
def test_review_has_disclaimer(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter")
    _seed_appointment(
        fake_db,
        appt_id="appt-1",
        status="confirmed",
        scheduled_at="2026-12-12T10:30:00+06:00",
    )

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_id = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [
                    {"medicine_name": "Amlodipine", "dose_text": "5mg", "times": ["08:00"]}
                ],
                "doctor_note": "Check BP in morning.",
            },
            headers=_headers("doc-1"),
        ).json()["id"]

    with _as_user(test_app, "pat-1", FIXED_NOW):
        res = client.get(f"/prescriptions/{rx_id}", headers=_headers("pat-1"))
    assert res.status_code == 200
    body = res.json()
    assert body["doctor_name"] == "Dr. Nasrin Akter"
    assert body["appointment_date"] == "2026-12-12"
    assert len(body["items"]) == 1
    assert body["doctor_note"] == "Check BP in morning."
    assert body["interaction_advice"] == INTERACTION_DISCLAIMER_EN
    assert body["disclaimer"] == PRESCRIPTION_DISCLAIMER_EN


# 14. test_push_has_no_medicine_names
def test_push_has_no_medicine_names(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1", language="en")
    _seed_fcm_token(fake_db, "pat-1")
    _seed_fcm_token(fake_db, "doc-1")
    _seed_appointment(fake_db, appt_id="appt-1", status="confirmed")
    _seed_appointment(fake_db, appt_id="appt-2", status="confirmed")

    channel = RecordingChannel()
    set_notification_service(NotificationService(channels=[channel]))

    secret_med_1 = "SuperSecretMedX"
    secret_med_2 = "AnotherSecretDrugY"
    secret_note = "SecretDoctorNoteZ"

    with _as_user(test_app, "doc-1", FIXED_NOW):
        rx_1 = client.post(
            "/appointments/appt-1/prescriptions",
            json={
                "items": [{"medicine_name": secret_med_1, "times": ["08:00"]}],
                "doctor_note": secret_note,
            },
            headers=_headers("doc-1"),
        ).json()["id"]
        rx_2 = client.post(
            "/appointments/appt-2/prescriptions",
            json={
                "items": [{"medicine_name": secret_med_2, "times": ["20:00"]}],
                "doctor_note": secret_note,
            },
            headers=_headers("doc-1"),
        ).json()["id"]

    with _as_user(test_app, "pat-1", FIXED_NOW):
        assert (
            client.post(f"/prescriptions/{rx_1}/confirm", headers=_headers("pat-1")).status_code
            == 200
        )
        assert (
            client.post(f"/prescriptions/{rx_2}/decline", headers=_headers("pat-1")).status_code
            == 200
        )

    assert len(channel.sent) == 4  # 2 sent -> patient, 1 confirm -> doctor, 1 decline -> doctor
    for _, msg in channel.sent:
        combined = f"{msg.title} {msg.body} {msg.data}"
        assert secret_med_1 not in combined
        assert secret_med_2 not in combined
        assert secret_note not in combined


# 15. test_request_appointment_tool_creates_pending_action_then_appointment
def test_request_appointment_tool_creates_pending_action_then_appointment(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", name="Rahela Begum", language="en")
    _seed_doctor(
        fake_db,
        "doc-1",
        name="Dr. Nasrin Akter",
        specialty="medicine",
        language="en",
    )
    _seed_fcm_token(fake_db, "doc-1")

    channel = RecordingChannel()
    set_notification_service(NotificationService(channels=[channel]))

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "search_doctors", "args": {"specialty": "medicine"}}],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "Dr. Nasrin Akter",
                        "preferred_date": "2026-12-12",
                        "preferred_time": "morning",
                        "reason": "High blood sugar follow-up",
                    },
                }
            ],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "pat-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Find a medicine doctor"},
            headers=_headers("pat-1"),
        )
        assert r1.status_code == 200
        session_id = r1.json()["session_id"]
        assert len(r1.json()["doctor_results"]) == 1

        r2 = client.post(
            "/chat/messages",
            json={
                "session_id": session_id,
                "message": "Book Dr. Nasrin Akter on 2026-12-12 morning for High blood sugar follow-up",
            },
            headers=_headers("pat-1"),
        )
        assert r2.status_code == 200
        card = r2.json()["pending_action"]
        assert card is not None
        assert card["title"] == "Request Appointment"
        field_map = {f["label"]: f["value"] for f in card["fields"]}
        assert field_map["Doctor"] == "Dr. Nasrin Akter"
        assert field_map["Specialty"] == "Medicine"
        assert field_map["Date"] == "2026-12-12"
        assert field_map["Time preference"] == "Morning"
        assert field_map["Reason"] == "High blood sugar follow-up"
        assert field_map["Health summary sharing"] == "Off"
        assert "Health summary sharing: Off" in card["warnings"]

        # Not yet created before confirmation
        assert fake_db.store.get("appointments", {}) == {}

        r3 = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("pat-1"),
        )
        assert r3.status_code == 200
        assert r3.json()["status"] == "confirmed"

    appts = list(fake_db.store.get("appointments", {}).values())
    assert len(appts) == 1
    assert appts[0]["doctor_id"] == "doc-1"
    assert appts[0]["patient_id"] == "pat-1"
    assert appts[0]["preferred_date"] == "2026-12-12"
    assert appts[0]["preferred_time"] == "morning"
    assert appts[0]["reason"] == "High blood sugar follow-up"
    assert appts[0]["allow_summary"] is False
    assert len(channel.sent) == 1
    assert channel.sent[0][0] == "doc-1"


# 16. test_tool_allow_summary_always_false
def test_tool_allow_summary_always_false(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    schema = pydantic_model_to_json_schema(RequestAppointmentArgs)
    assert "allow_summary" not in schema.get("properties", {})

    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "search_doctors", "args": {"specialty": "medicine"}}],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "first",
                        "preferred_date": "2026-12-12",
                        "reason": "Checkup",
                        "allow_summary": True,
                    },
                }
            ],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "pat-1", FIXED_NOW):
        r1 = client.post(
            "/chat/messages",
            json={"message": "Find medicine doctor"},
            headers=_headers("pat-1"),
        )
        sid = r1.json()["session_id"]

        r2 = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book the first doctor on 2026-12-12 for Checkup and share my summary"},
            headers=_headers("pat-1"),
        )
        card = r2.json()["pending_action"]
        assert card is not None
        assert "Health summary sharing: Off" in card["warnings"]

        r3 = client.post(
            f"/chat/actions/{card['id']}/confirm",
            headers=_headers("pat-1"),
        )
        assert r3.status_code == 200

    appts = list(fake_db.store.get("appointments", {}).values())
    assert len(appts) == 1
    assert appts[0]["allow_summary"] is False


# 17. test_tool_doctor_resolved_only_from_last_search
def test_tool_doctor_resolved_only_from_last_search(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1", name="Dr. Ayesha Rahman", specialty="medicine")
    _seed_doctor(fake_db, "doc-2", name="Dr. Bashir Uddin", specialty="medicine")
    _seed_doctor(fake_db, "doc-3", name="Dr. Champa Sen", specialty="cardiology")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            # Turn 1: search medicine -> [doc-1, doc-2]
            [{"name": "search_doctors", "args": {"specialty": "medicine"}}],
            # Turn 2: tries to book doc-3 (not in last search) -> asks instead of staging card
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "Dr. Champa Sen",
                        "preferred_date": "2026-12-12",
                        "reason": "Chest check",
                    },
                }
            ],
            # Turn 3: ordinal "the first doctor" -> resolves doc-1
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "the first doctor",
                        "preferred_date": "2026-12-12",
                        "reason": "Sugar check",
                    },
                }
            ],
            # Turn 4: new search in cardiology replaces session's last_doctor_ids -> [doc-3]
            [{"name": "search_doctors", "args": {"specialty": "cardiology"}}],
            # Turn 5: "the first doctor" now resolves to doc-3
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "the first doctor",
                        "preferred_date": "2026-12-13",
                        "reason": "BP check",
                    },
                }
            ],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "pat-1", FIXED_NOW):
        # No prior search in a brand new session -> asks
        # (Use a fresh LLM or check turn 2 after search)
        r1 = client.post(
            "/chat/messages",
            json={"message": "Find medicine doctors"},
            headers=_headers("pat-1"),
        )
        sid = r1.json()["session_id"]
        sess_doc = fake_db.store["users/pat-1/chat_sessions"][sid]
        assert sess_doc["last_doctor_ids"] == ["doc-1", "doc-2"]

        r2 = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book Dr. Champa Sen on 2026-12-12 for Chest check"},
            headers=_headers("pat-1"),
        )
        assert r2.status_code == 200
        assert r2.json()["pending_action"] is None
        assert "Dr. Ayesha Rahman" in r2.json()["assistant_message"]["content"]

        r3 = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book the first doctor on 2026-12-12 for Sugar check"},
            headers=_headers("pat-1"),
        )
        assert r3.status_code == 200
        c3 = r3.json()["pending_action"]
        assert c3 is not None
        assert next(f["value"] for f in c3["fields"] if f["label"] == "Doctor") == "Dr. Ayesha Rahman"

        r4 = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Actually find cardiology doctors"},
            headers=_headers("pat-1"),
        )
        assert r4.status_code == 200
        sess_doc = fake_db.store["users/pat-1/chat_sessions"][sid]
        assert sess_doc["last_doctor_ids"] == ["doc-3"]

        r5 = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book the first doctor on 2026-12-13 for BP check"},
            headers=_headers("pat-1"),
        )
        assert r5.status_code == 200
        c5 = r5.json()["pending_action"]
        assert c5 is not None
        assert next(f["value"] for f in c5["fields"] if f["label"] == "Doctor") == "Dr. Champa Sen"


# 18. test_tool_ambiguous_doctor_asks
def test_tool_ambiguous_doctor_asks(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1", name="Dr. Karim Ahmed", specialty="medicine")
    _seed_doctor(fake_db, "doc-2", name="Dr. Karim Hossain", specialty="medicine")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "search_doctors", "args": {"specialty": "medicine"}}],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "Dr. Karim",
                        "preferred_date": "2026-12-12",
                        "reason": "Fever",
                    },
                }
            ],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "Dr. Karim Ahmed",
                        "preferred_date": "2026-12-12",
                    },
                }
            ],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "pat-1", FIXED_NOW):
        sid = client.post(
            "/chat/messages",
            json={"message": "Find medicine doctors"},
            headers=_headers("pat-1"),
        ).json()["session_id"]

        ambig = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book Dr. Karim on 2026-12-12 for Fever"},
            headers=_headers("pat-1"),
        )
        assert ambig.status_code == 200
        assert ambig.json()["pending_action"] is None
        msg = ambig.json()["assistant_message"]["content"]
        assert "Dr. Karim Ahmed" in msg
        assert "Dr. Karim Hossain" in msg
        assert msg.count("?") == 1

        missing_reason = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book Dr. Karim Ahmed on 2026-12-12"},
            headers=_headers("pat-1"),
        )
        assert missing_reason.status_code == 200
        assert missing_reason.json()["pending_action"] is None
        assert missing_reason.json()["assistant_message"]["content"].count("?") == 1


# 19. test_tool_relative_date_converted_and_validated
def test_tool_relative_date_converted_and_validated(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    en_prompt = get_triage_system_prompt("en", now=FIXED_NOW)
    bn_prompt = get_triage_system_prompt("bn", now=FIXED_NOW)
    assert "2026-12-08" in en_prompt
    assert "Tuesday" in en_prompt
    assert "2026-12-08" in bn_prompt
    assert "মঙ্গলবার" in bn_prompt

    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter", specialty="medicine")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "search_doctors", "args": {"specialty": "medicine"}}],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "first",
                        "preferred_date": "কাল",
                        "reason": "Sugar check",
                    },
                }
            ],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "first",
                        "preferred_date": "next Sunday",
                        "reason": "Follow-up",
                    },
                }
            ],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "first",
                        "preferred_date": "2026-12-01",
                        "reason": "Past date",
                    },
                }
            ],
            [
                {
                    "name": "request_appointment",
                    "args": {
                        "doctor_ref": "first",
                        "preferred_date": "2027-04-01",
                        "reason": "Too far",
                    },
                }
            ],
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "pat-1", FIXED_NOW):
        sid = client.post(
            "/chat/messages",
            json={"message": "Find medicine doctor"},
            headers=_headers("pat-1"),
        ).json()["session_id"]

        # Verify LLM actually received Asia/Dhaka date & weekday in system_prompt
        assert "2026-12-08" in fake_llm.calls[0]["system_prompt"]
        assert "Tuesday" in fake_llm.calls[0]["system_prompt"]

        # "কাল" relative to 2026-12-08 -> 2026-12-09
        r_kal = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book first doctor tomorrow for Sugar check"},
            headers=_headers("pat-1"),
        )
        assert r_kal.status_code == 200
        c_kal = r_kal.json()["pending_action"]
        assert c_kal is not None
        assert next(f["value"] for f in c_kal["fields"] if f["label"] == "Date") == "2026-12-09"

        # "next Sunday" relative to Tuesday 2026-12-08 -> 2026-12-13
        r_sun = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book first doctor next Sunday for Follow-up"},
            headers=_headers("pat-1"),
        )
        assert r_sun.status_code == 200
        c_sun = r_sun.json()["pending_action"]
        assert c_sun is not None
        assert next(f["value"] for f in c_sun["fields"] if f["label"] == "Date") == "2026-12-13"

        # Past date rejected without staging card
        r_past = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book first doctor on 2026-12-01"},
            headers=_headers("pat-1"),
        )
        assert r_past.status_code == 200
        assert r_past.json()["pending_action"] is None

        # >60 days date rejected without staging card
        r_far = client.post(
            "/chat/messages",
            json={"session_id": sid, "message": "Book first doctor on 2027-04-01"},
            headers=_headers("pat-1"),
        )
        assert r_far.status_code == 200
        assert r_far.json()["pending_action"] is None


# 20. test_list_appointments_tool_read_no_card
def test_list_appointments_tool_read_no_card(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", language="en")
    _seed_user(fake_db, "pat-2", role="patient", language="en")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter")
    _seed_doctor(fake_db, "doc-2", name="Dr. Karim")
    _seed_appointment(
        fake_db,
        appt_id="appt-1",
        patient_id="pat-1",
        doctor_id="doc-1",
        doctor_name="Dr. Nasrin Akter",
        status="confirmed",
        preferred_date="2026-12-12",
    )
    _seed_appointment(
        fake_db,
        appt_id="appt-other",
        patient_id="pat-2",
        doctor_id="doc-2",
        doctor_name="Dr. Karim",
        status="confirmed",
        preferred_date="2026-12-13",
    )

    fake_llm = FakeLLMProvider(
        tool_responses=[[{"name": "list_appointments", "args": {}}]]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "pat-1", FIXED_NOW):
        res = client.post(
            "/chat/messages",
            json={"message": "Show my appointments"},
            headers=_headers("pat-1"),
        )
    assert res.status_code == 200
    body = res.json()
    assert body["pending_action"] is None
    assert body["agent"] == "doctor"
    content = body["assistant_message"]["content"]
    assert "Dr. Nasrin Akter" in content
    assert "2026-12-12" in content
    assert "Dr. Karim" not in content


# 21. test_guardian_cannot_use_tools
def test_guardian_cannot_use_tools(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "guardian-1", role="guardian", language="en")

    reg = get_tool_registry()
    guardian_tools = [t.name for t in reg.list_for_role("guardian")]
    assert guardian_tools == ["reply"]
    assert "request_appointment" not in guardian_tools
    assert "list_appointments" not in guardian_tools
    assert "search_doctors" not in guardian_tools

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        assert (
            client.post(
                "/chat/messages",
                json={"message": "Book an appointment"},
                headers=_headers("guardian-1"),
            ).status_code
            == 403
        )
        assert (
            client.get("/prescriptions", headers=_headers("guardian-1")).status_code
            == 403
        )
