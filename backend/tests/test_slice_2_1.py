from datetime import datetime
from typing import Any
from unittest.mock import patch

from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.core.datetime_utils import DHAKA_TZ, today_dhaka_str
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


def test_add_medicine(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /medicines creates a medicine schedule for patient with deterministic doses."""
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()

    payload = {
        "name": "Metformin",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "instructions": "After meals",
        "start_date": today,
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
    ):
        response = client.post(
            "/medicines",
            json=payload,
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert response.status_code == 201

        data = response.json()
        assert data["id"].startswith("med-")
        assert data["name"] == "Metformin"
        assert data["dose"] == "500mg"
        assert data["frequency"] == "twice"
        assert data["times"] == ["08:00", "20:00"]
        assert data["instructions"] == "After meals"
        assert data["prescribed_by"] == "self"
        assert data["start_date"] == today
        assert data["is_active"] is True
        assert "+06:00" in data["created_at"]
        assert "+06:00" in data["updated_at"]

        # Verify stored in Firestore
        med_col = fake_db.store.get("users/uid-patient-1/medicines", {})
        assert data["id"] in med_col
        stored_med = med_col[data["id"]]
        assert stored_med["name"] == "Metformin"

        # Verify daily summary exists
        summary_col = fake_db.store.get("users/uid-patient-1/daily_summaries", {})
        assert today in summary_col
        summary = summary_col[today]
        assert summary["total_doses"] == 2
        assert summary["pending_doses"] == 2
        assert summary["taken_doses"] == 0
        assert summary["missed_doses"] == 0


def test_add_medicine_validation_and_role_guard(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """POST /medicines rejects non-patient role (403) and invalid payloads (422)."""
    _setup_doctor(fake_db, "uid-dr-1")

    # Doctor role forbidden
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-dr-1", "email": "uid-dr-1@example.com"},
    ):
        res = client.post(
            "/medicines",
            json={
                "name": "Metformin",
                "dose": "500mg",
                "frequency": "twice",
                "times": ["08:00"],
            },
            headers={"Authorization": "Bearer token-dr-1"},
        )
        assert res.status_code == 403

    # Invalid time format
    _setup_patient(fake_db, "uid-patient-1")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
    ):
        res = client.post(
            "/medicines",
            json={
                "name": "Metformin",
                "dose": "500mg",
                "frequency": "twice",
                "times": ["25:00"],
            },
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 422


def test_list_medicines(client: TestClient, fake_db: FakeFirestore) -> None:
    """GET /medicines lists active medicines by default, or all with active_only=false."""
    _setup_patient(fake_db, "uid-patient-1")

    # Seed 1 active and 1 inactive medicine
    meds_store = fake_db.store.setdefault("users/uid-patient-1/medicines", {})
    meds_store["med-001"] = {
        "id": "med-001",
        "name": "Metformin",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "instructions": "After meals",
        "prescribed_by": "self",
        "start_date": "2026-10-01",
        "end_date": None,
        "is_active": True,
        "created_at": "2026-10-01T08:00:00+06:00",
        "updated_at": "2026-10-01T08:00:00+06:00",
    }
    meds_store["med-002"] = {
        "id": "med-002",
        "name": "Omeprazole",
        "dose": "20mg",
        "frequency": "once",
        "times": ["07:30"],
        "instructions": "Before breakfast",
        "prescribed_by": "Dr. Karim",
        "start_date": "2026-09-01",
        "end_date": "2026-09-30",
        "is_active": False,
        "created_at": "2026-09-01T08:00:00+06:00",
        "updated_at": "2026-09-30T08:00:00+06:00",
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
    ):
        # Default active_only=true
        res_active = client.get(
            "/medicines",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res_active.status_code == 200
        active_list = res_active.json()["medicines"]
        assert len(active_list) == 1
        assert active_list[0]["id"] == "med-001"
        assert active_list[0]["is_active"] is True

        # active_only=false
        res_all = client.get(
            "/medicines?active_only=false",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res_all.status_code == 200
        all_list = res_all.json()["medicines"]
        assert len(all_list) == 2
        ids = {m["id"] for m in all_list}
        assert ids == {"med-001", "med-002"}


def test_other_patient_cannot_edit(client: TestClient, fake_db: FakeFirestore) -> None:
    """Patients can only edit their own medicines; accessing another's yields 404."""
    _setup_patient(fake_db, "uid-patient-A", "Patient A")
    _setup_patient(fake_db, "uid-patient-B", "Patient B")

    # Patient A owns med-A
    meds_store = fake_db.store.setdefault("users/uid-patient-A/medicines", {})
    meds_store["med-A"] = {
        "id": "med-A",
        "name": "Insulin",
        "dose": "10 units",
        "frequency": "once",
        "times": ["22:00"],
        "instructions": "Before sleep",
        "prescribed_by": "self",
        "start_date": "2026-10-01",
        "end_date": None,
        "is_active": True,
        "created_at": "2026-10-01T08:00:00+06:00",
        "updated_at": "2026-10-01T08:00:00+06:00",
    }

    # Patient B tries to edit Patient A's medicine
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-B", "email": "uid-patient-B@example.com"},
    ):
        res_patch = client.patch(
            "/medicines/med-A",
            json={"name": "Hacked Name"},
            headers={"Authorization": "Bearer token-patient-B"},
        )
        assert res_patch.status_code == 404
        assert res_patch.json()["error"]["code"] == "NOT_FOUND"

        res_delete = client.delete(
            "/medicines/med-A",
            headers={"Authorization": "Bearer token-patient-B"},
        )
        assert res_delete.status_code == 404

    # Ensure Patient A's medicine is unchanged
    assert meds_store["med-A"]["name"] == "Insulin"
    assert meds_store["med-A"]["is_active"] is True


