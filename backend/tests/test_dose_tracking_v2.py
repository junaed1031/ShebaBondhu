from contextlib import contextmanager
from datetime import datetime, timedelta
from typing import Any, Iterator
from unittest.mock import MagicMock, patch

from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from app.modules.cron.router import get_now as cron_get_now
from app.modules.guardian.router import get_now as guardian_get_now
from app.modules.medicine.adherence import compute_adherence
from app.modules.medicine.router import get_now as medicine_get_now
from tests.conftest import FakeFirestore

DAY_STR = "2026-11-20"
DAY_COMPACT = "20261120"


def _dhaka(hour: int, minute: int = 0, second: int = 0, day: int = 20) -> datetime:
    return datetime(2026, 11, day, hour, minute, second, tzinfo=DHAKA_TZ)


@contextmanager
def _as_user(test_app: Any, uid: str, now: datetime) -> Iterator[None]:
    test_app.dependency_overrides[medicine_get_now] = lambda: now
    test_app.dependency_overrides[cron_get_now] = lambda: now
    test_app.dependency_overrides[guardian_get_now] = lambda: now
    try:
        with patch(
            "firebase_admin.auth.verify_id_token",
            return_value={"uid": uid, "email": f"{uid}@example.com"},
        ):
            yield
    finally:
        test_app.dependency_overrides.pop(medicine_get_now, None)
        test_app.dependency_overrides.pop(cron_get_now, None)
        test_app.dependency_overrides.pop(guardian_get_now, None)


def _auth(uid: str) -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


def _seed_patient(
    fake_db: FakeFirestore, uid: str = "p1", name: str = "Rahela Begum"
) -> None:
    fake_db.store.setdefault("users", {})[uid] = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "role": "patient",
        "language": "bn",
        "is_active": True,
    }


def _seed_guardian(
    fake_db: FakeFirestore,
    guardian_id: str = "g1",
    patient_id: str = "p1",
    language: str = "en",
    link_id: str = "link-1",
) -> None:
    fake_db.store.setdefault("users", {})[guardian_id] = {
        "uid": guardian_id,
        "email": f"{guardian_id}@example.com",
        "name": "Sajid",
        "role": "guardian",
        "language": language,
        "is_active": True,
    }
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
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "active",
        "created_at": f"{DAY_STR}T00:00:00+06:00",
    }


def _seed_medicine(
    fake_db: FakeFirestore,
    patient_id: str = "p1",
    med_id: str = "med-1",
    name: str = "Metformin",
    dose: str = "500mg",
    times: list[str] | None = None,
) -> None:
    fake_db.store.setdefault(f"users/{patient_id}/medicines", {})[med_id] = {
        "id": med_id,
        "name": name,
        "dose": dose,
        "frequency": "once",
        "times": times or ["08:00"],
        "is_active": True,
        "start_date": DAY_STR,
        "end_date": None,
    }


def _seed_dose(
    fake_db: FakeFirestore,
    patient_id: str = "p1",
    dose_id: str = f"{DAY_COMPACT}_0800_med-1",
    med_id: str = "med-1",
    med_name: str = "Metformin",
    scheduled_date: str = DAY_STR,
    scheduled_time: str = "08:00",
    status: str = "pending",
    missed_alert_sent_at: str | None = None,
    marked_missed_at: str | None = None,
    status_history: list[dict[str, str]] | None = None,
) -> dict[str, Any]:
    doc = {
        "id": dose_id,
        "medicine_id": med_id,
        "medicine_name": med_name,
        "scheduled_date": scheduled_date,
        "scheduled_time": scheduled_time,
        "scheduled_at": f"{scheduled_date}T{scheduled_time}:00+06:00",
        "status": status,
        "taken_at": None,
        "recorded_at": None,
        "is_late": False,
        "taken_late": False,
        "recorded_after_alert": False,
        "marked_missed_at": marked_missed_at,
        "missed_alert_sent_at": missed_alert_sent_at,
        "status_history": list(status_history or []),
        "created_at": f"{scheduled_date}T00:00:00+06:00",
    }
    fake_db.store.setdefault(f"users/{patient_id}/dose_logs", {})[dose_id] = doc
    return doc


