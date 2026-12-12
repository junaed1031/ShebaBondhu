import asyncio
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from datetime import datetime, timedelta
import json
import logging
from pathlib import Path
import threading
from types import SimpleNamespace
from typing import Any, Iterator
from unittest.mock import patch

from fastapi.testclient import TestClient
from starlette.requests import Request

from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from app.core.errors import unhandled_exception_handler
from app.modules.appointment.repository import append_status_history
from app.modules.appointment.router import get_now as appointment_get_now
from app.modules.appointment.schemas import (
    AppointmentListResponse,
    to_patient_appointment_view,
)
from app.modules.notification.channels.base import NotificationChannel
from app.modules.notification.schemas import NotificationMessage
from app.modules.notification.service import (
    NotificationService,
    set_notification_service,
)
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 12, 8, 10, 0, 0, tzinfo=DHAKA_TZ)


class RecordingChannel(NotificationChannel):
    """Test NotificationChannel that records sent NotificationMessages."""

    def __init__(self, should_raise: bool = False) -> None:
        self.should_raise = should_raise
        self.sent: list[tuple[str, NotificationMessage]] = []

    async def send(self, recipient_id: str, message: NotificationMessage) -> bool:
        if self.should_raise:
            raise RuntimeError("Simulated FCM transport failure")
        self.sent.append((recipient_id, message))
        return True


def _seed_user(
    fake_db: FakeFirestore,
    uid: str,
    *,
    role: str = "patient",
    name: str = "Rahela Begum",
    language: str = "en",
    date_of_birth: str = "1964-03-15",
    gender: str = "female",
    is_active: bool = True,
    **extra: Any,
) -> dict[str, Any]:
    doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "name_lower": name.strip().lower(),
        "date_of_birth": date_of_birth,
        "gender": gender,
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


@contextmanager
def _as_user(
    test_app: Any,
    uid: str,
    now: datetime = FIXED_NOW,
) -> Iterator[None]:
    test_app.dependency_overrides[appointment_get_now] = lambda: now
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": uid, "email": f"{uid}@example.com"},
        ):
            yield
    finally:
        test_app.dependency_overrides.pop(appointment_get_now, None)


def _headers(uid: str) -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


def _create_appt(
    client: TestClient,
    test_app: Any,
    *,
    patient_id: str = "pat-1",
    doctor_id: str = "doc-1",
    preferred_date: str = "2026-12-12",
    preferred_time: str | None = "morning",
    reason: str = "High blood sugar checkup",
    allow_summary: bool = False,
    now: datetime = FIXED_NOW,
) -> Any:
    body: dict[str, Any] = {
        "doctor_id": doctor_id,
        "preferred_date": preferred_date,
        "reason": reason,
        "allow_summary": allow_summary,
    }
    if preferred_time is not None:
        body["preferred_time"] = preferred_time
    with _as_user(test_app, patient_id, now=now):
        return client.post("/appointments", json=body, headers=_headers(patient_id))


# 1. test_create_appointment
def test_create_appointment(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", name="Rahela Begum")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter", specialty="medicine")

    res = _create_appt(
        client,
        test_app,
        preferred_date="2026-12-10",
        preferred_time="14:30",
        reason="Follow up on diabetes medicines",
        allow_summary=True,
    )
    assert res.status_code == 201
    data = res.json()
    assert data["id"].startswith("appt-")
    assert data["doctor_id"] == "doc-1"
    assert data["doctor_name"] == "Dr. Nasrin Akter"
    assert data["specialty"] == "medicine"
    assert data["specialty_name"] == "Medicine"
    assert data["status"] == "requested"
    assert data["preferred_date"] == "2026-12-10"
    assert data["preferred_time"] == "14:30"
    assert data["scheduled_at"] is None
    assert data["reason"] == "Follow up on diabetes medicines"
    assert data["allow_summary"] is True

    stored = fake_db.store["appointments"][data["id"]]
    assert stored["patient_name"] == "Rahela Begum"
    assert stored["doctor_name"] == "Dr. Nasrin Akter"
    assert len(stored["status_history"]) == 1
    assert stored["status_history"][0]["status"] == "requested"
    assert stored["status_history"][0]["by"] == "patient"

    # Default allow_summary is False and preferred_time optional
    _seed_doctor(fake_db, "doc-2", name="Dr. Karim")
    res2 = _create_appt(
        client,
        test_app,
        doctor_id="doc-2",
        preferred_date="2026-12-11",
        preferred_time=None,
        reason="General checkup",
        allow_summary=False,
    )
    assert res2.status_code == 201
    assert res2.json()["allow_summary"] is False
    assert res2.json()["preferred_time"] is None


