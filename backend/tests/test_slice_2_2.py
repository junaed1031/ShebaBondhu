from datetime import datetime, timedelta
from typing import Any
from unittest.mock import patch

from fastapi.testclient import TestClient

from app.core.datetime_utils import DHAKA_TZ, today_dhaka_str
from app.modules.medicine.adherence import compute_adherence
from tests.conftest import FakeFirestore


def _setup_patient(
    fake_db: FakeFirestore, uid: str = "uid-patient-1", name: str = "Rahela Begum"
) -> dict[str, Any]:
    patient_doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "role": "patient",
        "language": "bn",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})[uid] = patient_doc
    return patient_doc


def _setup_doctor(
    fake_db: FakeFirestore, uid: str = "uid-doctor-1", name: str = "Dr. Nasrin"
) -> dict[str, Any]:
    doctor_doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "role": "doctor",
        "language": "bn",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})[uid] = doctor_doc
    return doctor_doc


def test_record_dose(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /medicines/doses transitions a pending dose to taken and updates summary."""
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    dose_id = f"{today_compact}_0800_med-001"
    simulated_now = datetime(
        int(today[:4]), int(today[5:7]), int(today[8:10]), 8, 20, 0, tzinfo=DHAKA_TZ
    )

    # Seed pending dose
    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    doses_store[dose_id] = {
        "id": dose_id,
        "medicine_id": "med-001",
        "medicine_name": "Metformin",
        "scheduled_date": today,
        "scheduled_time": "08:00",
        "scheduled_at": f"{today}T08:00:00+06:00",
        "status": "pending",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }

    # Seed daily summary
    summaries_store = fake_db.store.setdefault("users/uid-patient-1/daily_summaries", {})
    summaries_store[today] = {
        "date": today,
        "total_doses": 1,
        "taken_doses": 0,
        "missed_doses": 0,
        "pending_doses": 1,
        "due_doses": 1,
        "adherence_pct": 0,
        "adherence_status": "red",
    }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        payload = {
            "dose_log_id": dose_id,
            "taken_at": f"{today}T08:20:00+06:00",
        }
        res = client.post(
            "/medicines/doses",
            json=payload,
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["id"] == dose_id
        assert data["status"] == "taken"
        assert data["taken_at"] == f"{today}T08:20:00+06:00"
        assert data["taken_late"] is False

        # Verify Firestore dose_log updated
        stored_dose = doses_store[dose_id]
        assert stored_dose["status"] == "taken"
        assert stored_dose["taken_at"] == f"{today}T08:20:00+06:00"
        assert stored_dose["taken_late"] is False

        # Verify daily summary updated in transaction
        stored_summary = summaries_store[today]
        assert stored_summary["taken_doses"] == 1
        assert stored_summary["pending_doses"] == 0
        assert stored_summary["missed_doses"] == 0


def test_record_dose_idempotent(client: TestClient, fake_db: FakeFirestore) -> None:
    """Marking an already taken dose again is idempotent (200, no error, no double counting)."""
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    dose_id = f"{today_compact}_0800_med-001"
    simulated_now = datetime(
        int(today[:4]), int(today[5:7]), int(today[8:10]), 8, 30, 0, tzinfo=DHAKA_TZ
    )

    # Seed dose as already taken
    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    doses_store[dose_id] = {
        "id": dose_id,
        "medicine_id": "med-001",
        "medicine_name": "Metformin",
        "scheduled_date": today,
        "scheduled_time": "08:00",
        "scheduled_at": f"{today}T08:00:00+06:00",
        "status": "taken",
        "taken_at": f"{today}T08:15:00+06:00",
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }

    # Daily summary reflects taken: 1
    summaries_store = fake_db.store.setdefault("users/uid-patient-1/daily_summaries", {})
    summaries_store[today] = {
        "date": today,
        "total_doses": 1,
        "taken_doses": 1,
        "missed_doses": 0,
        "pending_doses": 0,
        "due_doses": 1,
        "adherence_pct": 100,
        "adherence_status": "green",
    }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        payload = {"dose_log_id": dose_id}
        res = client.post(
            "/medicines/doses",
            json=payload,
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["id"] == dose_id
        assert data["status"] == "taken"
        assert data["taken_at"] == f"{today}T08:15:00+06:00"
        assert data["taken_late"] is False

        # No double counting in summary
        assert summaries_store[today]["taken_doses"] == 1
        assert summaries_store[today]["missed_doses"] == 0

        # No alerts created
        alerts_store = fake_db.store.get("alerts", {})
        assert len(alerts_store) == 0


def test_record_dose_late_after_missed(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """
    Marking a previously missed dose as taken transitions missed -> taken,
    sets taken_late=true, adjusts daily summary (taken+1, missed-1),
    and creates an alert document in the alerts collection of type dose_taken_late.
    """
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    dose_id = f"{today_compact}_0800_med-001"
    simulated_now = datetime(
        int(today[:4]), int(today[5:7]), int(today[8:10]), 10, 30, 0, tzinfo=DHAKA_TZ
    )

    # Seed dose as missed
    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    doses_store[dose_id] = {
        "id": dose_id,
        "medicine_id": "med-001",
        "medicine_name": "Metformin",
        "scheduled_date": today,
        "scheduled_time": "08:00",
        "scheduled_at": f"{today}T08:00:00+06:00",
        "status": "missed",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": f"{today}T08:35:00+06:00",
        "created_at": f"{today}T00:00:00+06:00",
    }

    # Summary has missed_doses = 1, taken_doses = 0
    summaries_store = fake_db.store.setdefault("users/uid-patient-1/daily_summaries", {})
    summaries_store[today] = {
        "date": today,
        "total_doses": 1,
        "taken_doses": 0,
        "missed_doses": 1,
        "pending_doses": 0,
        "due_doses": 1,
        "adherence_pct": 0,
        "adherence_status": "red",
    }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        payload = {
            "dose_log_id": dose_id,
            "taken_at": f"{today}T10:30:00+06:00",
        }
        res = client.post(
            "/medicines/doses",
            json=payload,
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["id"] == dose_id
        assert data["status"] == "taken"
        assert data["taken_late"] is True
        assert data["taken_at"] == f"{today}T10:30:00+06:00"

        # Verify Firestore dose_log
        stored_dose = doses_store[dose_id]
        assert stored_dose["status"] == "taken"
        assert stored_dose["taken_late"] is True

        # Verify summary counts adjusted: taken +1, missed -1
        stored_summary = summaries_store[today]
        assert stored_summary["taken_doses"] == 1
        assert stored_summary["missed_doses"] == 0

        # Verify alert document created in alerts collection
        alerts_store = fake_db.store.get("alerts", {})
        assert len(alerts_store) >= 1
        alert = next(iter(alerts_store.values()))
        assert alert["type"] == "dose_taken_late"
        assert alert["patient_id"] == "uid-patient-1"
        assert alert["data"]["dose_log_id"] == dose_id
        assert alert["data"]["medicine_name"] == "Metformin"


def test_cannot_mark_other_users_dose(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """A patient can only mark their own doses; attempting to mark another patient's dose returns 404."""
    _setup_patient(fake_db, "uid-patient-A", "Patient A")
    _setup_patient(fake_db, "uid-patient-B", "Patient B")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    dose_id_A = f"{today_compact}_0800_med-A"
    # Seed dose under Patient A
    doses_A = fake_db.store.setdefault("users/uid-patient-A/dose_logs", {})
    doses_A[dose_id_A] = {
        "id": dose_id_A,
        "medicine_id": "med-A",
        "medicine_name": "Insulin",
        "scheduled_date": today,
        "scheduled_time": "08:00",
        "scheduled_at": f"{today}T08:00:00+06:00",
        "status": "pending",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }

    # Patient B attempts to mark Patient A's dose
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-B", "email": "uid-patient-B@example.com"},
    ):
        res = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id_A},
            headers={"Authorization": "Bearer token-patient-B"},
        )
        assert res.status_code == 404
        assert res.json()["error"]["code"] == "NOT_FOUND"

    # Patient A's dose is unchanged
    assert doses_A[dose_id_A]["status"] == "pending"


