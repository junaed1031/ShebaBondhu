from contextlib import contextmanager
from datetime import datetime, timedelta
import importlib
import inspect
import json
from typing import Any, Iterator
from unittest.mock import patch

from fastapi.testclient import TestClient

from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from app.modules.guardian.router import get_now
from app.modules.medicine.adherence import compute_adherence
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 11, 20, 14, 0, 0, tzinfo=DHAKA_TZ)
TODAY_STR = FIXED_NOW.strftime("%Y-%m-%d")
TODAY_COMPACT = TODAY_STR.replace("-", "")


@contextmanager
def _as_user(
    test_app: Any,
    uid: str,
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


def _auth_headers(uid: str) -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


def _seed_realistic_patient_data(
    fake_db: FakeFirestore,
    patient_id: str = "patient-1",
    patient_name: str = "Rahela Begum",
    phone: str | None = "+880 1712-345678",
) -> None:
    """Seed full patient profile, FCM tokens, chat history, medicines, doses, summaries, readings, and alerts."""
    fake_db.store.setdefault("users", {})[patient_id] = {
        "uid": patient_id,
        "email": "rahela.secret@example.com",
        "name": patient_name,
        "date_of_birth": "1964-03-15",
        "gender": "female",
        "role": "patient",
        "language": "bn",
        "phone": phone,
        "consent_given": True,
        "consent_given_at": "2026-10-20T10:00:00+06:00",
        "created_at": "2026-10-20T10:00:00+06:00",
        "updated_at": "2026-10-20T10:05:00+06:00",
        "is_active": True,
        # Sensitive patient-only health profile fields that must NEVER leak
        "conditions": ["diabetes", "hypertension", "SECRET_CONDITION_XYZ"],
        "allergies": ["penicillin", "SECRET_ALLERGY_ABC"],
        "blood_group": "B+",
        "height_cm": 155,
        "weight_kg": 65,
        "emergency_contact": "+8801798765432",
    }

    # FCM tokens (must NEVER leak)
    fake_db.store.setdefault("fcm_tokens", {})[patient_id] = {
        "user_id": patient_id,
        "tokens": [
            {
                "token": "SECRET_FCM_TOKEN_DEVICE_12345",
                "device_id": "secret-dev-01",
                "platform": "android",
            }
        ],
    }

    # Private Sheba AI chat session and messages (must NEVER be read or leaked)
    fake_db.store.setdefault(f"users/{patient_id}/chat_sessions", {})["session-secret-1"] = {
        "id": "session-secret-1",
        "title": "SECRET_CHAT_TITLE",
        "last_severity": "red",
        "message_count": 2,
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=3)),
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
    }
    fake_db.store.setdefault(
        f"users/{patient_id}/chat_sessions/session-secret-1/messages", {}
    )["msg-1"] = {
        "id": "msg-1",
        "role": "user",
        "content": "SECRET_CHAT_DIZZY_320 আমার মাথা ঘুরছে",
        "language": "bn",
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=3)),
    }
    fake_db.store[f"users/{patient_id}/chat_sessions/session-secret-1/messages"]["msg-2"] = {
        "id": "msg-2",
        "role": "assistant",
        "content": "SECRET_ASSISTANT_REPLY_NEVER_SHOW",
        "severity": "red",
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
    }

    # Medicines
    meds_store = fake_db.store.setdefault(f"users/{patient_id}/medicines", {})
    meds_store["med-1"] = {
        "id": "med-1",
        "name": "Metformin",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "is_active": True,
    }
    meds_store["med-2"] = {
        "id": "med-2",
        "name": "Amlodipine",
        "dose": "5mg",
        "frequency": "once",
        "times": ["12:00"],
        "is_active": True,
    }

    # Today's doses (14:00 now):
    # - 08:00 Metformin -> taken (on time)
    # - 12:00 Amlodipine -> missed
    # - 20:00 Metformin -> pending (future)
    # Due = 2 (1 taken, 1 missed) -> 50%, status = yellow
    doses_store = fake_db.store.setdefault(f"users/{patient_id}/dose_logs", {})
    doses_store[f"{TODAY_COMPACT}_0800_med-1"] = {
        "id": f"{TODAY_COMPACT}_0800_med-1",
        "medicine_id": "med-1",
        "medicine_name": "Metformin",
        "scheduled_date": TODAY_STR,
        "scheduled_time": "08:00",
        "scheduled_at": f"{TODAY_STR}T08:00:00+06:00",
        "status": "taken",
        "taken_at": f"{TODAY_STR}T08:15:00+06:00",
        "recorded_at": f"{TODAY_STR}T08:15:05+06:00",
        "is_late": False,
        "taken_late": False,
        "recorded_after_alert": False,
        "marked_missed_at": None,
        "missed_alert_sent_at": None,
        "status_history": [{"status": "taken", "at": f"{TODAY_STR}T08:15:05+06:00", "by": "patient"}],
        "created_at": f"{TODAY_STR}T00:00:00+06:00",
    }
    doses_store[f"{TODAY_COMPACT}_1200_med-2"] = {
        "id": f"{TODAY_COMPACT}_1200_med-2",
        "medicine_id": "med-2",
        "medicine_name": "Amlodipine",
        "scheduled_date": TODAY_STR,
        "scheduled_time": "12:00",
        "scheduled_at": f"{TODAY_STR}T12:00:00+06:00",
        "status": "missed",
        "taken_at": None,
        "recorded_at": None,
        "is_late": False,
        "taken_late": False,
        "recorded_after_alert": False,
        "marked_missed_at": f"{TODAY_STR}T12:35:00+06:00",
        "missed_alert_sent_at": f"{TODAY_STR}T12:35:01+06:00",
        "status_history": [{"status": "missed", "at": f"{TODAY_STR}T12:35:00+06:00", "by": "cron"}],
        "created_at": f"{TODAY_STR}T00:00:00+06:00",
    }
    doses_store[f"{TODAY_COMPACT}_2000_med-1"] = {
        "id": f"{TODAY_COMPACT}_2000_med-1",
        "medicine_id": "med-1",
        "medicine_name": "Metformin",
        "scheduled_date": TODAY_STR,
        "scheduled_time": "20:00",
        "scheduled_at": f"{TODAY_STR}T20:00:00+06:00",
        "status": "pending",
        "taken_at": None,
        "recorded_at": None,
        "is_late": False,
        "taken_late": False,
        "recorded_after_alert": False,
        "marked_missed_at": None,
        "missed_alert_sent_at": None,
        "status_history": [],
        "created_at": f"{TODAY_STR}T00:00:00+06:00",
    }

    # Old dose_logs from 5 days ago (status endpoint must NOT scan these!)
    old_date = (FIXED_NOW.date() - timedelta(days=5)).strftime("%Y-%m-%d")
    old_compact = old_date.replace("-", "")
    doses_store[f"{old_compact}_0800_med-1"] = {
        "id": f"{old_compact}_0800_med-1",
        "medicine_id": "med-1",
        "medicine_name": "Metformin",
        "scheduled_date": old_date,
        "scheduled_time": "08:00",
        "scheduled_at": f"{old_date}T08:00:00+06:00",
        "status": "missed",
        "taken_at": None,
        "taken_late": False,
    }

    # Daily summaries for the last 7 days
    summaries_store = fake_db.store.setdefault(f"users/{patient_id}/daily_summaries", {})
    sugar_measured_at = to_iso_dhaka(FIXED_NOW - timedelta(hours=2))
    bp_measured_at = to_iso_dhaka(FIXED_NOW - timedelta(days=1, hours=3))

    summaries_store[TODAY_STR] = {
        "date": TODAY_STR,
        "total_doses": 3,
        "taken_doses": 1,
        "missed_doses": 1,
        "pending_doses": 1,
        "due_doses": 2,
        "adherence_pct": 50,
        "adherence_status": "yellow",
        "latest_sugar": {
            "value": 180.0,
            "unit": "mg/dL",
            "context": "fasting",
            "measured_at": sugar_measured_at,
        },
        "latest_bp": None,
        "has_emergency": False,
        "updated_at": to_iso_dhaka(FIXED_NOW),
    }

    yesterday_str = (FIXED_NOW.date() - timedelta(days=1)).strftime("%Y-%m-%d")
    summaries_store[yesterday_str] = {
        "date": yesterday_str,
        "total_doses": 2,
        "taken_doses": 2,
        "missed_doses": 0,
        "pending_doses": 0,
        "due_doses": 2,
        "adherence_pct": 100,
        "adherence_status": "green",
        "latest_sugar": {
            "value": 150.0,
            "unit": "mg/dL",
            "context": "fasting",
            "measured_at": bp_measured_at,
        },
        "latest_bp": {
            "systolic": 140,
            "diastolic": 90,
            "measured_at": bp_measured_at,
        },
        "has_emergency": False,
    }

    # Readings (with private notes that must NOT leak to guardian readings endpoint)
    readings_store = fake_db.store.setdefault(f"users/{patient_id}/readings", {})
    readings_store["read-s1"] = {
        "id": "read-s1",
        "type": "sugar",
        "value": 108.0,
        "unit": "mg/dL",
        "systolic": None,
        "diastolic": None,
        "context": "fasting",
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(days=3)),
        "notes": "PRIVATE_READING_NOTE_OLD",
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=3)),
    }
    readings_store["read-s2"] = {
        "id": "read-s2",
        "type": "sugar",
        "value": 10.0,
        "unit": "mmol/L",
        "systolic": None,
        "diastolic": None,
        "context": "after_meal",
        "measured_at": sugar_measured_at,
        "notes": "PRIVATE_READING_NOTE_NEW",
        "created_at": sugar_measured_at,
    }
    readings_store["read-b1"] = {
        "id": "read-b1",
        "type": "bp",
        "value": None,
        "unit": "mmHg",
        "systolic": 130,
        "diastolic": 82,
        "context": None,
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(days=2)),
        "notes": "PRIVATE_BP_NOTE_1",
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=2)),
    }
    readings_store["read-b2"] = {
        "id": "read-b2",
        "type": "bp",
        "value": None,
        "unit": "mmHg",
        "systolic": 140,
        "diastolic": 90,
        "context": None,
        "measured_at": bp_measured_at,
        "notes": "PRIVATE_BP_NOTE_2",
        "created_at": bp_measured_at,
    }

    # Alerts for patient-1
    alerts_store = fake_db.store.setdefault("alerts", {})
    alerts_store["alert-1"] = {
        "id": "alert-1",
        "type": "missed_dose",
        "severity": "warning",
        "sender_id": "system",
        "recipient_id": "guardian-1",
        "patient_id": patient_id,
        "title": f"{patient_name} missed a dose",
        "body": "Open ShebaBondhu to see details",
        "medicines": [
            {
                "medicine_id": "med-2",
                "name": "Amlodipine",
                "scheduled_time": "12:00",
                "scheduled_date": TODAY_STR,
            }
        ],
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=1)),
    }
    alerts_store["alert-2"] = {
        "id": "alert-2",
        "type": "emergency",
        "severity": "critical",
        "sender_id": patient_id,
        "recipient_id": "guardian-1",
        "patient_id": patient_id,
        "title": "Emergency Alert",
        "body": f"{patient_name} needs urgent help.",
        "data": {
            "emergency_notice": "Very high sugar detected",
            "chat_snippet": "SECRET_CHAT_DO_NOT_EXPOSE",
        },
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=20)),
    }