def _seed_summary(
    fake_db: FakeFirestore,
    patient_id: str = "p1",
    date_str: str = DAY_STR,
    total: int = 1,
    taken: int = 0,
    missed: int = 0,
    pending: int = 1,
    late_count: int = 0,
) -> dict[str, Any]:
    doc = {
        "date": date_str,
        "total_doses": total,
        "taken_doses": taken,
        "missed_doses": missed,
        "pending_doses": pending,
        "due_doses": taken + missed,
        "late_count": late_count,
        "adherence_pct": None,
        "adherence_status": "green",
        "updated_at": f"{date_str}T00:00:00+06:00",
    }
    fake_db.store.setdefault(f"users/{patient_id}/daily_summaries", {})[date_str] = doc
    return doc


# 1. test_early_window_rejected_with_available_from
def test_early_window_rejected_with_available_from(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_medicine(fake_db, times=["08:00"])
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00")
    _seed_summary(fake_db)

    # Scheduled 08:00 -> DOSE_EARLY_WINDOW_MINUTES=60 -> available_from is 07:00
    too_early_now = _dhaka(6, 59)
    with _as_user(test_app, "p1", too_early_now):
        # Also verify GET /medicines/doses/today includes v2 fields
        today_res = client.get("/medicines/doses/today", headers=_auth("p1"))
        assert today_res.status_code == 200
        dose_item = today_res.json()["doses"][0]
        assert dose_item["available_from"] == f"{DAY_STR}T07:00:00+06:00"
        assert dose_item["can_undo"] is False
        assert dose_item["taken_at"] is None
        assert dose_item["recorded_at"] is None
        assert dose_item["is_late"] is False
        assert dose_item["recorded_after_alert"] is False

        res = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id},
            headers=_auth("p1"),
        )
        assert res.status_code == 422
        err = res.json()["error"]
        assert err["code"] == "TOO_EARLY"
        assert err["details"]["available_from"] == f"{DAY_STR}T07:00:00+06:00"

    # Exactly at available_from (07:00) succeeds
    exact_now = _dhaka(7, 0)
    with _as_user(test_app, "p1", exact_now):
        ok = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id},
            headers=_auth("p1"),
        )
        assert ok.status_code == 200
        assert ok.json()["status"] == "taken"


# 2. test_taken_at_defaults_to_now
def test_taken_at_defaults_to_now(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00")
    _seed_summary(fake_db)

    sim_now = _dhaka(8, 10, 15)
    with _as_user(test_app, "p1", sim_now):
        res = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id},
            headers=_auth("p1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["taken_at"] == to_iso_dhaka(sim_now)
        assert body["recorded_at"] == to_iso_dhaka(sim_now)
        assert body["is_late"] is False
        assert body["can_undo"] is False


# 3. test_taken_at_on_time_is_not_late
def test_taken_at_on_time_is_not_late(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00")
    _seed_summary(fake_db)

    # Boundary: scheduled 08:00 + 30 min grace = 08:30 (not strictly after -> not late)
    sim_now = _dhaka(8, 30, 0)
    with _as_user(test_app, "p1", sim_now):
        res = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id, "taken_at": f"{DAY_STR}T08:30:00+06:00"},
            headers=_auth("p1"),
        )
        assert res.status_code == 200
        body = res.json()
        assert body["is_late"] is False
        assert body["taken_late"] is False
        assert fake_db.store["users/p1/daily_summaries"][DAY_STR]["late_count"] == 0