def test_cannot_mark_future_date_dose(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Only doses of today (Asia/Dhaka) are allowed; other dates return 422."""
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    simulated_now = datetime(
        int(today[:4]), int(today[5:7]), int(today[8:10]), 10, 0, 0, tzinfo=DHAKA_TZ
    )

    # Tomorrow's date
    tomorrow = (simulated_now + timedelta(days=1)).strftime("%Y-%m-%d")
    tomorrow_compact = tomorrow.replace("-", "")
    tomorrow_dose_id = f"{tomorrow_compact}_0800_med-future"

    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    doses_store[tomorrow_dose_id] = {
        "id": tomorrow_dose_id,
        "medicine_id": "med-future",
        "medicine_name": "Future Med",
        "scheduled_date": tomorrow,
        "scheduled_time": "08:00",
        "scheduled_at": f"{tomorrow}T08:00:00+06:00",
        "status": "pending",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        res = client.post(
            "/medicines/doses",
            json={"dose_log_id": tomorrow_dose_id},
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "VALIDATION_ERROR"
        assert "today" in res.json()["error"]["message"].lower()

    # Yesterday's date also rejected with 422
    yesterday = (simulated_now - timedelta(days=1)).strftime("%Y-%m-%d")
    yesterday_compact = yesterday.replace("-", "")
    yesterday_dose_id = f"{yesterday_compact}_0800_med-past"
    doses_store[yesterday_dose_id] = {
        "id": yesterday_dose_id,
        "medicine_id": "med-past",
        "medicine_name": "Past Med",
        "scheduled_date": yesterday,
        "scheduled_time": "08:00",
        "scheduled_at": f"{yesterday}T08:00:00+06:00",
        "status": "pending",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{yesterday}T00:00:00+06:00",
    }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        res_past = client.post(
            "/medicines/doses",
            json={"dose_log_id": yesterday_dose_id},
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res_past.status_code == 422
        assert res_past.json()["error"]["code"] == "VALIDATION_ERROR"


def test_adherence_not_red_in_morning(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """
    Early morning: 4 doses scheduled, none due yet.
    Adherence logic must produce status green with adherence_pct null.
    Also verified via GET /medicines/doses/today.
    """
    # 1. Pure function verification
    now_morning = datetime(2026, 10, 22, 7, 0, 0, tzinfo=DHAKA_TZ)
    doses = [
        {"scheduled_date": "2026-10-22", "scheduled_time": "08:00", "scheduled_at": "2026-10-22T08:00:00+06:00", "status": "pending"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "12:00", "scheduled_at": "2026-10-22T12:00:00+06:00", "status": "pending"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "16:00", "scheduled_at": "2026-10-22T16:00:00+06:00", "status": "pending"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "20:00", "scheduled_at": "2026-10-22T20:00:00+06:00", "status": "pending"},
    ]
    res_pure = compute_adherence(doses, now_morning)
    assert res_pure["due"] == 0
    assert res_pure["adherence_pct"] is None
    assert res_pure["status"] == "green"
    assert res_pure["taken"] == 0
    assert res_pure["missed"] == 0
    assert res_pure["total"] == 4

    # 2. Endpoint verification: GET /medicines/doses/today at 07:00
    _setup_patient(fake_db, "uid-patient-1")
    today = "2026-10-22"
    today_compact = "20261022"
    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    for t in ["0800", "1200", "1600", "2000"]:
        t_fmt = f"{t[:2]}:{t[2:]}"
        d_id = f"{today_compact}_{t}_med-morn"
        doses_store[d_id] = {
            "id": d_id,
            "medicine_id": "med-morn",
            "medicine_name": "Morning Med",
            "scheduled_date": today,
            "scheduled_time": t_fmt,
            "scheduled_at": f"{today}T{t_fmt}:00+06:00",
            "status": "pending",
            "taken_at": None,
            "taken_late": False,
            "marked_missed_at": None,
            "created_at": f"{today}T00:00:00+06:00",
        }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=now_morning),
    ):
        res = client.get(
            "/medicines/doses/today",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        summary = data["summary"]
        assert summary["due"] == 0
        assert summary["adherence_pct"] is None
        assert summary["adherence_status"] == "green"
        assert summary["total"] == 4


def test_adherence_calculation() -> None:
    """
    Adherence pure function test with taken, missed, and overdue mix:
    - Due = taken + missed + overdue pending (past scheduled_at)
    - Past days pending doses count as missed
    - Red if pct < 50 or missed >= 2
    - Yellow if pct 50-79 or overdue pending present
    - Green otherwise
    """
    now = datetime(2026, 10, 22, 16, 0, 0, tzinfo=DHAKA_TZ)

    # 1. 1 taken (08:00), 1 missed (12:00), 1 overdue pending (14:00), 1 future pending (20:00)
    # due = 1 + 1 + 1 = 3. pct = 1/3 * 100 = 33%. Status: red (< 50)
    doses_mix1 = [
        {"scheduled_date": "2026-10-22", "scheduled_time": "08:00", "scheduled_at": "2026-10-22T08:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "12:00", "scheduled_at": "2026-10-22T12:00:00+06:00", "status": "missed"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "14:00", "scheduled_at": "2026-10-22T14:00:00+06:00", "status": "pending"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "20:00", "scheduled_at": "2026-10-22T20:00:00+06:00", "status": "pending"},
    ]
    res1 = compute_adherence(doses_mix1, now)
    assert res1["due"] == 3
    assert res1["taken"] == 1
    assert res1["missed"] == 1
    assert res1["overdue"] == 1
    assert res1["adherence_pct"] == 33
    assert res1["status"] == "red"

    # 2. 2 taken (08:00, 12:00), 1 missed (14:00), 1 overdue pending (15:00)
    # due = 4, taken = 2. pct = 50%. missed = 1 (< 2). Status: yellow (50-79)
    doses_mix2 = [
        {"scheduled_date": "2026-10-22", "scheduled_time": "08:00", "scheduled_at": "2026-10-22T08:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "12:00", "scheduled_at": "2026-10-22T12:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "14:00", "scheduled_at": "2026-10-22T14:00:00+06:00", "status": "missed"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "15:00", "scheduled_at": "2026-10-22T15:00:00+06:00", "status": "pending"},
    ]
    res2 = compute_adherence(doses_mix2, now)
    assert res2["due"] == 4
    assert res2["taken"] == 2
    assert res2["missed"] == 1
    assert res2["adherence_pct"] == 50
    assert res2["status"] == "yellow"

    # 3. 4 taken (08:00, 10:00, 12:00, 14:00), 0 missed, 1 overdue pending (15:00)
    # due = 5, taken = 4. pct = 80%. But overdue pending > 0 -> Status: yellow!
    doses_mix3 = [
        {"scheduled_date": "2026-10-22", "scheduled_time": "08:00", "scheduled_at": "2026-10-22T08:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "10:00", "scheduled_at": "2026-10-22T10:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "12:00", "scheduled_at": "2026-10-22T12:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "14:00", "scheduled_at": "2026-10-22T14:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "15:00", "scheduled_at": "2026-10-22T15:00:00+06:00", "status": "pending"},
    ]
    res3 = compute_adherence(doses_mix3, now)
    assert res3["due"] == 5
    assert res3["taken"] == 4
    assert res3["overdue"] == 1
    assert res3["adherence_pct"] == 80
    assert res3["status"] == "yellow"

    # 4. 2 taken, 2 missed. pct = 50%, but missed >= 2 -> Status: red!
    doses_mix4 = [
        {"scheduled_date": "2026-10-22", "scheduled_time": "08:00", "scheduled_at": "2026-10-22T08:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "10:00", "scheduled_at": "2026-10-22T10:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "12:00", "scheduled_at": "2026-10-22T12:00:00+06:00", "status": "missed"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "14:00", "scheduled_at": "2026-10-22T14:00:00+06:00", "status": "missed"},
    ]
    res4 = compute_adherence(doses_mix4, now)
    assert res4["due"] == 4
    assert res4["adherence_pct"] == 50
    assert res4["missed"] == 2
    assert res4["status"] == "red"

    # 5. Pending dose from past day counts as missed in this calculation
    doses_past = [
        {"scheduled_date": "2026-10-21", "scheduled_time": "20:00", "scheduled_at": "2026-10-21T20:00:00+06:00", "status": "pending"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "08:00", "scheduled_at": "2026-10-22T08:00:00+06:00", "status": "taken"},
    ]
    res5 = compute_adherence(doses_past, now)
    assert res5["missed"] == 1
    assert res5["due"] == 2
    assert res5["taken"] == 1
    assert res5["adherence_pct"] == 50
    assert res5["status"] == "yellow"


def test_adherence_all_taken_green() -> None:
    """All scheduled doses taken -> adherence_pct = 100, status = green."""
    now = datetime(2026, 10, 22, 21, 0, 0, tzinfo=DHAKA_TZ)
    doses = [
        {"scheduled_date": "2026-10-22", "scheduled_time": "08:00", "scheduled_at": "2026-10-22T08:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "14:00", "scheduled_at": "2026-10-22T14:00:00+06:00", "status": "taken"},
        {"scheduled_date": "2026-10-22", "scheduled_time": "20:00", "scheduled_at": "2026-10-22T20:00:00+06:00", "status": "taken"},
    ]
    res = compute_adherence(doses, now)
    assert res["due"] == 3
    assert res["taken"] == 3
    assert res["missed"] == 0
    assert res["overdue"] == 0
    assert res["adherence_pct"] == 100
    assert res["status"] == "green"


def test_adherence_week_summary(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """
    GET /medicines/adherence?days=7 returns the per-day summary and the overall
    average percentage using compute_adherence.
    """
    _setup_patient(fake_db, "uid-patient-1")
    simulated_now = datetime(2026, 10, 22, 22, 0, 0, tzinfo=DHAKA_TZ)
    today = "2026-10-22"

    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})

    # Days configuration:
    # 2026-10-22: 2 taken -> 100% (green)
    # 2026-10-21: 1 taken, 1 missed -> 50% (yellow)
    # 2026-10-20: 2 taken -> 100% (green)
    # 2026-10-19: 1 taken, 1 missed -> 50% (yellow)
    # 2026-10-18: 2 taken -> 100% (green)
    # 2026-10-17: 2 taken -> 100% (green)
    # 2026-10-16: 2 missed -> 0% (red)
    # Sum: 100 + 50 + 100 + 50 + 100 + 100 + 0 = 500 / 7 = 71.4%
    day_patterns = [
        ("2026-10-22", ["taken", "taken"]),
        ("2026-10-21", ["taken", "missed"]),
        ("2026-10-20", ["taken", "taken"]),
        ("2026-10-19", ["taken", "missed"]),
        ("2026-10-18", ["taken", "taken"]),
        ("2026-10-17", ["taken", "taken"]),
        ("2026-10-16", ["missed", "missed"]),
    ]

    for d_str, statuses in day_patterns:
        d_compact = d_str.replace("-", "")
        for idx, st in enumerate(statuses):
            t_str = "08:00" if idx == 0 else "20:00"
            t_compact = "0800" if idx == 0 else "2000"
            d_id = f"{d_compact}_{t_compact}_med-{idx}"
            doses_store[d_id] = {
                "id": d_id,
                "medicine_id": f"med-{idx}",
                "medicine_name": f"Med {idx}",
                "scheduled_date": d_str,
                "scheduled_time": t_str,
                "scheduled_at": f"{d_str}T{t_str}:00+06:00",
                "status": st,
                "taken_at": f"{d_str}T{t_str}:00+06:00" if st == "taken" else None,
                "taken_late": False,
                "marked_missed_at": f"{d_str}T{t_str}:30+06:00" if st == "missed" else None,
                "created_at": f"{d_str}T00:00:00+06:00",
            }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        res = client.get(
            "/medicines/adherence?days=7",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert len(data["days"]) == 7
        assert data["average_pct"] == 71.4

        dates = [d["date"] for d in data["days"]]
        expected_dates = [
            "2026-10-22",
            "2026-10-21",
            "2026-10-20",
            "2026-10-19",
            "2026-10-18",
            "2026-10-17",
            "2026-10-16",
        ]
        assert dates == expected_dates

        statuses = [d["status"] for d in data["days"]]
        expected_statuses = [
            "green",
            "yellow",
            "green",
            "yellow",
            "green",
            "green",
            "red",
        ]
        assert statuses == expected_statuses

    # Verify doctor role is forbidden
    _setup_doctor(fake_db, "uid-doctor-1")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-doctor-1", "email": "uid-doctor-1@example.com"},
    ):
        res_dr = client.get(
            "/medicines/adherence?days=7",
            headers={"Authorization": "Bearer token-doctor-1"},
        )
        assert res_dr.status_code == 403


def test_get_today_doses_returns_status_taken_at_taken_late(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """GET /medicines/doses/today returns status, taken_at, and taken_late for every dose."""
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    simulated_now = datetime(
        int(today[:4]), int(today[5:7]), int(today[8:10]), 12, 0, 0, tzinfo=DHAKA_TZ
    )

    d_taken_id = f"{today_compact}_0800_med-1"
    d_missed_id = f"{today_compact}_1000_med-2"
    d_pending_id = f"{today_compact}_2000_med-3"

    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    doses_store[d_taken_id] = {
        "id": d_taken_id,
        "medicine_id": "med-1",
        "medicine_name": "Med 1",
        "scheduled_date": today,
        "scheduled_time": "08:00",
        "scheduled_at": f"{today}T08:00:00+06:00",
        "status": "taken",
        "taken_at": f"{today}T08:10:00+06:00",
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }
    doses_store[d_missed_id] = {
        "id": d_missed_id,
        "medicine_id": "med-2",
        "medicine_name": "Med 2",
        "scheduled_date": today,
        "scheduled_time": "10:00",
        "scheduled_at": f"{today}T10:00:00+06:00",
        "status": "missed",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": f"{today}T10:35:00+06:00",
        "created_at": f"{today}T00:00:00+06:00",
    }
    doses_store[d_pending_id] = {
        "id": d_pending_id,
        "medicine_id": "med-3",
        "medicine_name": "Med 3",
        "scheduled_date": today,
        "scheduled_time": "20:00",
        "scheduled_at": f"{today}T20:00:00+06:00",
        "status": "pending",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        res = client.get(
            "/medicines/doses/today",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert len(data["doses"]) == 3

        dose_map = {d["id"]: d for d in data["doses"]}
        assert dose_map[d_taken_id]["status"] == "taken"
        assert dose_map[d_taken_id]["taken_at"] == f"{today}T08:10:00+06:00"
        assert dose_map[d_taken_id]["taken_late"] is False

        assert dose_map[d_missed_id]["status"] == "missed"
        assert dose_map[d_missed_id]["taken_at"] is None
        assert dose_map[d_missed_id]["taken_late"] is False

        assert dose_map[d_pending_id]["status"] == "pending"
        assert dose_map[d_pending_id]["taken_at"] is None
        assert dose_map[d_pending_id]["taken_late"] is False

