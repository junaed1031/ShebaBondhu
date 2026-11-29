from datetime import datetime, timedelta
from typing import Any
from unittest.mock import MagicMock, patch

import pytest
from fastapi.testclient import TestClient
from firebase_admin import messaging

from app.core.config import get_settings
from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from tests.conftest import FakeFirestore


def _setup_patient(
    fake_db: FakeFirestore,
    uid: str = "uid-patient-1",
    name: str = "Rahela Begum",
    language: str = "en",
) -> dict[str, Any]:
    patient_doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "role": "patient",
        "language": language,
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})[uid] = patient_doc
    return patient_doc


def _setup_guardian(
    fake_db: FakeFirestore,
    uid: str = "uid-guardian-1",
    name: str = "Sajid",
    language: str = "en",
) -> dict[str, Any]:
    guardian_doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "role": "guardian",
        "language": language,
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})[uid] = guardian_doc
    # Give guardian an FCM token
    fake_db.store.setdefault("fcm_tokens", {})[uid] = {
        "user_id": uid,
        "tokens": [{"token": f"fcm-token-{uid}", "device_id": f"dev-{uid}", "platform": "android"}],
    }
    return guardian_doc


def _setup_link(
    fake_db: FakeFirestore,
    guardian_id: str,
    patient_id: str,
    status: str = "active",
    link_id: str = "link-1",
) -> dict[str, Any]:
    link_data = {
        "id": link_id,
        "guardian_id": guardian_id,
        "patient_id": patient_id,
        "guardian_name": "Guardian",
        "patient_name": "Patient",
        "status": status,
        "requested_at": "2026-10-22T08:00:00+06:00",
        "created_at": "2026-10-22T08:00:00+06:00",
        "accepted_at": "2026-10-22T08:05:00+06:00" if status == "active" else None,
        "revoked_at": "2026-10-22T08:30:00+06:00" if status == "revoked" else None,
    }
    fake_db.store.setdefault("guardian_links", {})[link_id] = link_data
    return link_data


def _seed_dose(
    fake_db: FakeFirestore,
    patient_id: str,
    dose_id: str,
    medicine_name: str,
    scheduled_at_iso: str,
    status: str = "pending",
    medicine_id: str = "med-001",
) -> dict[str, Any]:
    dose_date = scheduled_at_iso[:10]
    time_part = scheduled_at_iso[11:16]
    dose_data = {
        "id": dose_id,
        "medicine_id": medicine_id,
        "medicine_name": medicine_name,
        "scheduled_date": dose_date,
        "scheduled_time": time_part,
        "scheduled_at": scheduled_at_iso,
        "status": status,
        "taken_at": scheduled_at_iso if status == "taken" else None,
        "taken_late": False,
        "marked_missed_at": scheduled_at_iso if status == "missed" else None,
        "created_at": f"{dose_date}T00:00:00+06:00",
    }
    doses_store = fake_db.store.setdefault(f"users/{patient_id}/dose_logs", {})
    doses_store[dose_id] = dose_data
    return dose_data


def _seed_daily_summary(
    fake_db: FakeFirestore,
    patient_id: str,
    date_str: str,
    total: int = 1,
    pending: int = 1,
    missed: int = 0,
    taken: int = 0,
) -> dict[str, Any]:
    summary_data = {
        "date": date_str,
        "total_doses": total,
        "taken_doses": taken,
        "missed_doses": missed,
        "pending_doses": pending,
        "due_doses": taken + missed,
        "adherence_pct": round((taken / (taken + missed)) * 100) if (taken + missed) > 0 else None,
        "adherence_status": "green" if missed == 0 else "red",
        "updated_at": f"{date_str}T00:00:00+06:00",
    }
    summaries_store = fake_db.store.setdefault(f"users/{patient_id}/daily_summaries", {})
    summaries_store[date_str] = summary_data
    return summary_data