# 4. test_late_computed_by_time_not_cron_state
def test_late_computed_by_time_not_cron_state(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    # Case A: still pending (cron hasn't run), but taken_at is 08:31 (> 08:30) -> is_late = True
    dose_pending = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_pending, med_id="med-1", scheduled_time="08:00", status="pending")

    # Case B: cron already marked missed, but patient says they took it on time at 08:15 -> is_late = False
    dose_missed = f"{DAY_COMPACT}_0800_med-2"
    _seed_dose(
        fake_db,
        dose_id=dose_missed,
        med_id="med-2",
        med_name="Amlodipine",
        scheduled_time="08:00",
        status="missed",
        marked_missed_at=f"{DAY_STR}T08:35:00+06:00",
        missed_alert_sent_at=f"{DAY_STR}T08:35:00+06:00",
    )
    _seed_summary(fake_db, total=2, pending=1, missed=1, taken=0)

    sim_now = _dhaka(9, 0)
    with _as_user(test_app, "p1", sim_now):
        with patch("firebase_admin.messaging.send"):
            res_a = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_pending, "taken_at": f"{DAY_STR}T08:31:00+06:00"},
                headers=_auth("p1"),
            )
            res_b = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_missed, "taken_at": f"{DAY_STR}T08:15:00+06:00"},
                headers=_auth("p1"),
            )

    assert res_a.status_code == 200
    assert res_a.json()["is_late"] is True

    assert res_b.status_code == 200
    assert res_b.json()["is_late"] is False
    assert res_b.json()["recorded_after_alert"] is True

    # Adherence counts both taken doses (late or not) as taken (100%)
    doses = list(fake_db.store["users/p1/dose_logs"].values())
    adh = compute_adherence(doses, sim_now)
    assert adh["taken"] == 2
    assert adh["due"] == 2
    assert adh["adherence_pct"] == 100
    assert adh["late_count"] == 1


# 5. test_late_push_when_not_alerted
def test_late_push_when_not_alerted(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g-en", language="en", link_id="link-en")
    _seed_guardian(fake_db, guardian_id="g-bn", language="bn", link_id="link-bn")

    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00", status="pending")
    _seed_summary(fake_db)

    sent_msgs: list[Any] = []
    with _as_user(test_app, "p1", _dhaka(8, 45)):
        with patch("firebase_admin.messaging.send", side_effect=lambda m: sent_msgs.append(m) or "ok"):
            res = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id, "taken_at": f"{DAY_STR}T08:45:00+06:00"},
                headers=_auth("p1"),
            )
    assert res.status_code == 200
    assert res.json()["is_late"] is True
    assert res.json()["recorded_after_alert"] is False

    assert len(sent_msgs) == 2
    titles = {m.notification.title for m in sent_msgs}
    assert "Rahela Begum took the dose late" in titles
    assert any("দেরিতে ডোজ" in t for t in titles)
    for m in sent_msgs:
        assert m.data["type"] == "dose_taken_late"

    # Push failure must never fail the endpoint
    dose_id_2 = f"{DAY_COMPACT}_1200_med-2"
    _seed_dose(fake_db, dose_id=dose_id_2, med_id="med-2", scheduled_time="12:00", status="pending")
    with _as_user(test_app, "p1", _dhaka(12, 45)):
        with patch("firebase_admin.messaging.send", side_effect=RuntimeError("FCM down")):
            res2 = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id_2},
                headers=_auth("p1"),
            )
    assert res2.status_code == 200


# 6. test_on_time_no_push
def test_on_time_no_push(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g1", language="en")
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00", status="pending")
    _seed_summary(fake_db)

    mock_send = MagicMock()
    with _as_user(test_app, "p1", _dhaka(8, 10)):
        with patch("firebase_admin.messaging.send", mock_send):
            res = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id},
                headers=_auth("p1"),
            )
    assert res.status_code == 200
    assert res.json()["is_late"] is False
    assert res.json()["recorded_after_alert"] is False
    assert mock_send.call_count == 0
    assert len(fake_db.store.get("alerts", {})) == 0