def _setup_guardian_and_links(fake_db: FakeFirestore) -> None:
    fake_db.store.setdefault("users", {})["guardian-1"] = {
        "uid": "guardian-1",
        "email": "sajid@example.com",
        "name": "Sajid",
        "role": "guardian",
        "language": "en",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})["guardian-2"] = {
        "uid": "guardian-2",
        "email": "fatema@example.com",
        "name": "Fatema",
        "role": "guardian",
        "language": "en",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})["doctor-1"] = {
        "uid": "doctor-1",
        "email": "dr.nasrin@example.com",
        "name": "Dr. Nasrin",
        "role": "doctor",
        "language": "en",
        "is_active": True,
    }

    fake_db.store.setdefault("guardian_links", {})["link-active-1"] = {
        "id": "link-active-1",
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "active",
        "requested_at": "2026-10-20T12:00:00+06:00",
        "created_at": "2026-10-20T12:00:00+06:00",
        "accepted_at": "2026-10-20T12:05:00+06:00",
    }


# 1. test_guardian_sees_status
def test_guardian_sees_status(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Guardian sees allowlisted patient status, today's doses, counts, latest readings, weekly adherence, and wa.me URL."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum", "+880 1712-345678")
    _setup_guardian_and_links(fake_db)

    # Also add a pending link to patient-2 for guardian-1
    _seed_realistic_patient_data(fake_db, "patient-2", "Karim Mia", None)
    fake_db.store["guardian_links"]["link-pending-2"] = {
        "id": "link-pending-2",
        "guardian_id": "guardian-1",
        "patient_id": "patient-2",
        "guardian_name": "Sajid",
        "patient_name": "Karim Mia",
        "status": "pending",
        "created_at": "2026-10-21T10:00:00+06:00",
    }

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        # my-patients includes today_status for active and None for pending
        res_list = client.get("/guardian/my-patients", headers=_auth_headers("guardian-1"))
        assert res_list.status_code == 200
        patients = {p["patient_id"]: p for p in res_list.json()["patients"]}
        assert patients["patient-1"]["today_status"] == "yellow"
        assert patients["patient-2"]["today_status"] is None

        # status endpoint
        res = client.get(
            "/guardian/patients/patient-1/status",
            headers=_auth_headers("guardian-1"),
        )
        assert res.status_code == 200
        data = res.json()

        assert data["patient_name"] == "Rahela Begum"
        assert data["whatsapp_call_url"] == "https://wa.me/8801712345678"

        today = data["today"]
        assert today["adherence_status"] == "yellow"
        assert today["adherence_pct"] == 50
        assert today["total_doses"] == 3
        assert today["taken_doses"] == 1
        assert today["missed_doses"] == 1
        assert today["pending_doses"] == 1
        assert today["has_emergency"] is False

        assert len(today["doses"]) == 3
        assert today["doses"][0] == {
            "medicine_name": "Metformin",
            "dose": "500mg",
            "scheduled_time": "08:00",
            "status": "taken",
            "taken_at": f"{TODAY_STR}T08:15:00+06:00",
            "recorded_at": f"{TODAY_STR}T08:15:05+06:00",
            "is_late": False,
            "taken_late": False,
            "recorded_after_alert": False,
        }
        assert today["doses"][1] == {
            "medicine_name": "Amlodipine",
            "dose": "5mg",
            "scheduled_time": "12:00",
            "status": "missed",
            "taken_at": None,
            "recorded_at": None,
            "is_late": False,
            "taken_late": False,
            "recorded_after_alert": False,
        }
        assert today["doses"][2] == {
            "medicine_name": "Metformin",
            "dose": "500mg",
            "scheduled_time": "20:00",
            "status": "pending",
            "taken_at": None,
            "recorded_at": None,
            "is_late": False,
            "taken_late": False,
            "recorded_after_alert": False,
        }

        assert today["latest_sugar"]["value"] == 180.0
        assert today["latest_sugar"]["unit"] == "mg/dL"
        assert today["latest_sugar"]["context"] == "fasting"
        assert today["latest_bp"]["systolic"] == 140
        assert today["latest_bp"]["diastolic"] == 90

        assert len(data["weekly_adherence"]) == 7
        assert data["weekly_adherence"][0]["date"] == TODAY_STR
        assert data["weekly_adherence"][0]["status"] == "yellow"
        assert data["weekly_adherence"][1]["status"] == "green"
        assert data["weekly_adherence"][1]["adherence_pct"] == 100


# 2. test_status_color_matches_adherence
def test_status_color_matches_adherence(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Status color on /status and /my-patients matches compute_adherence() across scenarios."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)

    scenarios: list[tuple[str, datetime, list[dict[str, Any]]]] = [
        (
            "early_morning_none_due_green",
            datetime(2026, 11, 20, 6, 0, 0, tzinfo=DHAKA_TZ),
            [
                {
                    "id": f"{TODAY_COMPACT}_0800_med-1",
                    "medicine_id": "med-1",
                    "medicine_name": "Metformin",
                    "scheduled_date": TODAY_STR,
                    "scheduled_time": "08:00",
                    "scheduled_at": f"{TODAY_STR}T08:00:00+06:00",
                    "status": "pending",
                }
            ],
        ),
        (
            "overdue_pending_yellow",
            datetime(2026, 11, 20, 10, 0, 0, tzinfo=DHAKA_TZ),
            [
                {
                    "id": f"{TODAY_COMPACT}_0800_med-1",
                    "medicine_id": "med-1",
                    "medicine_name": "Metformin",
                    "scheduled_date": TODAY_STR,
                    "scheduled_time": "08:00",
                    "scheduled_at": f"{TODAY_STR}T08:00:00+06:00",
                    "status": "pending",
                }
            ],
        ),
        (
            "two_missed_red",
            datetime(2026, 11, 20, 21, 0, 0, tzinfo=DHAKA_TZ),
            [
                {
                    "id": f"{TODAY_COMPACT}_0800_med-1",
                    "medicine_id": "med-1",
                    "medicine_name": "Metformin",
                    "scheduled_date": TODAY_STR,
                    "scheduled_time": "08:00",
                    "scheduled_at": f"{TODAY_STR}T08:00:00+06:00",
                    "status": "missed",
                },
                {
                    "id": f"{TODAY_COMPACT}_1200_med-2",
                    "medicine_id": "med-2",
                    "medicine_name": "Amlodipine",
                    "scheduled_date": TODAY_STR,
                    "scheduled_time": "12:00",
                    "scheduled_at": f"{TODAY_STR}T12:00:00+06:00",
                    "status": "missed",
                },
                {
                    "id": f"{TODAY_COMPACT}_2000_med-1",
                    "medicine_id": "med-1",
                    "medicine_name": "Metformin",
                    "scheduled_date": TODAY_STR,
                    "scheduled_time": "20:00",
                    "scheduled_at": f"{TODAY_STR}T20:00:00+06:00",
                    "status": "taken",
                },
            ],
        ),
        (
            "all_taken_green",
            datetime(2026, 11, 20, 21, 0, 0, tzinfo=DHAKA_TZ),
            [
                {
                    "id": f"{TODAY_COMPACT}_0800_med-1",
                    "medicine_id": "med-1",
                    "medicine_name": "Metformin",
                    "scheduled_date": TODAY_STR,
                    "scheduled_time": "08:00",
                    "scheduled_at": f"{TODAY_STR}T08:00:00+06:00",
                    "status": "taken",
                },
                {
                    "id": f"{TODAY_COMPACT}_1200_med-2",
                    "medicine_id": "med-2",
                    "medicine_name": "Amlodipine",
                    "scheduled_date": TODAY_STR,
                    "scheduled_time": "12:00",
                    "scheduled_at": f"{TODAY_STR}T12:00:00+06:00",
                    "status": "taken",
                },
            ],
        ),
    ]

    for label, sim_now, dose_list in scenarios:
        fake_db.store[f"users/patient-1/dose_logs"] = {d["id"]: d for d in dose_list}
        expected = compute_adherence(dose_list, sim_now)

        with _as_user(test_app, "guardian-1", sim_now):
            res_status = client.get(
                "/guardian/patients/patient-1/status",
                headers=_auth_headers("guardian-1"),
            )
            assert res_status.status_code == 200, label
            assert res_status.json()["today"]["adherence_status"] == expected["status"], label
            assert res_status.json()["today"]["adherence_pct"] == expected["adherence_pct"], label

            res_list = client.get("/guardian/my-patients", headers=_auth_headers("guardian-1"))
            assert res_list.status_code == 200, label
            assert res_list.json()["patients"][0]["today_status"] == expected["status"], label


# 3. test_guardian_sees_readings_and_trend
def test_guardian_sees_readings_and_trend(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Guardian sees patient readings filtered by type and days, plus trend summary."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        # Sugar readings + trend (mixed units converted to most recent unit mmol/L: 108 mg/dL=6.0 mmol/L, 10.0 mmol/L -> avg=8.0, up)
        res_sugar = client.get(
            "/guardian/patients/patient-1/readings?type=sugar&days=7",
            headers=_auth_headers("guardian-1"),
        )
        assert res_sugar.status_code == 200
        sugar_body = res_sugar.json()
        assert [r["id"] for r in sugar_body["readings"]] == ["read-s2", "read-s1"]
        assert sugar_body["trend"] == {
            "type": "sugar",
            "unit": "mmol/L",
            "count": 2,
            "average": 8.0,
            "min": 6.0,
            "max": 10.0,
            "diastolic": None,
            "direction": "up",
        }

        # BP readings + trend
        res_bp = client.get(
            "/guardian/patients/patient-1/readings?type=bp&days=7",
            headers=_auth_headers("guardian-1"),
        )
        assert res_bp.status_code == 200
        bp_body = res_bp.json()
        assert [r["id"] for r in bp_body["readings"]] == ["read-b2", "read-b1"]
        assert bp_body["trend"] == {
            "type": "bp",
            "unit": "mmHg",
            "count": 2,
            "average": 135.0,
            "min": 130.0,
            "max": 140.0,
            "diastolic": {"average": 86.0, "min": 82.0, "max": 90.0},
            "direction": "up",
        }

        # days=1 excludes older readings
        res_1d = client.get(
            "/guardian/patients/patient-1/readings?type=sugar&days=1",
            headers=_auth_headers("guardian-1"),
        )
        assert res_1d.status_code == 200
        assert [r["id"] for r in res_1d.json()["readings"]] == ["read-s2"]

        # Without type -> trend is None
        res_all = client.get(
            "/guardian/patients/patient-1/readings?days=7",
            headers=_auth_headers("guardian-1"),
        )
        assert res_all.status_code == 200
        assert res_all.json()["trend"] is None
        assert len(res_all.json()["readings"]) == 4


# 4. test_guardian_alerts_and_pagination
def test_guardian_alerts_and_pagination(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """GET /guardian/alerts returns newest-first alerts with cursor pagination and missed_dose medicine details."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)

    # Replace alerts with 5 timestamped alerts to test pagination thoroughly
    fake_db.store["alerts"] = {
        "a-1": {
            "id": "a-1",
            "type": "missed_dose",
            "patient_id": "patient-1",
            "title": "Rahela Begum missed a dose",
            "medicines": [
                {"name": "Metformin", "scheduled_time": "08:00"},
                {"name": "Amlodipine", "scheduled_time": "08:30"},
            ],
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=5)),
        },
        "a-2": {
            "id": "a-2",
            "type": "dose_taken_late",
            "patient_id": "patient-1",
            "title": "Rahela Begum took the dose",
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=4)),
        },
        "a-3": {
            "id": "a-3",
            "type": "yellow_triage",
            "patient_id": "patient-1",
            "title": "Consider seeing a doctor",
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=3)),
        },
        "a-4": {
            "id": "a-4",
            "type": "missed_dose",
            "patient_id": "patient-1",
            "title": "Rahela Begum missed evening dose",
            "medicines": [{"name": "Losartan", "scheduled_time": "20:00"}],
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
        },
        "a-5": {
            "id": "a-5",
            "type": "emergency",
            "patient_id": "patient-1",
            "title": "Emergency Alert",
            "data": {"emergency_notice": "Very high sugar detected"},
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=1)),
        },
    }

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        # Default limit=20 returns all 5 newest first
        res_all = client.get(
            "/guardian/alerts?patient_id=patient-1",
            headers=_auth_headers("guardian-1"),
        )
        assert res_all.status_code == 200
        body_all = res_all.json()
        assert [a["id"] for a in body_all["alerts"]] == ["a-5", "a-4", "a-3", "a-2", "a-1"]
        assert body_all["next_cursor"] is None

        # Verify missed_dose details vs non-missed_dose
        alert_1 = body_all["alerts"][4]
        assert alert_1["missed_doses"] == [
            {"medicine_name": "Metformin", "scheduled_time": "08:00"},
            {"medicine_name": "Amlodipine", "scheduled_time": "08:30"},
        ]
        alert_5 = body_all["alerts"][0]
        assert alert_5["text"] == "Very high sugar detected"
        assert alert_5["missed_doses"] is None

        # Cursor pagination with limit=2
        p1 = client.get(
            "/guardian/alerts?patient_id=patient-1&limit=2",
            headers=_auth_headers("guardian-1"),
        )
        assert p1.status_code == 200
        p1_data = p1.json()
        assert [a["id"] for a in p1_data["alerts"]] == ["a-5", "a-4"]
        assert p1_data["next_cursor"] == "a-4"

        p2 = client.get(
            f"/guardian/alerts?patient_id=patient-1&limit=2&cursor={p1_data['next_cursor']}",
            headers=_auth_headers("guardian-1"),
        )
        assert p2.status_code == 200
        p2_data = p2.json()
        assert [a["id"] for a in p2_data["alerts"]] == ["a-3", "a-2"]
        assert p2_data["next_cursor"] == "a-2"

        p3 = client.get(
            f"/guardian/alerts?patient_id=patient-1&limit=2&cursor={p2_data['next_cursor']}",
            headers=_auth_headers("guardian-1"),
        )
        assert p3.status_code == 200
        p3_data = p3.json()
        assert [a["id"] for a in p3_data["alerts"]] == ["a-1"]
        assert p3_data["next_cursor"] is None


# 5. test_guardian_cannot_see_chats
def test_guardian_cannot_see_chats(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Guardian endpoints never touch chat collections, import chat/profile modules, or expose chat content."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)

    # Structural check: guardian module must not import chat, profile, auth repo, or patient repos/schemas
    for mod_name in (
        "app.modules.guardian.router",
        "app.modules.guardian.service",
        "app.modules.guardian.repository",
        "app.modules.guardian.schemas",
    ):
        mod = importlib.import_module(mod_name)
        src = inspect.getsource(mod)
        assert "modules.chat" not in src
        assert "modules.profile" not in src
        assert "modules.auth" not in src
        assert "MedicineRepository" not in src
        assert "ReadingRepository" not in src
        assert "chat_sessions" not in src

    # Spy on FakeFirestore.collection to prove chat_sessions/messages are never queried
    accessed_paths: list[str] = []
    orig_collection = fake_db.collection

    def tracked_collection(name: str) -> Any:
        accessed_paths.append(name)
        col = orig_collection(name)
        orig_doc = col.document

        def tracked_doc(doc_id: str | None = None) -> Any:
            doc_ref = orig_doc(doc_id)
            orig_sub = doc_ref.collection

            def tracked_sub(sub_name: str) -> Any:
                accessed_paths.append(f"{name}/{doc_id}/{sub_name}")
                return orig_sub(sub_name)

            doc_ref.collection = tracked_sub  # type: ignore[method-assign]
            return doc_ref

        col.document = tracked_doc  # type: ignore[method-assign]
        return col

    with patch.object(fake_db, "collection", side_effect=tracked_collection):
        with _as_user(test_app, "guardian-1", FIXED_NOW):
            r1 = client.get("/guardian/my-patients", headers=_auth_headers("guardian-1"))
            r2 = client.get("/guardian/patients/patient-1/status", headers=_auth_headers("guardian-1"))
            r3 = client.get("/guardian/patients/patient-1/readings", headers=_auth_headers("guardian-1"))
            r4 = client.get("/guardian/alerts?patient_id=patient-1", headers=_auth_headers("guardian-1"))

            for resp in (r1, r2, r3, r4):
                assert resp.status_code == 200
                text = resp.text
                assert "SECRET_CHAT_DIZZY_320" not in text
                assert "SECRET_ASSISTANT_REPLY_NEVER_SHOW" not in text
                assert "SECRET_CHAT_TITLE" not in text
                assert "আমার মাথা ঘুরছে" not in text
                assert "SECRET_CHAT_DO_NOT_EXPOSE" not in text

    assert not any("chat" in p for p in accessed_paths)

    # Guardian has no chat endpoint access
    with _as_user(test_app, "guardian-1", FIXED_NOW):
        chat_res = client.get("/chat/sessions", headers=_auth_headers("guardian-1"))
        assert chat_res.status_code in (403, 404)


# 6. test_no_profile_fields_leak
def test_no_profile_fields_leak(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Sensitive health profile, FCM tokens, reading notes, and internal uid fields never leak."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum", "+8801712345678")
    _setup_guardian_and_links(fake_db)

    forbidden_keys = {
        "email",
        "date_of_birth",
        "gender",
        "conditions",
        "allergies",
        "blood_group",
        "height_cm",
        "weight_kg",
        "emergency_contact",
        "fcm_tokens",
        "tokens",
        "chat_sessions",
        "messages",
        "uid",
        "consent_given",
        "consent_given_at",
        "notes",
        "created_at_internal",
        "phone",
        "status_history",
        "missed_alert_sent_at",
        "marked_missed_at",
    }
    forbidden_values = [
        "rahela.secret@example.com",
        "1964-03-15",
        "female",
        "SECRET_CONDITION_XYZ",
        "SECRET_ALLERGY_ABC",
        "penicillin",
        "B+",
        "+8801798765432",
        "SECRET_FCM_TOKEN_DEVICE_12345",
        "PRIVATE_READING_NOTE_OLD",
        "PRIVATE_READING_NOTE_NEW",
        "PRIVATE_BP_NOTE_1",
        "PRIVATE_BP_NOTE_2",
        "SECRET_CHAT_DIZZY_320",
        "SECRET_CHAT_DO_NOT_EXPOSE",
    ]

    def _collect_all_keys(obj: Any) -> set[str]:
        keys: set[str] = set()
        if isinstance(obj, dict):
            for k, v in obj.items():
                keys.add(k)
                keys.update(_collect_all_keys(v))
        elif isinstance(obj, list):
            for item in obj:
                keys.update(_collect_all_keys(item))
        return keys

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        endpoints = [
            "/guardian/my-patients",
            "/guardian/patients/patient-1/status",
            "/guardian/patients/patient-1/readings?type=sugar&days=7",
            "/guardian/patients/patient-1/readings?type=bp&days=7",
            "/guardian/alerts?patient_id=patient-1",
        ]
        for ep in endpoints:
            res = client.get(ep, headers=_auth_headers("guardian-1"))
            assert res.status_code == 200, ep
            body = res.json()
            all_keys = _collect_all_keys(body)
            leaked_keys = all_keys & forbidden_keys
            assert not leaked_keys, f"Leaked keys on {ep}: {leaked_keys}"

            serialized = json.dumps(body, ensure_ascii=False)
            for secret_val in forbidden_values:
                assert secret_val not in serialized, f"Leaked value {secret_val} on {ep}"


# 7. test_response_keys_equal_allowlist
def test_response_keys_equal_allowlist(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Compare exact JSON key sets at every nesting level against the explicit allowlist."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum", "+8801712345678")
    _setup_guardian_and_links(fake_db)

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        # 1. /guardian/my-patients
        r_mp = client.get("/guardian/my-patients", headers=_auth_headers("guardian-1")).json()
        assert set(r_mp.keys()) == {"patients"}
        assert set(r_mp["patients"][0].keys()) == {
            "id",
            "patient_id",
            "name",
            "status",
            "created_at",
            "today_status",
        }

        # 2. /guardian/patients/{id}/status
        r_st = client.get(
            "/guardian/patients/patient-1/status", headers=_auth_headers("guardian-1")
        ).json()
        assert set(r_st.keys()) == {
            "patient_name",
            "today",
            "weekly_adherence",
            "whatsapp_call_url",
        }
        assert set(r_st["today"].keys()) == {
            "adherence_status",
            "adherence_pct",
            "total_doses",
            "taken_doses",
            "missed_doses",
            "pending_doses",
            "doses",
            "latest_sugar",
            "latest_bp",
            "has_emergency",
        }
        assert set(r_st["today"]["doses"][0].keys()) == {
            "medicine_name",
            "dose",
            "scheduled_time",
            "status",
            "taken_at",
            "recorded_at",
            "is_late",
            "taken_late",
            "recorded_after_alert",
        }
        assert set(r_st["today"]["latest_sugar"].keys()) == {
            "value",
            "unit",
            "context",
            "measured_at",
        }
        assert set(r_st["today"]["latest_bp"].keys()) == {
            "systolic",
            "diastolic",
            "measured_at",
        }
        assert set(r_st["weekly_adherence"][0].keys()) == {
            "date",
            "adherence_pct",
            "status",
        }

        # 3. /guardian/patients/{id}/readings?type=bp
        r_rd = client.get(
            "/guardian/patients/patient-1/readings?type=bp&days=7",
            headers=_auth_headers("guardian-1"),
        ).json()
        assert set(r_rd.keys()) == {"readings", "trend"}
        assert set(r_rd["readings"][0].keys()) == {
            "id",
            "type",
            "value",
            "unit",
            "systolic",
            "diastolic",
            "context",
            "measured_at",
        }
        assert set(r_rd["trend"].keys()) == {
            "type",
            "unit",
            "count",
            "average",
            "min",
            "max",
            "diastolic",
            "direction",
        }
        assert set(r_rd["trend"]["diastolic"].keys()) == {"average", "min", "max"}

        # 4. /guardian/alerts
        r_al = client.get(
            "/guardian/alerts?patient_id=patient-1",
            headers=_auth_headers("guardian-1"),
        ).json()
        assert set(r_al.keys()) == {"alerts", "next_cursor"}
        missed_alert = next(a for a in r_al["alerts"] if a["type"] == "missed_dose")
        assert set(missed_alert.keys()) == {
            "id",
            "type",
            "created_at",
            "text",
            "patient_name",
            "missed_doses",
        }
        assert set(missed_alert["missed_doses"][0].keys()) == {
            "medicine_name",
            "scheduled_time",
        }
        emergency_alert = next(a for a in r_al["alerts"] if a["type"] == "emergency")
        assert set(emergency_alert.keys()) == {
            "id",
            "type",
            "created_at",
            "text",
            "patient_name",
            "missed_doses",
            "location",
            "latest_reading",
        }


# 8. test_revoked_guardian_403
def test_revoked_guardian_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Guardian with revoked or declined link gets 403 FORBIDDEN on all patient endpoints."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _seed_realistic_patient_data(fake_db, "patient-2", "Karim Mia")
    _setup_guardian_and_links(fake_db)

    # Set link to revoked and add a declined link for patient-2
    fake_db.store["guardian_links"]["link-active-1"]["status"] = "revoked"
    fake_db.store["guardian_links"]["link-declined-2"] = {
        "id": "link-declined-2",
        "guardian_id": "guardian-1",
        "patient_id": "patient-2",
        "status": "declined",
    }

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        for pid in ("patient-1", "patient-2"):
            for url in (
                f"/guardian/patients/{pid}/status",
                f"/guardian/patients/{pid}/readings",
                f"/guardian/alerts?patient_id={pid}",
            ):
                res = client.get(url, headers=_auth_headers("guardian-1"))
                assert res.status_code == 403
                assert res.json()["error"]["code"] == "FORBIDDEN"


# 9. test_pending_link_403
def test_pending_link_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Guardian with pending link gets 403 FORBIDDEN on status, readings, and alerts."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)
    fake_db.store["guardian_links"]["link-active-1"]["status"] = "pending"

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        for url in (
            "/guardian/patients/patient-1/status",
            "/guardian/patients/patient-1/readings",
            "/guardian/alerts?patient_id=patient-1",
        ):
            res = client.get(url, headers=_auth_headers("guardian-1"))
            assert res.status_code == 403
            assert res.json()["error"]["code"] == "FORBIDDEN"


# 10. test_unlinked_guardian_403
def test_unlinked_guardian_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Unlinked guardian gets identical 403 FORBIDDEN for existing and nonexistent patients."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)

    with _as_user(test_app, "guardian-2", FIXED_NOW):
        existing_responses = [
            client.get("/guardian/patients/patient-1/status", headers=_auth_headers("guardian-2")),
            client.get("/guardian/patients/patient-1/readings", headers=_auth_headers("guardian-2")),
            client.get("/guardian/alerts?patient_id=patient-1", headers=_auth_headers("guardian-2")),
        ]
        nonexistent_responses = [
            client.get("/guardian/patients/does-not-exist/status", headers=_auth_headers("guardian-2")),
            client.get("/guardian/patients/does-not-exist/readings", headers=_auth_headers("guardian-2")),
            client.get("/guardian/alerts?patient_id=does-not-exist", headers=_auth_headers("guardian-2")),
        ]

        for r_ex, r_no in zip(existing_responses, nonexistent_responses):
            assert r_ex.status_code == 403
            assert r_no.status_code == 403
            assert r_ex.json()["error"]["code"] == "FORBIDDEN"
            assert r_no.json()["error"]["code"] == "FORBIDDEN"
            assert r_ex.json()["error"]["message"] == r_no.json()["error"]["message"]


# 11. test_guardian_cannot_see_other_patient
def test_guardian_cannot_see_other_patient(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Guardian linked to patient-1 sees patient-1 (200) and gets 403 for patient-2."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _seed_realistic_patient_data(fake_db, "patient-2", "Karim Mia")
    _setup_guardian_and_links(fake_db)

    # guardian-2 is linked to patient-2
    fake_db.store["guardian_links"]["link-g2-p2"] = {
        "id": "link-g2-p2",
        "guardian_id": "guardian-2",
        "patient_id": "patient-2",
        "status": "active",
    }

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        assert (
            client.get(
                "/guardian/patients/patient-1/status", headers=_auth_headers("guardian-1")
            ).status_code
            == 200
        )
        for url in (
            "/guardian/patients/patient-2/status",
            "/guardian/patients/patient-2/readings",
            "/guardian/alerts?patient_id=patient-2",
        ):
            res = client.get(url, headers=_auth_headers("guardian-1"))
            assert res.status_code == 403
            assert res.json()["error"]["code"] == "FORBIDDEN"


# 12. test_patient_cannot_use_guardian_endpoints
def test_patient_cannot_use_guardian_endpoints(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Patient (even for own patient_id) and doctor get 403 FORBIDDEN on all guardian dashboard endpoints."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)

    for caller in ("patient-1", "doctor-1"):
        with _as_user(test_app, caller, FIXED_NOW):
            for url in (
                "/guardian/my-patients",
                "/guardian/patients/patient-1/status",
                "/guardian/patients/patient-1/readings",
                "/guardian/alerts?patient_id=patient-1",
            ):
                res = client.get(url, headers=_auth_headers(caller))
                assert res.status_code == 403, f"{caller} on {url}"
                assert res.json()["error"]["code"] == "FORBIDDEN"


# 13. test_alerts_only_for_linked_patient
def test_alerts_only_for_linked_patient(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """GET /guardian/alerts returns only alerts for the requested actively linked patient."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _seed_realistic_patient_data(fake_db, "patient-2", "Karim Mia")
    _setup_guardian_and_links(fake_db)

    fake_db.store["alerts"] = {
        "a-p1": {
            "id": "a-p1",
            "type": "missed_dose",
            "patient_id": "patient-1",
            "title": "Rahela Begum missed a dose",
            "medicines": [{"name": "Metformin", "scheduled_time": "08:00"}],
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=30)),
        },
        "a-p2": {
            "id": "a-p2",
            "type": "missed_dose",
            "patient_id": "patient-2",
            "title": "Karim Mia missed a dose",
            "medicines": [{"name": "SecretMedP2", "scheduled_time": "09:00"}],
            "created_at": to_iso_dhaka(FIXED_NOW - timedelta(minutes=10)),
        },
    }

    with _as_user(test_app, "guardian-1", FIXED_NOW):
        res_p1 = client.get(
            "/guardian/alerts?patient_id=patient-1",
            headers=_auth_headers("guardian-1"),
        )
        assert res_p1.status_code == 200
        alerts_p1 = res_p1.json()["alerts"]
        assert [a["id"] for a in alerts_p1] == ["a-p1"]
        assert "SecretMedP2" not in res_p1.text

        res_p2 = client.get(
            "/guardian/alerts?patient_id=patient-2",
            headers=_auth_headers("guardian-1"),
        )
        assert res_p2.status_code == 403
        assert res_p2.json()["error"]["code"] == "FORBIDDEN"


# 14. test_revoke_takes_effect_immediately
def test_revoke_takes_effect_immediately(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Revoking an active link takes effect immediately on the very next guardian request."""
    _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum")
    _setup_guardian_and_links(fake_db)

    # Before revoke: all 3 endpoints return 200
    with _as_user(test_app, "guardian-1", FIXED_NOW):
        assert (
            client.get(
                "/guardian/patients/patient-1/status", headers=_auth_headers("guardian-1")
            ).status_code
            == 200
        )
        assert (
            client.get(
                "/guardian/patients/patient-1/readings", headers=_auth_headers("guardian-1")
            ).status_code
            == 200
        )
        assert (
            client.get(
                "/guardian/alerts?patient_id=patient-1", headers=_auth_headers("guardian-1")
            ).status_code
            == 200
        )

    # Patient revokes the link
    with _as_user(test_app, "patient-1", FIXED_NOW):
        with patch("firebase_admin.messaging.send"):
            res_rev = client.delete(
                "/guardian/links/link-active-1",
                headers=_auth_headers("patient-1"),
            )
            assert res_rev.status_code == 200
            assert res_rev.json()["status"] == "revoked"

    # Immediately after revoke: all 3 endpoints return 403 (no caching)
    with _as_user(test_app, "guardian-1", FIXED_NOW):
        for url in (
            "/guardian/patients/patient-1/status",
            "/guardian/patients/patient-1/readings",
            "/guardian/alerts?patient_id=patient-1",
        ):
            res = client.get(url, headers=_auth_headers("guardian-1"))
            assert res.status_code == 403
            assert res.json()["error"]["code"] == "FORBIDDEN"


# 15. test_call_url_present_and_null_cases
def test_call_url_present_and_null_cases(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """whatsapp_call_url is https://wa.me/<digits> when phone has digits, otherwise null."""
    _setup_guardian_and_links(fake_db)

    cases = [
        ("+880 1712-345678", "https://wa.me/8801712345678"),
        ("01712345678", "https://wa.me/01712345678"),
        (None, None),
        ("", None),
        ("   ---  ", None),
    ]

    for phone_val, expected_url in cases:
        _seed_realistic_patient_data(fake_db, "patient-1", "Rahela Begum", phone=phone_val)
        with _as_user(test_app, "guardian-1", FIXED_NOW):
            res = client.get(
                "/guardian/patients/patient-1/status",
                headers=_auth_headers("guardian-1"),
            )
            assert res.status_code == 200
            assert res.json()["whatsapp_call_url"] == expected_url