# 1. test_cron_rejects_bad_secret
def test_cron_rejects_bad_secret(client: TestClient) -> None:
    """POST /internal/cron/missed-doses rejects missing or incorrect secret with 401."""
    settings = get_settings()
    correct_secret = settings.CRON_SECRET or "test-secret"
    with patch.object(settings, "CRON_SECRET", "correct-secret"):
        # Missing header
        res1 = client.post("/internal/cron/missed-doses")
        assert res1.status_code == 401
        assert res1.json()["error"]["code"] == "AUTH_ERROR"

        # Wrong secret
        res2 = client.post(
            "/internal/cron/missed-doses",
            headers={"X-Cron-Secret": "wrong-secret"},
        )
        assert res2.status_code == 401
        assert res2.json()["error"]["code"] == "AUTH_ERROR"

        # Correct secret
        res3 = client.post(
            "/internal/cron/missed-doses",
            headers={"X-Cron-Secret": "correct-secret"},
        )
        assert res3.status_code == 200
        data = res3.json()
        assert "doses_marked_missed" in data


# 2. test_marks_overdue_pending_as_missed
def test_marks_overdue_pending_as_missed(client: TestClient, fake_db: FakeFirestore) -> None:
    """Overdue pending doses past now - MISSED_GRACE_MINUTES are marked missed."""
    _setup_patient(fake_db, "p1", "Rahela")
    _setup_guardian(fake_db, "g1", "Sajid")
    _setup_link(fake_db, "g1", "p1", "active")

    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)
    # 45 minutes ago -> past 30 min grace period
    overdue_time = now - timedelta(minutes=45)
    dose_id = "20261022_0915_med-1"
    _seed_dose(fake_db, "p1", dose_id, "Metformin", to_iso_dhaka(overdue_time), "pending")
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=1, pending=1, missed=0, taken=0)

    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send"),
    ):
        res = client.post(
            "/internal/cron/missed-doses",
            headers={"X-Cron-Secret": "secret-123"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["doses_marked_missed"] == 1
        assert data["patients_alerted"] == 1

        # Check dose updated in Firestore
        dose_in_db = fake_db.store["users/p1/dose_logs"][dose_id]
        assert dose_in_db["status"] == "missed"
        assert dose_in_db["marked_missed_at"] is not None


# 3. test_does_not_touch_taken_or_future_doses
def test_does_not_touch_taken_or_future_doses(client: TestClient, fake_db: FakeFirestore) -> None:
    """Cron does not touch taken doses or future doses."""
    _setup_patient(fake_db, "p1", "Rahela")
    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)

    # Taken dose 45 minutes ago
    taken_time = now - timedelta(minutes=45)
    _seed_dose(fake_db, "p1", "dose-taken", "Napa", to_iso_dhaka(taken_time), "taken")

    # Future pending dose 2 hours from now
    future_time = now + timedelta(hours=2)
    _seed_dose(fake_db, "p1", "dose-future", "Seclo", to_iso_dhaka(future_time), "pending")

    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send"),
    ):
        res = client.post(
            "/internal/cron/missed-doses",
            headers={"X-Cron-Secret": "secret-123"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["doses_marked_missed"] == 0

        # Statuses unchanged
        assert fake_db.store["users/p1/dose_logs"]["dose-taken"]["status"] == "taken"
        assert fake_db.store["users/p1/dose_logs"]["dose-future"]["status"] == "pending"


# 4. test_grace_period_respected
def test_grace_period_respected(client: TestClient, fake_db: FakeFirestore) -> None:
    """Doses within the grace period (e.g. 20 min ago < 30 min) remain pending."""
    _setup_patient(fake_db, "p1", "Rahela")
    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)

    # Dose A: 35 minutes ago (> 30 min grace period) -> Overdue
    dose_a_time = now - timedelta(minutes=35)
    _seed_dose(fake_db, "p1", "dose-a", "Med A", to_iso_dhaka(dose_a_time), "pending")

    # Dose B: 20 minutes ago (< 30 min grace period) -> Within grace period
    dose_b_time = now - timedelta(minutes=20)
    _seed_dose(fake_db, "p1", "dose-b", "Med B", to_iso_dhaka(dose_b_time), "pending")

    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=2, pending=2, missed=0, taken=0)

    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send"),
    ):
        res = client.post(
            "/internal/cron/missed-doses",
            headers={"X-Cron-Secret": "secret-123"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["doses_marked_missed"] == 1

        assert fake_db.store["users/p1/dose_logs"]["dose-a"]["status"] == "missed"
        assert fake_db.store["users/p1/dose_logs"]["dose-b"]["status"] == "pending"


# 5. test_summary_counts_updated
def test_summary_counts_updated(client: TestClient, fake_db: FakeFirestore) -> None:
    """Marking a dose missed updates daily_summary (missed +1, pending -1)."""
    _setup_patient(fake_db, "p1", "Rahela")
    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)

    overdue_time = now - timedelta(minutes=40)
    _seed_dose(fake_db, "p1", "dose-1", "Metformin", to_iso_dhaka(overdue_time), "pending")
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=2, pending=2, missed=0, taken=0)

    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send"),
    ):
        res = client.post(
            "/internal/cron/missed-doses",
            headers={"X-Cron-Secret": "secret-123"},
        )
        assert res.status_code == 200

        summary = fake_db.store["users/p1/daily_summaries"]["2026-10-22"]
        assert summary["missed_doses"] == 1
        assert summary["pending_doses"] == 1