# 7. test_recorded_after_alert_on_time_sends_confirmed_update
def test_recorded_after_alert_on_time_sends_confirmed_update(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g1", language="en")
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(
        fake_db,
        dose_id=dose_id,
        scheduled_time="08:00",
        status="missed",
        marked_missed_at=f"{DAY_STR}T08:40:00+06:00",
        missed_alert_sent_at=f"{DAY_STR}T08:40:00+06:00",
    )
    _seed_summary(fake_db, total=1, missed=1, pending=0, taken=0)
    fake_db.store.setdefault("alerts", {})["alert-missed-1"] = {
        "id": "alert-missed-1",
        "type": "missed_dose",
        "patient_id": "p1",
        "dose_log_ids": [dose_id],
        "created_at": f"{DAY_STR}T08:40:00+06:00",
    }

    sent_msgs: list[Any] = []
    with _as_user(test_app, "p1", _dhaka(9, 15)):
        with patch("firebase_admin.messaging.send", side_effect=lambda m: sent_msgs.append(m) or "ok"):
            res = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id, "taken_at": f"{DAY_STR}T08:10:00+06:00"},
                headers=_auth("p1"),
            )
    assert res.status_code == 200
    body = res.json()
    assert body["is_late"] is False
    assert body["recorded_after_alert"] is True

    assert len(sent_msgs) == 1
    msg = sent_msgs[0]
    assert msg.data["type"] == "dose_confirmed"
    assert msg.notification.title == "Rahela Begum had taken the dose (recorded late)"

    # Related missed_dose alert updated + new dose_confirmed alert created
    missed_alert = fake_db.store["alerts"]["alert-missed-1"]
    assert missed_alert["resolution_status"] == "dose_confirmed"
    assert missed_alert["resolved_at"] == f"{DAY_STR}T09:15:00+06:00"
    new_alerts = [a for k, a in fake_db.store["alerts"].items() if k != "alert-missed-1"]
    assert len(new_alerts) == 1
    assert new_alerts[0]["type"] == "dose_confirmed"
    assert missed_alert["followup_alert_id"] == new_alerts[0]["id"]


# 8. test_recorded_after_alert_late_sends_late_push
def test_recorded_after_alert_late_sends_late_push(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g1", language="en")
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(
        fake_db,
        dose_id=dose_id,
        scheduled_time="08:00",
        status="missed",
        marked_missed_at=f"{DAY_STR}T08:40:00+06:00",
        missed_alert_sent_at=f"{DAY_STR}T08:40:00+06:00",
    )
    _seed_summary(fake_db, total=1, missed=1, pending=0, taken=0)
    fake_db.store.setdefault("alerts", {})["alert-missed-1"] = {
        "id": "alert-missed-1",
        "type": "missed_dose",
        "patient_id": "p1",
        "dose_log_ids": [dose_id],
        "created_at": f"{DAY_STR}T08:40:00+06:00",
    }

    sent_msgs: list[Any] = []
    with _as_user(test_app, "p1", _dhaka(9, 15)):
        with patch("firebase_admin.messaging.send", side_effect=lambda m: sent_msgs.append(m) or "ok"):
            res = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id, "taken_at": f"{DAY_STR}T09:10:00+06:00"},
                headers=_auth("p1"),
            )
    assert res.status_code == 200
    body = res.json()
    assert body["is_late"] is True
    assert body["recorded_after_alert"] is True

    assert len(sent_msgs) == 1
    msg = sent_msgs[0]
    assert msg.data["type"] == "dose_taken_late"
    assert msg.notification.title == "Rahela Begum took the dose late"

    missed_alert = fake_db.store["alerts"]["alert-missed-1"]
    assert missed_alert["resolution_status"] == "dose_taken_late"


# 9. test_future_time_rejected
def test_future_time_rejected(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00")
    _seed_summary(fake_db)

    sim_now = _dhaka(8, 0, 0)
    with _as_user(test_app, "p1", sim_now):
        # 2 minutes and 1 second in the future -> 422 FUTURE_TIME
        res_bad = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id, "taken_at": to_iso_dhaka(sim_now + timedelta(minutes=2, seconds=1))},
            headers=_auth("p1"),
        )
        assert res_bad.status_code == 422
        assert res_bad.json()["error"]["code"] == "FUTURE_TIME"

        # Exactly +2 minutes is allowed
        res_ok = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id, "taken_at": to_iso_dhaka(sim_now + timedelta(minutes=2))},
            headers=_auth("p1"),
        )
        assert res_ok.status_code == 200