def test_generate_daily_doses_idempotent(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """
    Generating doses creates deterministic IDs ({date}_{time}_{medicine_id})
    and is strictly idempotent.
    """
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    meds_store = fake_db.store.setdefault("users/uid-patient-1/medicines", {})
    meds_store["med-100"] = {
        "id": "med-100",
        "name": "Metformin",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "instructions": "After meals",
        "prescribed_by": "self",
        "start_date": today,
        "end_date": None,
        "is_active": True,
        "created_at": f"{today}T00:00:00+06:00",
        "updated_at": f"{today}T00:00:00+06:00",
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
    ):
        # 1. First trigger: GET /medicines/doses/today lazily generates missing doses
        res = client.get(
            "/medicines/doses/today",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert data["date"] == today
        assert len(data["doses"]) == 2

        expected_id_1 = f"{today_compact}_0800_med-100"
        expected_id_2 = f"{today_compact}_2000_med-100"
        dose_ids = [d["id"] for d in data["doses"]]
        assert dose_ids == [expected_id_1, expected_id_2]

        summary = data["summary"]
        assert summary["total"] == 2
        assert summary["pending"] == 2
        assert summary["taken"] == 0
        assert summary["missed"] == 0

        # Check Firestore dose_logs collection
        doses_col = fake_db.store.get("users/uid-patient-1/dose_logs", {})
        assert len(doses_col) == 2
        assert expected_id_1 in doses_col
        assert expected_id_2 in doses_col

        # 2. Re-triggering GET /medicines/doses/today must not duplicate or reset doses
        res2 = client.get(
            "/medicines/doses/today",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res2.status_code == 200
        assert len(res2.json()["doses"]) == 2
        assert len(fake_db.store.get("users/uid-patient-1/dose_logs", {})) == 2


def test_taken_dose_not_reset_on_regenerate(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Re-generating doses must never overwrite or reset a dose that was marked taken."""
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    meds_store = fake_db.store.setdefault("users/uid-patient-1/medicines", {})
    meds_store["med-200"] = {
        "id": "med-200",
        "name": "Losartan",
        "dose": "50mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "instructions": "",
        "prescribed_by": "self",
        "start_date": today,
        "end_date": None,
        "is_active": True,
        "created_at": f"{today}T00:00:00+06:00",
        "updated_at": f"{today}T00:00:00+06:00",
    }

    # Pre-seed dose 1 as already "taken"
    dose_1_id = f"{today_compact}_0800_med-200"
    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    doses_store[dose_1_id] = {
        "id": dose_1_id,
        "medicine_id": "med-200",
        "medicine_name": "Losartan",
        "scheduled_date": today,
        "scheduled_time": "08:00",
        "scheduled_at": f"{today}T08:00:00+06:00",
        "status": "taken",
        "taken_at": f"{today}T08:15:00+06:00",
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }

    # Now call GET /medicines/doses/today to generate missing doses
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "uid-patient-1@example.com"},
    ):
        res = client.get(
            "/medicines/doses/today",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert res.status_code == 200
        data = res.json()
        assert len(data["doses"]) == 2

        # Dose 1 MUST remain "taken" with its original taken_at
        dose_1 = next(d for d in data["doses"] if d["id"] == dose_1_id)
        assert dose_1["status"] == "taken"
        assert dose_1["taken_at"] == f"{today}T08:15:00+06:00"

        # Dose 2 should have been generated as pending
        dose_2_id = f"{today_compact}_2000_med-200"
        dose_2 = next(d for d in data["doses"] if d["id"] == dose_2_id)
        assert dose_2["status"] == "pending"

        # Summary reflects taken: 1, pending: 1, total: 2
        summary = data["summary"]
        assert summary["total"] == 2
        assert summary["taken"] == 1
        assert summary["pending"] == 1


def test_deactivate_removes_future_doses(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """
    Deactivating a medicine deletes its future pending doses, but never deletes
    past or taken ones. Editing updates future pending doses.
    """
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    # Freeze current time to 12:00:00 in Asia/Dhaka on today's date
    simulated_now = datetime(
        int(today[:4]), int(today[5:7]), int(today[8:10]), 12, 0, 0, tzinfo=DHAKA_TZ
    )

    med_id = "med-300"
    meds_store = fake_db.store.setdefault("users/uid-patient-1/medicines", {})
    meds_store[med_id] = {
        "id": med_id,
        "name": "Amlodipine",
        "dose": "5mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "instructions": "",
        "prescribed_by": "self",
        "start_date": today,
        "end_date": None,
        "is_active": True,
        "created_at": f"{today}T00:00:00+06:00",
        "updated_at": f"{today}T00:00:00+06:00",
    }

    past_dose_id = f"{today_compact}_0800_{med_id}"
    future_dose_id = f"{today_compact}_2000_{med_id}"

    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    # Past dose (08:00 < 12:00), marked taken
    doses_store[past_dose_id] = {
        "id": past_dose_id,
        "medicine_id": med_id,
        "medicine_name": "Amlodipine",
        "scheduled_date": today,
        "scheduled_time": "08:00",
        "scheduled_at": f"{today}T08:00:00+06:00",
        "status": "taken",
        "taken_at": f"{today}T08:10:00+06:00",
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }
    # Future pending dose (20:00 > 12:00)
    doses_store[future_dose_id] = {
        "id": future_dose_id,
        "medicine_id": med_id,
        "medicine_name": "Amlodipine",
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
        patch("firebase_admin.auth.verify_id_token", return_value={"uid": "uid-patient-1"}),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        # 1. Soft delete: DELETE /medicines/{medicine_id}
        del_res = client.delete(
            f"/medicines/{med_id}",
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert del_res.status_code == 200
        assert del_res.json()["is_active"] is False

        # Verify future pending dose is DELETED
        assert future_dose_id not in doses_store
        # Verify past taken dose is PRESERVED
        assert past_dose_id in doses_store
        assert doses_store[past_dose_id]["status"] == "taken"

        # Verify daily summary updated
        summary = fake_db.store["users/uid-patient-1/daily_summaries"][today]
        assert summary["total_doses"] == 1
        assert summary["taken_doses"] == 1
        assert summary["pending_doses"] == 0


def test_edit_medicine_updates_future_pending_doses(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Editing a medicine updates its future pending doses while preserving past doses."""
    _setup_patient(fake_db, "uid-patient-1")
    today = today_dhaka_str()
    today_compact = today.replace("-", "")

    simulated_now = datetime(
        int(today[:4]), int(today[5:7]), int(today[8:10]), 12, 0, 0, tzinfo=DHAKA_TZ
    )

    med_id = "med-400"
    meds_store = fake_db.store.setdefault("users/uid-patient-1/medicines", {})
    meds_store[med_id] = {
        "id": med_id,
        "name": "Metformin",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:00", "20:00"],
        "instructions": "",
        "prescribed_by": "self",
        "start_date": today,
        "end_date": None,
        "is_active": True,
        "created_at": f"{today}T00:00:00+06:00",
        "updated_at": f"{today}T00:00:00+06:00",
    }

    past_dose_id = f"{today_compact}_0800_{med_id}"
    old_future_dose_id = f"{today_compact}_2000_{med_id}"

    doses_store = fake_db.store.setdefault("users/uid-patient-1/dose_logs", {})
    doses_store[past_dose_id] = {
        "id": past_dose_id,
        "medicine_id": med_id,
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
    doses_store[old_future_dose_id] = {
        "id": old_future_dose_id,
        "medicine_id": med_id,
        "medicine_name": "Metformin",
        "scheduled_date": today,
        "scheduled_time": "20:00",
        "scheduled_at": f"{today}T20:00:00+06:00",
        "status": "pending",
        "taken_at": None,
        "taken_late": False,
        "marked_missed_at": None,
        "created_at": f"{today}T00:00:00+06:00",
    }

    # Edit times from 20:00 to 21:00 and name to Metformin XR
    with (
        patch("firebase_admin.auth.verify_id_token", return_value={"uid": "uid-patient-1"}),
        patch("app.modules.medicine.service.now_dhaka", return_value=simulated_now),
    ):
        patch_res = client.patch(
            f"/medicines/{med_id}",
            json={
                "name": "Metformin XR",
                "times": ["08:00", "21:00"],
            },
            headers={"Authorization": "Bearer token-patient-1"},
        )
        assert patch_res.status_code == 200

        # Old 20:00 future dose is removed
        assert old_future_dose_id not in doses_store

        # New 21:00 future dose is created with new name
        new_future_dose_id = f"{today_compact}_2100_{med_id}"
        assert new_future_dose_id in doses_store
        assert doses_store[new_future_dose_id]["medicine_name"] == "Metformin XR"

        # Past dose at 08:00 was in the past, so was preserved
        assert past_dose_id in doses_store


def test_cron_rejects_bad_secret(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /internal/cron/generate-doses requires valid X-Cron-Secret (401 on mismatch)."""
    settings = get_settings()
    original_secret = settings.CRON_SECRET
    settings.CRON_SECRET = "super-secret-cron-key-12345"

    try:
        # 1. Missing header -> 401
        res_missing = client.post("/internal/cron/generate-doses")
        assert res_missing.status_code == 401
        assert res_missing.json()["error"]["code"] == "AUTH_ERROR"

        # 2. Bad header -> 401
        res_bad = client.post(
            "/internal/cron/generate-doses",
            headers={"X-Cron-Secret": "wrong-secret-value"},
        )
        assert res_bad.status_code == 401
        assert res_bad.json()["error"]["code"] == "AUTH_ERROR"

        # 3. Correct header -> 200
        _setup_patient(fake_db, "uid-patient-1")
        today = today_dhaka_str()
        meds_store = fake_db.store.setdefault("users/uid-patient-1/medicines", {})
        meds_store["med-500"] = {
            "id": "med-500",
            "name": "Gliclazide",
            "dose": "80mg",
            "frequency": "once",
            "times": ["08:30"],
            "instructions": "",
            "prescribed_by": "self",
            "start_date": today,
            "end_date": None,
            "is_active": True,
            "created_at": f"{today}T00:00:00+06:00",
            "updated_at": f"{today}T00:00:00+06:00",
        }

        res_ok = client.post(
            "/internal/cron/generate-doses",
            headers={"X-Cron-Secret": "super-secret-cron-key-12345"},
        )
        assert res_ok.status_code == 200
        data = res_ok.json()
        assert data["users_processed"] >= 1
        assert data["doses_created"] == 1
        assert "+06:00" in data["run_at"]

        # Run again with correct secret -> 0 doses created (idempotent)
        res_idempotent = client.post(
            "/internal/cron/generate-doses",
            headers={"X-Cron-Secret": "super-secret-cron-key-12345"},
        )
        assert res_idempotent.status_code == 200
        assert res_idempotent.json()["doses_created"] == 0

    finally:
        settings.CRON_SECRET = original_secret