# 6. test_one_push_per_patient_with_many_missed_doses
def test_one_push_per_patient_with_many_missed_doses(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """When a patient has multiple overdue doses, active guardians receive only ONE push."""
    _setup_patient(fake_db, "p1", "Rahela")
    _setup_guardian(fake_db, "g1", "Sajid")
    _setup_link(fake_db, "g1", "p1", "active")

    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)
    # 3 overdue doses for p1
    _seed_dose(fake_db, "p1", "d1", "Med1", to_iso_dhaka(now - timedelta(minutes=60)))
    _seed_dose(fake_db, "p1", "d2", "Med2", to_iso_dhaka(now - timedelta(minutes=50)))
    _seed_dose(fake_db, "p1", "d3", "Med3", to_iso_dhaka(now - timedelta(minutes=40)))
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=3, pending=3, missed=0, taken=0)

    mock_send = MagicMock()
    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send", mock_send),
    ):
        res = client.post(
            "/internal/cron/missed-doses",
            headers={"X-Cron-Secret": "secret-123"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["doses_marked_missed"] == 3
        assert data["patients_alerted"] == 1

        # Exactly 1 push sent to g1
        assert mock_send.call_count == 1


# 7. test_second_run_sends_no_duplicates
def test_second_run_sends_no_duplicates(client: TestClient, fake_db: FakeFirestore) -> None:
    """Running the missed-dose cron twice never alerts twice for the same doses."""
    _setup_patient(fake_db, "p1", "Rahela")
    _setup_guardian(fake_db, "g1", "Sajid")
    _setup_link(fake_db, "g1", "p1", "active")

    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)
    _seed_dose(fake_db, "p1", "d1", "Med1", to_iso_dhaka(now - timedelta(minutes=45)))
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=1, pending=1, missed=0, taken=0)

    mock_send = MagicMock()
    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send", mock_send),
    ):
        # Run 1
        res1 = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "secret-123"})
        assert res1.status_code == 200
        assert res1.json()["doses_marked_missed"] == 1
        assert res1.json()["patients_alerted"] == 1
        assert mock_send.call_count == 1

        # Run 2
        res2 = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "secret-123"})
        assert res2.status_code == 200
        assert res2.json()["doses_marked_missed"] == 0
        assert res2.json()["patients_alerted"] == 0
        # Call count remains 1, no duplicate push
        assert mock_send.call_count == 1