# 2. test_only_approved_doctor_accepted
def test_only_approved_doctor_accepted(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-pending", verification_status="pending", is_active=True)
    _seed_doctor(fake_db, "doc-rejected", verification_status="rejected", is_active=True)
    _seed_doctor(fake_db, "doc-inactive", verification_status="approved", is_active=False)
    _seed_user(fake_db, "pat-2", role="patient")

    for bad_doctor_id in ("doc-pending", "doc-rejected", "doc-inactive", "pat-2", "nonexistent"):
        res = _create_appt(client, test_app, doctor_id=bad_doctor_id)
        assert res.status_code == 404
        assert res.json()["error"]["code"] == "NOT_FOUND"


# 3. test_past_date_rejected
def test_past_date_rejected(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    res = _create_appt(
        client,
        test_app,
        preferred_date="2026-12-07",  # FIXED_NOW is 2026-12-08
        now=FIXED_NOW,
    )
    assert res.status_code == 422
    assert res.json()["error"]["code"] == "VALIDATION_ERROR"


# 4. test_date_more_than_60_days_rejected
def test_date_more_than_60_days_rejected(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    max_allowed = (FIXED_NOW.date() + timedelta(days=60)).isoformat()
    too_far = (FIXED_NOW.date() + timedelta(days=61)).isoformat()

    res_too_far = _create_appt(client, test_app, preferred_date=too_far, now=FIXED_NOW)
    assert res_too_far.status_code == 422
    assert res_too_far.json()["error"]["code"] == "VALIDATION_ERROR"

    res_ok = _create_appt(client, test_app, preferred_date=max_allowed, now=FIXED_NOW)
    assert res_ok.status_code == 201


# 5. test_reason_required_and_max_length
def test_reason_required_and_max_length(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    with _as_user(test_app, "pat-1"):
        r_missing = client.post(
            "/appointments",
            json={"doctor_id": "doc-1", "preferred_date": "2026-12-10"},
            headers=_headers("pat-1"),
        )
        assert r_missing.status_code == 422

        r_blank = client.post(
            "/appointments",
            json={"doctor_id": "doc-1", "preferred_date": "2026-12-10", "reason": "   "},
            headers=_headers("pat-1"),
        )
        assert r_blank.status_code == 422

        r_long = client.post(
            "/appointments",
            json={
                "doctor_id": "doc-1",
                "preferred_date": "2026-12-10",
                "reason": "x" * 301,
            },
            headers=_headers("pat-1"),
        )
        assert r_long.status_code == 422

        r_exact = client.post(
            "/appointments",
            json={
                "doctor_id": "doc-1",
                "preferred_date": "2026-12-10",
                "reason": "x" * 300,
            },
            headers=_headers("pat-1"),
        )
        assert r_exact.status_code == 201


# 6. test_open_limit_3
def test_open_limit_3(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    for idx in range(1, 5):
        _seed_doctor(fake_db, f"doc-{idx}", name=f"Dr. {idx}")

    for idx in range(1, 4):
        res = _create_appt(client, test_app, doctor_id=f"doc-{idx}")
        assert res.status_code == 201

    # Confirm one (still open -> counts toward 3)
    first_id = next(iter(fake_db.store["appointments"].keys()))
    with _as_user(test_app, "doc-1"):
        c_res = client.post(f"/appointments/{first_id}/confirm", headers=_headers("doc-1"))
        assert c_res.status_code == 200

    res_4th = _create_appt(client, test_app, doctor_id="doc-4")
    assert res_4th.status_code == 409
    assert res_4th.json()["error"]["code"] == "APPOINTMENT_LIMIT_REACHED"

    # Cancel one -> slot frees up
    with _as_user(test_app, "pat-1"):
        cancel_res = client.post(
            f"/appointments/{first_id}/cancel",
            headers=_headers("pat-1"),
        )
        assert cancel_res.status_code == 200

    res_ok = _create_appt(client, test_app, doctor_id="doc-4")
    assert res_ok.status_code == 201


# 7. test_one_open_per_doctor_pair
def test_one_open_per_doctor_pair(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    r1 = _create_appt(client, test_app, doctor_id="doc-1", preferred_date="2026-12-10")
    assert r1.status_code == 201
    appt_id = r1.json()["id"]

    r_dup = _create_appt(client, test_app, doctor_id="doc-1", preferred_date="2026-12-11")
    assert r_dup.status_code == 409
    assert r_dup.json()["error"]["code"] == "DUPLICATE_OPEN_APPOINTMENT"

    # Rejecting the open one allows a new request to the same doctor
    with _as_user(test_app, "doc-1"):
        rej = client.post(f"/appointments/{appt_id}/reject", headers=_headers("doc-1"))
        assert rej.status_code == 200

    r_after = _create_appt(client, test_app, doctor_id="doc-1", preferred_date="2026-12-12")
    assert r_after.status_code == 201


# 8. test_confirm_by_doctor
def test_confirm_by_doctor(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    # Default scheduled_at from preferred_date + preferred_time window ('afternoon' -> 15:00)
    r1 = _create_appt(
        client,
        test_app,
        preferred_date="2026-12-12",
        preferred_time="afternoon",
    )
    appt1_id = r1.json()["id"]

    with _as_user(test_app, "doc-1"):
        c1 = client.post(f"/appointments/{appt1_id}/confirm", headers=_headers("doc-1"))
    assert c1.status_code == 200
    assert c1.json()["status"] == "confirmed"
    assert c1.json()["scheduled_at"] == "2026-12-12T15:00:00+06:00"

    # Explicit scheduled_at
    _seed_doctor(fake_db, "doc-2", name="Dr. Two")
    r2 = _create_appt(
        client,
        test_app,
        doctor_id="doc-2",
        preferred_date="2026-12-12",
        preferred_time="morning",
    )
    appt2_id = r2.json()["id"]
    with _as_user(test_app, "doc-2"):
        c2 = client.post(
            f"/appointments/{appt2_id}/confirm",
            json={"scheduled_at": "2026-12-13T11:15:00+06:00"},
            headers=_headers("doc-2"),
        )
    assert c2.status_code == 200
    assert c2.json()["scheduled_at"] == "2026-12-13T11:15:00+06:00"

    # Verify status_history cap at 10
    hist = fake_db.store["appointments"][appt1_id]["status_history"]
    assert [e["status"] for e in hist] == ["requested", "confirmed"]
    capped = list(hist)
    for i in range(12):
        capped = append_status_history(capped, status=f"s{i}", at="2026-12-08T10:00:00+06:00", by="doctor")
    assert len(capped) == 10


# 9. test_confirm_by_other_doctor_403
def test_confirm_by_other_doctor_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_doctor(fake_db, "doc-2", name="Dr. Other")

    appt_id = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]

    with _as_user(test_app, "doc-2"):
        res = client.post(f"/appointments/{appt_id}/confirm", headers=_headers("doc-2"))
    assert res.status_code == 403
    assert res.json()["error"]["code"] == "FORBIDDEN"


# 10. test_pending_doctor_cannot_confirm
def test_pending_doctor_cannot_confirm(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")

    appt_id = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]

    # Doctor loses approved status before confirming
    fake_db.store["users"]["doc-1"]["verification_status"] = "pending"

    with _as_user(test_app, "doc-1"):
        res = client.post(f"/appointments/{appt_id}/confirm", headers=_headers("doc-1"))
    assert res.status_code == 403
    assert res.json()["error"]["code"] == "FORBIDDEN"


# 11. test_scheduled_in_past_rejected
def test_scheduled_in_past_rejected(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(client, test_app, preferred_date="2026-12-08", preferred_time="08:00").json()["id"]

    with _as_user(test_app, "doc-1", now=FIXED_NOW):
        # Default time 08:00 is before FIXED_NOW (10:00)
        res_default = client.post(
            f"/appointments/{appt_id}/confirm",
            headers=_headers("doc-1"),
        )
        assert res_default.status_code == 422
        assert res_default.json()["error"]["code"] == "VALIDATION_ERROR"

        # Explicit past scheduled_at
        res_explicit = client.post(
            f"/appointments/{appt_id}/confirm",
            json={"scheduled_at": "2026-12-08T09:30:00+06:00"},
            headers=_headers("doc-1"),
        )
        assert res_explicit.status_code == 422
        assert res_explicit.json()["error"]["code"] == "VALIDATION_ERROR"


# 12. test_reject
def test_reject(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_doctor(fake_db, "doc-other", name="Dr. Other")

    appt_id = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]

    with _as_user(test_app, "doc-other"):
        r_other = client.post(f"/appointments/{appt_id}/reject", headers=_headers("doc-other"))
        assert r_other.status_code == 403

    with _as_user(test_app, "doc-1"):
        r_ok = client.post(
            f"/appointments/{appt_id}/reject",
            json={"reason": "Clinic closed on that day"},
            headers=_headers("doc-1"),
        )
    assert r_ok.status_code == 200
    assert r_ok.json()["status"] == "rejected"
    assert r_ok.json()["status_reason"] == "Clinic closed on that day"


# 13. test_patient_cancel_requested
def test_patient_cancel_requested(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_user(fake_db, "pat-other", role="patient")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]

    # Doctor cannot cancel a requested appointment (must use reject)
    with _as_user(test_app, "doc-1"):
        r_doc = client.post(f"/appointments/{appt_id}/cancel", headers=_headers("doc-1"))
        assert r_doc.status_code == 409
        assert r_doc.json()["error"]["code"] == "INVALID_TRANSITION"

    # Another patient cannot cancel
    with _as_user(test_app, "pat-other"):
        r_other = client.post(f"/appointments/{appt_id}/cancel", headers=_headers("pat-other"))
        assert r_other.status_code == 403

    # Owning patient cancels requested appointment
    with _as_user(test_app, "pat-1"):
        r_ok = client.post(
            f"/appointments/{appt_id}/cancel",
            json={"reason": "Feeling better"},
            headers=_headers("pat-1"),
        )
    assert r_ok.status_code == 200
    assert r_ok.json()["status"] == "cancelled"
    assert r_ok.json()["cancelled_by"] == "patient"
    assert r_ok.json()["status_reason"] == "Feeling better"


# 14. test_cancel_confirmed_by_either_side
def test_cancel_confirmed_by_either_side(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_doctor(fake_db, "doc-2", name="Dr. Two")

    appt1 = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]
    appt2 = _create_appt(client, test_app, doctor_id="doc-2").json()["id"]

    with _as_user(test_app, "doc-1"):
        assert client.post(f"/appointments/{appt1}/confirm", headers=_headers("doc-1")).status_code == 200
    with _as_user(test_app, "doc-2"):
        assert client.post(f"/appointments/{appt2}/confirm", headers=_headers("doc-2")).status_code == 200

    # Patient cancels appt1
    with _as_user(test_app, "pat-1"):
        r_p = client.post(
            f"/appointments/{appt1}/cancel",
            json={"reason": "Travel conflict"},
            headers=_headers("pat-1"),
        )
    assert r_p.status_code == 200
    assert r_p.json()["status"] == "cancelled"
    assert r_p.json()["cancelled_by"] == "patient"

    # Doctor cancels appt2
    with _as_user(test_app, "doc-2"):
        r_d = client.post(
            f"/appointments/{appt2}/cancel",
            json={"reason": "Emergency surgery"},
            headers=_headers("doc-2"),
        )
    assert r_d.status_code == 200
    assert r_d.json()["status"] == "cancelled"
    assert r_d.json()["cancelled_by"] == "doctor"


# 15. test_complete_only_after_scheduled_time
def test_complete_only_after_scheduled_time(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(client, test_app, preferred_date="2026-12-10").json()["id"]
    scheduled_iso = "2026-12-10T10:00:00+06:00"

    with _as_user(test_app, "doc-1", now=FIXED_NOW):
        assert (
            client.post(
                f"/appointments/{appt_id}/confirm",
                json={"scheduled_at": scheduled_iso},
                headers=_headers("doc-1"),
            ).status_code
            == 200
        )

        # Before scheduled_at -> 409 INVALID_TRANSITION
        r_early = client.post(
            f"/appointments/{appt_id}/complete",
            headers=_headers("doc-1"),
        )
        assert r_early.status_code == 409
        assert r_early.json()["error"]["code"] == "INVALID_TRANSITION"
        assert r_early.json()["error"]["details"]["current_status"] == "confirmed"

    # At or after scheduled_at -> 200 completed
    after_time = datetime(2026, 12, 10, 10, 30, 0, tzinfo=DHAKA_TZ)
    with _as_user(test_app, "doc-1", now=after_time):
        r_ok = client.post(
            f"/appointments/{appt_id}/complete",
            headers=_headers("doc-1"),
        )
    assert r_ok.status_code == 200
    assert r_ok.json()["status"] == "completed"


# 16. test_invalid_transitions_409_for_every_terminal_state
def test_invalid_transitions_409_for_every_terminal_state(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_doctor(fake_db, "doc-2", name="Dr. Two")
    _seed_doctor(fake_db, "doc-3", name="Dr. Three")

    # 1) rejected
    id_rej = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]
    with _as_user(test_app, "doc-1"):
        assert client.post(f"/appointments/{id_rej}/reject", headers=_headers("doc-1")).status_code == 200

    # 2) cancelled
    id_can = _create_appt(client, test_app, doctor_id="doc-2").json()["id"]
    with _as_user(test_app, "pat-1"):
        assert client.post(f"/appointments/{id_can}/cancel", headers=_headers("pat-1")).status_code == 200

    # 3) completed
    id_comp = _create_appt(client, test_app, doctor_id="doc-3", preferred_date="2026-12-10").json()["id"]
    with _as_user(test_app, "doc-3", now=FIXED_NOW):
        assert (
            client.post(
                f"/appointments/{id_comp}/confirm",
                json={"scheduled_at": "2026-12-10T09:00:00+06:00"},
                headers=_headers("doc-3"),
            ).status_code
            == 200
        )
    with _as_user(test_app, "doc-3", now=datetime(2026, 12, 10, 10, 0, tzinfo=DHAKA_TZ)):
        assert client.post(f"/appointments/{id_comp}/complete", headers=_headers("doc-3")).status_code == 200

    # 4) expired (computed on read after preferred_date passes)
    _seed_doctor(fake_db, "doc-4", name="Dr. Four")
    id_exp = _create_appt(client, test_app, doctor_id="doc-4", preferred_date="2026-12-08").json()["id"]
    later_now = datetime(2026, 12, 9, 10, 0, tzinfo=DHAKA_TZ)

    cases = [
        (id_rej, "doc-1", "rejected", FIXED_NOW),
        (id_can, "doc-2", "cancelled", FIXED_NOW),
        (id_comp, "doc-3", "completed", datetime(2026, 12, 10, 10, 0, tzinfo=DHAKA_TZ)),
        (id_exp, "doc-4", "expired", later_now),
    ]
    for appt_id, doc_id, expected_state, check_now in cases:
        for action in ("confirm", "reject", "cancel", "complete"):
            with _as_user(test_app, doc_id, now=check_now):
                res = client.post(f"/appointments/{appt_id}/{action}", headers=_headers(doc_id))
            assert res.status_code == 409
            assert res.json()["error"]["code"] == "INVALID_TRANSITION"
            assert res.json()["error"]["details"]["current_status"] == expected_state

        with _as_user(test_app, "pat-1", now=check_now):
            res_p = client.post(f"/appointments/{appt_id}/cancel", headers=_headers("pat-1"))
        assert res_p.status_code == 409
        assert res_p.json()["error"]["code"] == "INVALID_TRANSITION"
        assert res_p.json()["error"]["details"]["current_status"] == expected_state


# 17. test_double_confirm_idempotent_or_409
def test_double_confirm_idempotent_or_409(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]

    with _as_user(test_app, "doc-1"):
        r1 = client.post(f"/appointments/{appt_id}/confirm", headers=_headers("doc-1"))
        assert r1.status_code == 200
        r2 = client.post(f"/appointments/{appt_id}/confirm", headers=_headers("doc-1"))
        assert r2.status_code == 409
        assert r2.json()["error"]["code"] == "INVALID_TRANSITION"
        assert r2.json()["error"]["details"]["current_status"] == "confirmed"


# 18. test_expired_computed
def test_expired_computed(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(
        client,
        test_app,
        doctor_id="doc-1",
        preferred_date="2026-12-08",
        now=FIXED_NOW,
    ).json()["id"]

    # Same day -> still requested
    with _as_user(test_app, "pat-1", now=datetime(2026, 12, 8, 23, 59, tzinfo=DHAKA_TZ)):
        r_same = client.get(f"/appointments/{appt_id}", headers=_headers("pat-1"))
        assert r_same.status_code == 200
        assert r_same.json()["status"] == "requested"

    # Next day -> computed 'expired' on read (stored status remains 'requested', no cron)
    next_day = datetime(2026, 12, 9, 0, 5, tzinfo=DHAKA_TZ)
    with _as_user(test_app, "pat-1", now=next_day):
        r_detail = client.get(f"/appointments/{appt_id}", headers=_headers("pat-1"))
        assert r_detail.status_code == 200
        assert r_detail.json()["status"] == "expired"

        r_list_exp = client.get("/appointments?status=expired", headers=_headers("pat-1"))
        assert [a["id"] for a in r_list_exp.json()["appointments"]] == [appt_id]

        r_list_req = client.get("/appointments?status=requested", headers=_headers("pat-1"))
        assert r_list_req.json()["appointments"] == []

    assert fake_db.store["appointments"][appt_id]["status"] == "requested"


# 19. test_patient_sees_only_own
def test_patient_sees_only_own(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", name="Patient One")
    _seed_user(fake_db, "pat-2", role="patient", name="Patient Two")
    _seed_doctor(fake_db, "doc-1")

    a1 = _create_appt(client, test_app, patient_id="pat-1", doctor_id="doc-1").json()["id"]
    a2 = _create_appt(client, test_app, patient_id="pat-2", doctor_id="doc-1").json()["id"]

    with _as_user(test_app, "pat-1"):
        res_list = client.get("/appointments", headers=_headers("pat-1"))
        assert res_list.status_code == 200
        assert [a["id"] for a in res_list.json()["appointments"]] == [a1]

        res_other = client.get(f"/appointments/{a2}", headers=_headers("pat-1"))
        assert res_other.status_code == 403
        assert res_other.json()["error"]["code"] == "FORBIDDEN"


# 20. test_doctor_sees_only_own
def test_doctor_sees_only_own(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1", name="Dr. One")
    _seed_doctor(fake_db, "doc-2", name="Dr. Two")

    a1 = _create_appt(client, test_app, patient_id="pat-1", doctor_id="doc-1").json()["id"]
    a2 = _create_appt(client, test_app, patient_id="pat-1", doctor_id="doc-2").json()["id"]

    with _as_user(test_app, "doc-1"):
        res_list = client.get("/appointments", headers=_headers("doc-1"))
        assert res_list.status_code == 200
        assert [a["id"] for a in res_list.json()["appointments"]] == [a1]

        res_other = client.get(f"/appointments/{a2}", headers=_headers("doc-1"))
        assert res_other.status_code == 403
        assert res_other.json()["error"]["code"] == "FORBIDDEN"


# 21. test_doctor_view_allowlist
def test_doctor_view_allowlist(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(
        fake_db,
        "pat-1",
        role="patient",
        name="Rahela Begum",
        date_of_birth="1964-03-15",
        gender="female",
        email="secret-rahela@example.com",
        phone="+8801712345678",
        conditions=["diabetes", "hypertension"],
        allergies=["penicillin"],
        blood_group="B+",
        height_cm=155,
        weight_kg=65,
        emergency_contact="+8801798765432",
        fcm_tokens=["secret-fcm-token"],
        readings=[{"value": 240}],
        medicines=[{"name": "Metformin"}],
        chats=[{"message": "private chat"}],
    )
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(
        client,
        test_app,
        patient_id="pat-1",
        doctor_id="doc-1",
        preferred_date="2026-12-12",
        preferred_time="morning",
        reason="High sugar consultation",
        allow_summary=True,
    ).json()["id"]

    with _as_user(test_app, "doc-1", now=FIXED_NOW):
        list_res = client.get("/appointments", headers=_headers("doc-1"))
        detail_res = client.get(f"/appointments/{appt_id}", headers=_headers("doc-1"))

    assert list_res.status_code == 200
    assert detail_res.status_code == 200

    for item in (list_res.json()["appointments"][0], detail_res.json()):
        assert item["patient_name"] == "Rahela Begum"
        assert item["patient_age"] == 62  # 2026-12-08 minus 1964-03-15
        assert item["patient_gender"] == "female"
        assert item["reason"] == "High sugar consultation"
        assert item["preferred_date"] == "2026-12-12"
        assert item["preferred_time"] == "morning"
        assert item["status"] == "requested"
        assert item["allow_summary"] is True

        forbidden = {
            "email",
            "phone",
            "date_of_birth",
            "conditions",
            "allergies",
            "blood_group",
            "height_cm",
            "weight_kg",
            "emergency_contact",
            "readings",
            "medicines",
            "chats",
            "fcm_tokens",
        }
        for key in forbidden:
            assert key not in item


# 22. test_guardian_403
def test_guardian_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_user(fake_db, "guard-1", role="guardian")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(client, test_app).json()["id"]

    # Doctor cannot create appointments either
    with _as_user(test_app, "doc-1"):
        r_doc_create = client.post(
            "/appointments",
            json={"doctor_id": "doc-1", "preferred_date": "2026-12-12", "reason": "Test"},
            headers=_headers("doc-1"),
        )
        assert r_doc_create.status_code == 403

    # Guardian gets 403 on every appointment endpoint
    with _as_user(test_app, "guard-1"):
        assert (
            client.post(
                "/appointments",
                json={"doctor_id": "doc-1", "preferred_date": "2026-12-12", "reason": "Test"},
                headers=_headers("guard-1"),
            ).status_code
            == 403
        )
        assert client.get("/appointments", headers=_headers("guard-1")).status_code == 403
        assert client.get(f"/appointments/{appt_id}", headers=_headers("guard-1")).status_code == 403
        assert client.post(f"/appointments/{appt_id}/confirm", headers=_headers("guard-1")).status_code == 403
        assert client.post(f"/appointments/{appt_id}/reject", headers=_headers("guard-1")).status_code == 403
        assert client.post(f"/appointments/{appt_id}/cancel", headers=_headers("guard-1")).status_code == 403
        assert client.post(f"/appointments/{appt_id}/complete", headers=_headers("guard-1")).status_code == 403
        assert (
            client.patch(
                f"/appointments/{appt_id}/summary-permission",
                json={"allow_summary": True},
                headers=_headers("guard-1"),
            ).status_code
            == 403
        )


# 23. test_summary_permission_toggle_and_allowed_states
def test_summary_permission_toggle_and_allowed_states(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_user(fake_db, "pat-other", role="patient")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(
        client, test_app, doctor_id="doc-1", allow_summary=False
    ).json()["id"]

    # Other patient -> 403
    with _as_user(test_app, "pat-other"):
        r_other = client.patch(
            f"/appointments/{appt_id}/summary-permission",
            json={"allow_summary": True},
            headers=_headers("pat-other"),
        )
        assert r_other.status_code == 403

    # Allowed in requested
    with _as_user(test_app, "pat-1"):
        r1 = client.patch(
            f"/appointments/{appt_id}/summary-permission",
            json={"allow_summary": True},
            headers=_headers("pat-1"),
        )
        assert r1.status_code == 200
        assert r1.json()["allow_summary"] is True

    # Confirm and toggle in confirmed
    with _as_user(test_app, "doc-1"):
        assert client.post(f"/appointments/{appt_id}/confirm", headers=_headers("doc-1")).status_code == 200

    with _as_user(test_app, "pat-1"):
        r2 = client.patch(
            f"/appointments/{appt_id}/summary-permission",
            json={"allow_summary": False},
            headers=_headers("pat-1"),
        )
        assert r2.status_code == 200
        assert r2.json()["allow_summary"] is False

        # Cancel -> terminal state -> 409 INVALID_TRANSITION
        assert client.post(f"/appointments/{appt_id}/cancel", headers=_headers("pat-1")).status_code == 200
        r3 = client.patch(
            f"/appointments/{appt_id}/summary-permission",
            json={"allow_summary": True},
            headers=_headers("pat-1"),
        )
        assert r3.status_code == 409
        assert r3.json()["error"]["code"] == "INVALID_TRANSITION"
        assert r3.json()["error"]["details"]["current_status"] == "cancelled"


# 24. test_push_generic_text_no_names
def test_push_generic_text_no_names(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    channel = RecordingChannel()
    set_notification_service(NotificationService(channels=[channel]))

    _seed_user(fake_db, "pat-1", role="patient", name="SecretPatientName", language="bn")
    _seed_doctor(fake_db, "doc-1", name="SecretDoctorName", language="en")
    _seed_doctor(fake_db, "doc-2", name="SecretDoctorTwo", language="bn")

    secret_reason = "UniqueChestAcheSecret"

    # 1) Create -> push to doctor in English
    r1 = _create_appt(
        client,
        test_app,
        doctor_id="doc-1",
        reason=secret_reason,
    )
    assert r1.status_code == 201
    appt1 = r1.json()["id"]

    # 2) Confirm -> push to patient in Bangla
    with _as_user(test_app, "doc-1"):
        assert client.post(f"/appointments/{appt1}/confirm", headers=_headers("doc-1")).status_code == 200

    # 3) Cancel confirmed by patient -> push to doctor in English
    with _as_user(test_app, "pat-1"):
        assert (
            client.post(
                f"/appointments/{appt1}/cancel",
                json={"reason": "SecretCancelReason"},
                headers=_headers("pat-1"),
            ).status_code
            == 200
        )

    # 4) Reject -> push to patient in Bangla
    r2 = _create_appt(client, test_app, doctor_id="doc-2", reason=secret_reason)
    appt2 = r2.json()["id"]
    with _as_user(test_app, "doc-2"):
        assert (
            client.post(
                f"/appointments/{appt2}/reject",
                json={"reason": "SecretRejectReason"},
                headers=_headers("doc-2"),
            ).status_code
            == 200
        )

    # Expected: doc-1 (requested), pat-1 (confirmed), doc-1 (cancelled), doc-2 (requested), pat-1 (rejected)
    assert [rec for rec, _ in channel.sent] == ["doc-1", "pat-1", "doc-1", "doc-2", "pat-1"]
    expected_appts = [appt1, appt1, appt1, appt2, appt2]

    for idx, (recipient_id, msg) in enumerate(channel.sent):
        assert msg.type == "appointment"
        assert msg.data == {"type": "appointment", "appointment_id": expected_appts[idx]}
        combined = f"{msg.title} {msg.body} {msg.data}"
        assert "SecretPatientName" not in combined
        assert "SecretDoctorName" not in combined
        assert "SecretDoctorTwo" not in combined
        assert secret_reason not in combined
        assert "SecretCancelReason" not in combined
        assert "SecretRejectReason" not in combined

    # Check recipient languages (doc-1 is en, doc-2 & pat-1 are bn)
    assert "Appointment" in channel.sent[0][1].title
    assert "অ্যাপয়েন্টমেন্ট" in channel.sent[1][1].title
    assert "Appointment" in channel.sent[2][1].title
    assert "অ্যাপয়েন্টমেন্ট" in channel.sent[3][1].title
    assert "অ্যাপয়েন্টমেন্ট" in channel.sent[4][1].title


# 25. test_push_failure_does_not_fail_request
def test_push_failure_does_not_fail_request(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    failing_channel = RecordingChannel(should_raise=True)
    set_notification_service(NotificationService(channels=[failing_channel]))

    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")
    _seed_fcm_token(fake_db, "doc-1")
    _seed_fcm_token(fake_db, "pat-1")

    res_create = _create_appt(client, test_app, doctor_id="doc-1")
    assert res_create.status_code == 201
    appt_id = res_create.json()["id"]

    with _as_user(test_app, "doc-1"):
        res_confirm = client.post(f"/appointments/{appt_id}/confirm", headers=_headers("doc-1"))
    assert res_confirm.status_code == 200

    with _as_user(test_app, "pat-1"):
        res_cancel = client.post(f"/appointments/{appt_id}/cancel", headers=_headers("pat-1"))
    assert res_cancel.status_code == 200


# 26. test_race_two_confirms_one_wins
def test_race_two_confirms_one_wins(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient")
    _seed_doctor(fake_db, "doc-1")

    appt_id = _create_appt(client, test_app, doctor_id="doc-1").json()["id"]

    barrier = threading.Barrier(2)

    def _confirm_worker() -> Any:
        with TestClient(test_app) as thread_client:
            barrier.wait(timeout=5)
            return thread_client.post(
                f"/appointments/{appt_id}/confirm",
                headers=_headers("doc-1"),
            )

    with _as_user(test_app, "doc-1"):
        with ThreadPoolExecutor(max_workers=2) as pool:
            f1 = pool.submit(_confirm_worker)
            f2 = pool.submit(_confirm_worker)
            r1 = f1.result(timeout=10)
            r2 = f2.result(timeout=10)

    statuses = sorted([r1.status_code, r2.status_code])
    assert statuses == [200, 409]
    loser = r1 if r1.status_code == 409 else r2
    assert loser.json()["error"]["code"] == "INVALID_TRANSITION"
    assert loser.json()["error"]["details"]["current_status"] == "confirmed"

    stored = fake_db.store["appointments"][appt_id]
    assert stored["status"] == "confirmed"
    assert [e["status"] for e in stored["status_history"]] == ["requested", "confirmed"]


# 27. test_get_appointments_serializes_exact_post_created_document
def test_get_appointments_serializes_exact_post_created_document(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "pat-1", role="patient", name="Rahela Begum", language="en")
    _seed_doctor(fake_db, "doc-1", name="Dr. Nasrin Akter", specialty="medicine")
    _seed_doctor(fake_db, "doc-2", name="Dr. Karim", specialty=None)

    res_with_none_time = _create_appt(
        client,
        test_app,
        doctor_id="doc-2",
        preferred_date="2026-12-10",
        preferred_time=None,
        reason="General checkup",
        allow_summary=False,
    )
    assert res_with_none_time.status_code == 201
    appt_none_id = res_with_none_time.json()["id"]

    res_with_window = _create_appt(
        client,
        test_app,
        doctor_id="doc-1",
        preferred_date="2026-12-11",
        preferred_time="morning",
        reason="Diabetes follow-up",
        allow_summary=True,
    )
    assert res_with_window.status_code == 201
    appt_win_id = res_with_window.json()["id"]

    # Verify the exact raw Firestore documents written by POST /appointments serialize cleanly.
    raw_docs = [
        dict(fake_db.store["appointments"][appt_win_id]),
        dict(fake_db.store["appointments"][appt_none_id]),
    ]
    assert raw_docs[1]["preferred_time"] is None
    assert raw_docs[1]["scheduled_at"] is None
    assert raw_docs[1]["status_reason"] is None
    assert raw_docs[1]["cancelled_by"] is None
    assert raw_docs[1]["specialty"] is None

    views = [
        to_patient_appointment_view(doc, FIXED_NOW, language="en") for doc in raw_docs
    ]
    validated = AppointmentListResponse.model_validate(
        {"appointments": views, "next_cursor": None}
    )
    assert len(validated.appointments) == 2

    with _as_user(test_app, "pat-1"):
        list_res = client.get(
            "/appointments",
            params={"limit": 50},
            headers=_headers("pat-1"),
        )
    assert list_res.status_code == 200
    payload = list_res.json()
    assert payload["next_cursor"] is None
    by_id = {item["id"]: item for item in payload["appointments"]}
    assert set(by_id.keys()) == {appt_none_id, appt_win_id}
    assert by_id[appt_none_id]["preferred_time"] is None
    assert by_id[appt_none_id]["scheduled_at"] is None
    assert by_id[appt_none_id]["specialty"] is None
    assert by_id[appt_none_id]["status"] == "requested"
    assert by_id[appt_win_id]["preferred_time"] == "morning"
    assert by_id[appt_win_id]["specialty_name"] == "Medicine"


# 28. test_appointments_composite_indexes_defined_in_firestore_indexes_json
def test_appointments_composite_indexes_defined_in_firestore_indexes_json() -> None:
    repo_root = Path(__file__).resolve().parents[2]
    indexes_file = repo_root / "firestore.indexes.json"
    assert indexes_file.exists(), "firestore.indexes.json must exist at repo root"

    data = json.loads(indexes_file.read_text(encoding="utf-8"))
    appt_indexes = [
        tuple((f["fieldPath"], f["order"]) for f in idx["fields"])
        for idx in data.get("indexes", [])
        if idx.get("collectionGroup") == "appointments"
        and idx.get("queryScope") == "COLLECTION"
    ]
    expected = {
        (("patient_id", "ASCENDING"), ("created_at", "DESCENDING")),
        (("doctor_id", "ASCENDING"), ("created_at", "DESCENDING")),
        (
            ("patient_id", "ASCENDING"),
            ("status", "ASCENDING"),
            ("created_at", "DESCENDING"),
        ),
        (
            ("doctor_id", "ASCENDING"),
            ("status", "ASCENDING"),
            ("created_at", "DESCENDING"),
        ),
    }
    assert expected.issubset(set(appt_indexes))


# 29. test_unhandled_exception_handler_logs_class_and_message_only_in_development
def test_unhandled_exception_handler_logs_class_and_message_only_in_development(
    caplog: Any,
) -> None:
    request = Request(
        {
            "type": "http",
            "method": "GET",
            "path": "/appointments",
            "headers": [],
        }
    )

    with caplog.at_level(logging.ERROR, logger="app.core.errors"):
        with patch(
            "app.core.errors.get_settings",
            return_value=SimpleNamespace(APP_ENV="development"),
        ):
            resp_dev = asyncio.run(
                unhandled_exception_handler(
                    request, RuntimeError("400 The query requires an index")
                )
            )

    assert resp_dev.status_code == 500
    assert json.loads(resp_dev.body)["error"]["code"] == "INTERNAL_ERROR"
    assert "RuntimeError" in caplog.text
    assert "400 The query requires an index" in caplog.text

    caplog.clear()
    with caplog.at_level(logging.ERROR, logger="app.core.errors"):
        with patch(
            "app.core.errors.get_settings",
            return_value=SimpleNamespace(APP_ENV="production"),
        ):
            resp_prod = asyncio.run(
                unhandled_exception_handler(
                    request, RuntimeError("secret-prod-detail-do-not-log")
                )
            )

    assert resp_prod.status_code == 500
    assert json.loads(resp_prod.body)["error"]["code"] == "INTERNAL_ERROR"
    assert "RuntimeError" in caplog.text
    assert "secret-prod-detail-do-not-log" not in caplog.text