# 10. test_other_day_rejected
def test_other_day_rejected(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    today_dose = f"{DAY_COMPACT}_0800_med-1"
    yesterday_dose = "20261119_2330_med-1"
    _seed_dose(fake_db, dose_id=today_dose, scheduled_date=DAY_STR, scheduled_time="08:00")
    _seed_dose(fake_db, dose_id=yesterday_dose, scheduled_date="2026-11-19", scheduled_time="23:30")
    _seed_summary(fake_db)

    sim_now = _dhaka(8, 10)
    with _as_user(test_app, "p1", sim_now):
        # taken_at on previous Asia/Dhaka day rejected
        res_prev_taken = client.post(
            "/medicines/doses",
            json={"dose_log_id": today_dose, "taken_at": "2026-11-19T23:55:00+06:00"},
            headers=_auth("p1"),
        )
        assert res_prev_taken.status_code == 422

        # Dose scheduled on another Asia/Dhaka day rejected
        res_other_dose = client.post(
            "/medicines/doses",
            json={"dose_log_id": yesterday_dose},
            headers=_auth("p1"),
        )
        assert res_other_dose.status_code == 422

    # Midnight edge: dose scheduled 00:15 on DAY_STR cannot use 23:50 of prior day
    midnight_dose = f"{DAY_COMPACT}_0015_med-2"
    _seed_dose(fake_db, dose_id=midnight_dose, med_id="med-2", scheduled_date=DAY_STR, scheduled_time="00:15")
    with _as_user(test_app, "p1", _dhaka(0, 20)):
        res_cross = client.post(
            "/medicines/doses",
            json={"dose_log_id": midnight_dose, "taken_at": "2026-11-19T23:50:00+06:00"},
            headers=_auth("p1"),
        )
        assert res_cross.status_code == 422


# 11. test_idempotent_second_tap
def test_idempotent_second_tap(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g1", language="en")
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00")
    _seed_summary(fake_db)

    mock_send = MagicMock()
    with _as_user(test_app, "p1", _dhaka(8, 45)):
        with patch("firebase_admin.messaging.send", mock_send):
            r1 = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id, "taken_at": f"{DAY_STR}T08:45:00+06:00"},
                headers=_auth("p1"),
            )
    with _as_user(test_app, "p1", _dhaka(8, 50)):
        with patch("firebase_admin.messaging.send", mock_send):
            r2 = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id, "taken_at": f"{DAY_STR}T08:50:00+06:00"},
                headers=_auth("p1"),
            )

    assert r1.status_code == 200
    assert r2.status_code == 200
    assert r2.json() == r1.json()
    assert mock_send.call_count == 1
    assert fake_db.store["users/p1/daily_summaries"][DAY_STR]["taken_doses"] == 1
    assert fake_db.store["users/p1/daily_summaries"][DAY_STR]["late_count"] == 1
    assert len(fake_db.store["users/p1/dose_logs"][dose_id]["status_history"]) == 1