# 8. test_no_guardians_no_error
def test_no_guardians_no_error(client: TestClient, fake_db: FakeFirestore) -> None:
    """If patient has no active guardians, skip push, log alert, and count in skipped_no_guardians."""
    _setup_patient(fake_db, "p1", "Rahela")
    # No guardian setup
    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)
    _seed_dose(fake_db, "p1", "d1", "Med1", to_iso_dhaka(now - timedelta(minutes=45)))
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=1, pending=1, missed=0, taken=0)

    mock_send = MagicMock()
    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send", mock_send),
    ):
        res = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "secret-123"})
        assert res.status_code == 200
        data = res.json()
        assert data["doses_marked_missed"] == 1
        assert data["skipped_no_guardians"] == 1
        assert data["patients_alerted"] == 0
        assert mock_send.call_count == 0

        # Check alert doc logged in alerts collection
        alerts = fake_db.store.get("alerts", {})
        assert len(alerts) == 1
        alert = next(iter(alerts.values()))
        assert alert["type"] == "missed_dose"
        assert alert["patient_id"] == "p1"
        assert alert["delivery_status"] == "skipped_no_guardians"


# 9. test_revoked_guardian_not_notified
def test_revoked_guardian_not_notified(client: TestClient, fake_db: FakeFirestore) -> None:
    """Guardians with revoked or pending links are NOT sent push notifications."""
    _setup_patient(fake_db, "p1", "Rahela")
    _setup_guardian(fake_db, "g1", "Sajid")
    _setup_link(fake_db, "g1", "p1", "revoked", link_id="link-revoked")

    _setup_guardian(fake_db, "g2", "Fatema")
    _setup_link(fake_db, "g2", "p1", "pending", link_id="link-pending")

    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)
    _seed_dose(fake_db, "p1", "d1", "Med1", to_iso_dhaka(now - timedelta(minutes=45)))
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=1, pending=1, missed=0, taken=0)

    mock_send = MagicMock()
    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send", mock_send),
    ):
        res = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "secret-123"})
        assert res.status_code == 200
        data = res.json()
        assert data["doses_marked_missed"] == 1
        assert data["skipped_no_guardians"] == 1
        assert data["patients_alerted"] == 0
        assert mock_send.call_count == 0


# 10. test_push_failure_does_not_fail_job
def test_push_failure_does_not_fail_job(client: TestClient, fake_db: FakeFirestore) -> None:
    """FCM push failures mark the alert failed and do NOT fail the cron job."""
    _setup_patient(fake_db, "p1", "Rahela")
    _setup_guardian(fake_db, "g1", "Sajid")
    _setup_link(fake_db, "g1", "p1", "active")

    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)
    _seed_dose(fake_db, "p1", "d1", "Med1", to_iso_dhaka(now - timedelta(minutes=45)))
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=1, pending=1, missed=0, taken=0)

    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send", side_effect=Exception("FCM service unavailable")),
    ):
        res = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "secret-123"})
        assert res.status_code == 200
        data = res.json()
        assert data["doses_marked_missed"] == 1
        assert data["alerts_failed"] == 1
        assert data["patients_alerted"] == 0

        # Alert is marked failed in alerts collection
        alerts = fake_db.store.get("alerts", {})
        assert len(alerts) == 1
        alert = next(iter(alerts.values()))
        assert alert["delivery_status"] == "failed"
        assert alert["delivered"] is False


# 11. test_push_has_no_medicine_name
def test_push_has_no_medicine_name(client: TestClient, fake_db: FakeFirestore) -> None:
    """Push notifications must be generic: no medicine names in title, body, or data payload."""
    _setup_patient(fake_db, "p1", "Rahela Begum")
    _setup_guardian(fake_db, "g1", "Sajid", language="en")
    _setup_link(fake_db, "g1", "p1", "active")

    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)
    sensitive_med_name = "Insulin Glargine 100IU"
    _seed_dose(fake_db, "p1", "d1", sensitive_med_name, to_iso_dhaka(now - timedelta(minutes=45)))
    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=1, pending=1, missed=0, taken=0)

    captured_messages = []

    def mock_send(msg: Any) -> str:
        captured_messages.append(msg)
        return "msg-id-123"

    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send", side_effect=mock_send),
    ):
        res = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "secret-123"})
        assert res.status_code == 200
        assert len(captured_messages) == 1

        fcm_msg = captured_messages[0]
        title = fcm_msg.notification.title
        body = fcm_msg.notification.body
        data = fcm_msg.data

        # MUST NOT contain medicine name
        assert sensitive_med_name.lower() not in title.lower()
        assert "insulin" not in title.lower()
        assert sensitive_med_name.lower() not in body.lower()
        assert "insulin" not in body.lower()
        for v in data.values():
            assert sensitive_med_name.lower() not in str(v).lower()
            assert "insulin" not in str(v).lower()

        # Generic title and body
        assert "Rahela Begum missed a dose" in title
        assert "Open ShebaBondhu to see details" in body

        # Data payload: type "missed_dose", patient_id, alert_id
        assert data["type"] == "missed_dose"
        assert data["patient_id"] == "p1"
        assert "alert_id" in data


# 12. test_taken_late_sends_push
def test_taken_late_sends_push(client: TestClient, fake_db: FakeFirestore) -> None:
    """When a missed dose is marked taken, active guardians get a dose_taken_late push."""
    _setup_patient(fake_db, "p1", "Rahela")
    _setup_guardian(fake_db, "g1", "Sajid", language="en")
    _setup_link(fake_db, "g1", "p1", "active")

    now = datetime(2026, 10, 22, 11, 0, 0, tzinfo=DHAKA_TZ)
    today = "2026-10-22"
    dose_id = "20261022_0800_med-1"

    # Seed dose as missed
    _seed_dose(
        fake_db,
        "p1",
        dose_id,
        "Metformin",
        f"{today}T08:00:00+06:00",
        status="missed",
    )
    _seed_daily_summary(fake_db, "p1", today, total=1, pending=0, missed=1, taken=0)

    captured_messages = []

    def mock_send(msg: Any) -> str:
        captured_messages.append(msg)
        return "msg-id-456"

    with (
        patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": "p1", "email": "p1@example.com"},
        ),
        patch("app.modules.medicine.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send", side_effect=mock_send),
    ):
        res = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id, "taken_at": f"{today}T11:00:00+06:00"},
            headers={"Authorization": "Bearer token-p1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["status"] == "taken"
        assert data["taken_late"] is True

        # Guardian received push of type dose_taken_late
        assert len(captured_messages) == 1
        msg = captured_messages[0]
        assert "Rahela took the dose" in msg.notification.title
        assert "Open ShebaBondhu to see details" in msg.notification.body
        assert msg.data["type"] == "dose_taken_late"
        assert msg.data["patient_id"] == "p1"
        assert "dose_log_id" in msg.data
        # No medicine names in push notification
        assert "metformin" not in msg.notification.title.lower()
        assert "metformin" not in msg.notification.body.lower()


# 13. test_max_doses_per_run
def test_max_doses_per_run(client: TestClient, fake_db: FakeFirestore) -> None:
    """Cron processes at most 500 overdue doses per run."""
    _setup_patient(fake_db, "p1", "Rahela")
    now = datetime(2026, 10, 22, 10, 0, 0, tzinfo=DHAKA_TZ)

    # Seed 520 overdue doses
    for i in range(520):
        sched_time = now - timedelta(minutes=40 + i)
        dose_id = f"20261022_{i:04d}_med-1"
        _seed_dose(fake_db, "p1", dose_id, f"Med {i}", to_iso_dhaka(sched_time), "pending")

    _seed_daily_summary(fake_db, "p1", "2026-10-22", total=520, pending=520, missed=0, taken=0)

    settings = get_settings()
    with (
        patch.object(settings, "CRON_SECRET", "secret-123"),
        patch("app.modules.cron.service.now_dhaka", return_value=now),
        patch("app.modules.medicine.repository.now_dhaka", return_value=now),
        patch("app.agents.guardian_alert.now_dhaka", return_value=now),
        patch("firebase_admin.messaging.send"),
    ):
        res = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "secret-123"})
        assert res.status_code == 200
        data = res.json()
        # Processed at most 500
        assert data["doses_marked_missed"] == 500

        # Remaining 20 are still pending
        doses_store = fake_db.store["users/p1/dose_logs"]
        pending_count = sum(1 for d in doses_store.values() if d["status"] == "pending")
        missed_count = sum(1 for d in doses_store.values() if d["status"] == "missed")
        assert missed_count == 500
        assert pending_count == 20