# 12. test_summary_counts_for_each_transition
def test_summary_counts_for_each_transition(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    # 4 doses: pending on-time, pending late, missed on-time, missed late
    d1 = f"{DAY_COMPACT}_0800_med-1"
    d2 = f"{DAY_COMPACT}_0900_med-2"
    d3 = f"{DAY_COMPACT}_1000_med-3"
    d4 = f"{DAY_COMPACT}_1100_med-4"
    _seed_dose(fake_db, dose_id=d1, med_id="med-1", scheduled_time="08:00", status="pending")
    _seed_dose(fake_db, dose_id=d2, med_id="med-2", scheduled_time="09:00", status="pending")
    _seed_dose(fake_db, dose_id=d3, med_id="med-3", scheduled_time="10:00", status="missed", missed_alert_sent_at=f"{DAY_STR}T10:35:00+06:00")
    _seed_dose(fake_db, dose_id=d4, med_id="med-4", scheduled_time="11:00", status="missed", missed_alert_sent_at=f"{DAY_STR}T11:35:00+06:00")
    _seed_summary(fake_db, total=4, pending=2, missed=2, taken=0, late_count=0)

    sim_now = _dhaka(12, 0)
    with _as_user(test_app, "p1", sim_now):
        with patch("firebase_admin.messaging.send"):
            client.post("/medicines/doses", json={"dose_log_id": d1, "taken_at": f"{DAY_STR}T08:10:00+06:00"}, headers=_auth("p1"))
            s = fake_db.store["users/p1/daily_summaries"][DAY_STR]
            assert (s["taken_doses"], s["pending_doses"], s["missed_doses"], s["late_count"]) == (1, 1, 2, 0)

            client.post("/medicines/doses", json={"dose_log_id": d2, "taken_at": f"{DAY_STR}T09:45:00+06:00"}, headers=_auth("p1"))
            s = fake_db.store["users/p1/daily_summaries"][DAY_STR]
            assert (s["taken_doses"], s["pending_doses"], s["missed_doses"], s["late_count"]) == (2, 0, 2, 1)

            client.post("/medicines/doses", json={"dose_log_id": d3, "taken_at": f"{DAY_STR}T10:15:00+06:00"}, headers=_auth("p1"))
            s = fake_db.store["users/p1/daily_summaries"][DAY_STR]
            assert (s["taken_doses"], s["pending_doses"], s["missed_doses"], s["late_count"]) == (3, 0, 1, 1)

            client.post("/medicines/doses", json={"dose_log_id": d4, "taken_at": f"{DAY_STR}T11:45:00+06:00"}, headers=_auth("p1"))
            s = fake_db.store["users/p1/daily_summaries"][DAY_STR]
            assert (s["taken_doses"], s["pending_doses"], s["missed_doses"], s["late_count"]) == (4, 0, 0, 2)
            assert s["adherence_pct"] == 100
            assert s["adherence_status"] == "green"


# 13. test_cron_does_not_repeat_missed_alert
def test_cron_does_not_repeat_missed_alert(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g1", language="en")
    dose_1 = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(fake_db, dose_id=dose_1, scheduled_time="08:00", status="pending")
    _seed_summary(fake_db, total=1, pending=1)

    settings = get_settings()
    mock_send = MagicMock()
    run1_now = _dhaka(9, 0)

    with _as_user(test_app, "p1", run1_now):
        with (
            patch.object(settings, "CRON_SECRET", "cron-sec"),
            patch("firebase_admin.messaging.send", mock_send),
        ):
            r1 = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "cron-sec"})
            assert r1.status_code == 200
            assert r1.json()["doses_marked_missed"] == 1
            assert r1.json()["patients_alerted"] == 1
            assert mock_send.call_count == 1
            assert fake_db.store["users/p1/dose_logs"][dose_1]["missed_alert_sent_at"] == to_iso_dhaka(run1_now)

            # Even if a dose with missed_alert_sent_at is pending again, cron must NOT send a second missed alert
            fake_db.store["users/p1/dose_logs"][dose_1]["status"] = "pending"
            r2 = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "cron-sec"})
            assert r2.status_code == 200
            assert r2.json()["doses_marked_missed"] == 1
            assert r2.json()["patients_alerted"] == 0
            assert mock_send.call_count == 1


# 14. test_guardian_dose_fields_allowlist
def test_guardian_dose_fields_allowlist(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g1", language="en")
    _seed_medicine(fake_db, med_id="med-1", name="Metformin", dose="500mg", times=["08:00"])
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    _seed_dose(
        fake_db,
        dose_id=dose_id,
        scheduled_time="08:00",
        status="missed",
        marked_missed_at=f"{DAY_STR}T08:40:00+06:00",
        missed_alert_sent_at=f"{DAY_STR}T08:40:00+06:00",
    )
    _seed_summary(fake_db, total=1, missed=1, pending=0)

    with _as_user(test_app, "p1", _dhaka(9, 10)):
        with patch("firebase_admin.messaging.send"):
            rec = client.post(
                "/medicines/doses",
                json={"dose_log_id": dose_id, "taken_at": f"{DAY_STR}T08:20:00+06:00"},
                headers=_auth("p1"),
            )
            assert rec.status_code == 200

    with _as_user(test_app, "g1", _dhaka(9, 15)):
        res = client.get("/guardian/patients/p1/status", headers=_auth("g1"))
    assert res.status_code == 200
    doses = res.json()["today"]["doses"]
    assert len(doses) == 1
    assert set(doses[0].keys()) == {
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
    assert doses[0]["recorded_at"] == f"{DAY_STR}T09:10:00+06:00"
    assert doses[0]["is_late"] is False
    assert doses[0]["recorded_after_alert"] is True
    assert "status_history" not in res.text
    assert "missed_alert_sent_at" not in res.text


# 15. test_status_history_capped
def test_status_history_capped(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    dose_id = f"{DAY_COMPACT}_0800_med-1"
    seed_history = [
        {"status": "pending", "at": f"{DAY_STR}T00:0{i}:00+06:00", "by": "system"}
        for i in range(10)
    ]
    _seed_dose(fake_db, dose_id=dose_id, scheduled_time="08:00", status_history=seed_history)
    _seed_summary(fake_db)

    with _as_user(test_app, "p1", _dhaka(8, 10)):
        res = client.post(
            "/medicines/doses",
            json={"dose_log_id": dose_id},
            headers=_auth("p1"),
        )
    assert res.status_code == 200
    history = fake_db.store["users/p1/dose_logs"][dose_id]["status_history"]
    assert len(history) == 10
    assert history[-1] == {
        "status": "taken",
        "at": f"{DAY_STR}T08:10:00+06:00",
        "by": "patient",
    }
    # Oldest entry (00:00:00) was evicted
    assert history[0]["at"] == f"{DAY_STR}T00:01:00+06:00"


# 16. test_push_has_no_medicine_name
def test_push_has_no_medicine_name(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_patient(fake_db)
    _seed_guardian(fake_db, guardian_id="g-en", language="en", link_id="link-en")
    _seed_guardian(fake_db, guardian_id="g-bn", language="bn", link_id="link-bn")

    secret_med = "Insulin Glargine 100IU"
    d_confirmed = f"{DAY_COMPACT}_0800_med-1"
    d_late = f"{DAY_COMPACT}_0900_med-2"
    _seed_dose(fake_db, dose_id=d_confirmed, med_id="med-1", med_name=secret_med, scheduled_time="08:00", status="pending")
    _seed_dose(fake_db, dose_id=d_late, med_id="med-2", med_name=secret_med, scheduled_time="09:00", status="pending")
    _seed_summary(fake_db, total=2, pending=2)

    settings = get_settings()
    captured: list[Any] = []

    # 1. Cron missed_dose push
    with _as_user(test_app, "p1", _dhaka(10, 0)):
        with (
            patch.object(settings, "CRON_SECRET", "cron-sec"),
            patch("firebase_admin.messaging.send", side_effect=lambda m: captured.append(m) or "ok"),
        ):
            r_cron = client.post("/internal/cron/missed-doses", headers={"X-Cron-Secret": "cron-sec"})
            assert r_cron.status_code == 200

    # 2. dose_confirmed + dose_taken_late pushes
    with _as_user(test_app, "p1", _dhaka(10, 10)):
        with patch("firebase_admin.messaging.send", side_effect=lambda m: captured.append(m) or "ok"):
            r_c = client.post(
                "/medicines/doses",
                json={"dose_log_id": d_confirmed, "taken_at": f"{DAY_STR}T08:10:00+06:00"},
                headers=_auth("p1"),
            )
            r_l = client.post(
                "/medicines/doses",
                json={"dose_log_id": d_late, "taken_at": f"{DAY_STR}T09:50:00+06:00"},
                headers=_auth("p1"),
            )
            assert r_c.status_code == 200
            assert r_l.status_code == 200

    assert len(captured) == 6  # 2 guardians * 3 alert events
    for msg in captured:
        assert "insulin" not in msg.notification.title.lower()
        assert "glargine" not in msg.notification.title.lower()
        assert "insulin" not in msg.notification.body.lower()
        assert "glargine" not in msg.notification.body.lower()
        for val in msg.data.values():
            assert "insulin" not in str(val).lower()
            assert "glargine" not in str(val).lower()
