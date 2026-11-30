from contextlib import contextmanager
from datetime import datetime, timedelta
import logging
from typing import Any, Iterator
from unittest.mock import patch

from fastapi.testclient import TestClient
import pytest

from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from app.modules.readings.router import get_now
from app.modules.readings.units import convert_sugar, mgdl_to_mmol, mmol_to_mgdl
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 11, 20, 10, 0, 0, tzinfo=DHAKA_TZ)


def _setup_user(
    fake_db: FakeFirestore,
    uid: str,
    role: str = "patient",
    name: str = "Test User",
) -> dict[str, Any]:
    doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "role": role,
        "language": "bn",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})[uid] = doc
    return doc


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


def _auth_headers(uid: str = "patient-1") -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


# 1. test_add_sugar_mgdl
def test_add_sugar_mgdl(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """POST /readings stores sugar reading in mg/dL as entered and invokes event hook."""
    _setup_user(fake_db, "patient-1", role="patient", name="Rahela Begum")
    measured_at = to_iso_dhaka(FIXED_NOW - timedelta(hours=1))

    with (
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch("app.modules.readings.events.raise_reading_event") as mock_hook,
    ):
        res = client.post(
            "/readings",
            json={
                "type": "sugar",
                "value": 180,
                "unit": "mg/dL",
                "context": "fasting",
                "measured_at": measured_at,
                "notes": "Before breakfast",
            },
            headers=_auth_headers("patient-1"),
        )
        assert res.status_code == 201
        data = res.json()
        assert data["id"].startswith("read-")
        assert data["type"] == "sugar"
        assert data["value"] == 180.0
        assert data["unit"] == "mg/dL"
        assert data["systolic"] is None
        assert data["diastolic"] is None
        assert data["context"] == "fasting"
        assert data["measured_at"] == measured_at
        assert data["notes"] == "Before breakfast"
        assert data["created_at"] == to_iso_dhaka(FIXED_NOW)

        # Ensure no classification or medical advice fields exist
        for forbidden_key in ("status", "classification", "level", "advice"):
            assert forbidden_key not in data
        assert data["severity"] == "green"
        assert data["show_emergency_actions"] is False
        assert data["guardian_notified"] is False
        assert data["has_guardians"] is False

        # Persisted in Firestore subcollection
        stored = fake_db.store["users/patient-1/readings"][data["id"]]
        assert stored["value"] == 180.0
        assert stored["unit"] == "mg/dL"

        mock_hook.assert_called_once()
        assert mock_hook.call_args[0][0]["id"] == data["id"]


# 2. test_add_sugar_mmol
def test_add_sugar_mmol(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """POST /readings stores sugar reading in mmol/L as entered and defaults measured_at to now."""
    _setup_user(fake_db, "patient-1", role="patient")

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/readings",
            json={
                "type": "sugar",
                "value": 7.8,
                "unit": "mmol/L",
                "context": "after_meal",
            },
            headers=_auth_headers("patient-1"),
        )
        assert res.status_code == 201
        data = res.json()
        assert data["type"] == "sugar"
        assert data["value"] == 7.8
        assert data["unit"] == "mmol/L"
        assert data["context"] == "after_meal"
        assert data["measured_at"] == to_iso_dhaka(FIXED_NOW)

        stored = fake_db.store["users/patient-1/readings"][data["id"]]
        assert stored["value"] == 7.8
        assert stored["unit"] == "mmol/L"


# 3. test_sugar_range_per_unit
def test_sugar_range_per_unit(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Sugar ranges are validated per unit (20-600 mg/dL, 1.1-33.3 mmol/L)."""
    _setup_user(fake_db, "patient-1", role="patient")

    with _as_user(test_app, "patient-1", FIXED_NOW):
        # Valid inclusive boundaries
        for val, unit in [(20, "mg/dL"), (600, "mg/dL"), (1.1, "mmol/L"), (33.3, "mmol/L")]:
            res = client.post(
                "/readings",
                json={"type": "sugar", "value": val, "unit": unit},
                headers=_auth_headers("patient-1"),
            )
            assert res.status_code == 201, f"Expected 201 for {val} {unit}, got {res.text}"

        # Out-of-range for given unit -> 422 with clear message
        bad_cases = [
            (19.9, "mg/dL"),
            (600.1, "mg/dL"),
            (5.5, "mg/dL"),
            (1.0, "mmol/L"),
            (33.4, "mmol/L"),
            (180, "mmol/L"),
        ]
        for val, unit in bad_cases:
            res = client.post(
                "/readings",
                json={"type": "sugar", "value": val, "unit": unit},
                headers=_auth_headers("patient-1"),
            )
            assert res.status_code == 422
            err = res.json()["error"]
            assert err["code"] == "VALIDATION_ERROR"
            assert unit in err["message"]

        # Invalid or missing unit -> 422
        res_bad_unit = client.post(
            "/readings",
            json={"type": "sugar", "value": 120, "unit": "g/L"},
            headers=_auth_headers("patient-1"),
        )
        assert res_bad_unit.status_code == 422
        assert res_bad_unit.json()["error"]["code"] == "VALIDATION_ERROR"


# 4. test_add_bp
def test_add_bp(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """POST /readings records valid BP readings and rejects out-of-range values with 422."""
    _setup_user(fake_db, "patient-1", role="patient")

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res = client.post(
            "/readings",
            json={
                "type": "bp",
                "systolic": 135,
                "diastolic": 85,
                "notes": "Morning check",
            },
            headers=_auth_headers("patient-1"),
        )
        assert res.status_code == 201
        data = res.json()
        assert data["type"] == "bp"
        assert data["systolic"] == 135
        assert data["diastolic"] == 85
        assert data["unit"] == "mmHg"
        assert data["value"] is None
        assert data["measured_at"] == to_iso_dhaka(FIXED_NOW)

        # Boundary checks
        assert (
            client.post(
                "/readings",
                json={"type": "bp", "systolic": 60, "diastolic": 30},
                headers=_auth_headers("patient-1"),
            ).status_code
            == 201
        )
        assert (
            client.post(
                "/readings",
                json={"type": "bp", "systolic": 300, "diastolic": 200},
                headers=_auth_headers("patient-1"),
            ).status_code
            == 201
        )

        # Out-of-range systolic/diastolic -> 422
        for bad_bp in [
            {"type": "bp", "systolic": 59, "diastolic": 40},
            {"type": "bp", "systolic": 301, "diastolic": 90},
            {"type": "bp", "systolic": 120, "diastolic": 29},
            {"type": "bp", "systolic": 250, "diastolic": 201},
        ]:
            bad_res = client.post("/readings", json=bad_bp, headers=_auth_headers("patient-1"))
            assert bad_res.status_code == 422
            assert bad_res.json()["error"]["code"] == "VALIDATION_ERROR"


# 5. test_bp_systolic_greater_than_diastolic
def test_bp_systolic_greater_than_diastolic(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """BP reading requires systolic > diastolic."""
    _setup_user(fake_db, "patient-1", role="patient")

    with _as_user(test_app, "patient-1", FIXED_NOW):
        for sys_val, dia_val in [(100, 100), (90, 110)]:
            res = client.post(
                "/readings",
                json={"type": "bp", "systolic": sys_val, "diastolic": dia_val},
                headers=_auth_headers("patient-1"),
            )
            assert res.status_code == 422
            err = res.json()["error"]
            assert err["code"] == "VALIDATION_ERROR"
            assert "systolic" in err["message"].lower()
            assert "diastolic" in err["message"].lower()


# 6. test_future_reading_rejected
def test_future_reading_rejected(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Readings <= 5 minutes in the future succeed; > 5 minutes in the future fail with 422."""
    _setup_user(fake_db, "patient-1", role="patient")

    with _as_user(test_app, "patient-1", FIXED_NOW):
        ok_time = to_iso_dhaka(FIXED_NOW + timedelta(minutes=5))
        ok_res = client.post(
            "/readings",
            json={"type": "sugar", "value": 110, "unit": "mg/dL", "measured_at": ok_time},
            headers=_auth_headers("patient-1"),
        )
        assert ok_res.status_code == 201

        too_future = to_iso_dhaka(FIXED_NOW + timedelta(minutes=5, seconds=1))
        bad_res = client.post(
            "/readings",
            json={"type": "sugar", "value": 110, "unit": "mg/dL", "measured_at": too_future},
            headers=_auth_headers("patient-1"),
        )
        assert bad_res.status_code == 422
        assert bad_res.json()["error"]["code"] == "VALIDATION_ERROR"
        assert "future" in bad_res.json()["error"]["message"].lower()


# 7. test_old_reading_rejected
def test_old_reading_rejected(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Readings <= 30 days old succeed; > 30 days old fail with 422."""
    _setup_user(fake_db, "patient-1", role="patient")

    with _as_user(test_app, "patient-1", FIXED_NOW):
        ok_time = to_iso_dhaka(FIXED_NOW - timedelta(days=30))
        ok_res = client.post(
            "/readings",
            json={"type": "sugar", "value": 130, "unit": "mg/dL", "measured_at": ok_time},
            headers=_auth_headers("patient-1"),
        )
        assert ok_res.status_code == 201

        too_old = to_iso_dhaka(FIXED_NOW - timedelta(days=30, seconds=1))
        bad_res = client.post(
            "/readings",
            json={"type": "sugar", "value": 130, "unit": "mg/dL", "measured_at": too_old},
            headers=_auth_headers("patient-1"),
        )
        assert bad_res.status_code == 422
        assert bad_res.json()["error"]["code"] == "VALIDATION_ERROR"
        assert "30 days" in bad_res.json()["error"]["message"].lower()


# 8. test_list_filter_by_type_and_days
def test_list_filter_by_type_and_days(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """GET /readings filters by type and days (default 7, max 90), newest first."""
    _setup_user(fake_db, "patient-1", role="patient")

    readings_store = fake_db.store.setdefault("users/patient-1/readings", {})
    readings_store["r-sugar-old-15d"] = {
        "id": "r-sugar-old-15d",
        "type": "sugar",
        "value": 150.0,
        "unit": "mg/dL",
        "systolic": None,
        "diastolic": None,
        "context": "fasting",
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(days=15)),
        "notes": None,
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=15)),
    }
    readings_store["r-sugar-2d"] = {
        "id": "r-sugar-2d",
        "type": "sugar",
        "value": 170.0,
        "unit": "mg/dL",
        "systolic": None,
        "diastolic": None,
        "context": "fasting",
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(days=2)),
        "notes": None,
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=2)),
    }
    readings_store["r-sugar-1h"] = {
        "id": "r-sugar-1h",
        "type": "sugar",
        "value": 190.0,
        "unit": "mg/dL",
        "systolic": None,
        "diastolic": None,
        "context": "after_meal",
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=1)),
        "notes": None,
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=1)),
    }
    readings_store["r-bp-3h"] = {
        "id": "r-bp-3h",
        "type": "bp",
        "value": None,
        "unit": "mmHg",
        "systolic": 130,
        "diastolic": 85,
        "context": None,
        "measured_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=3)),
        "notes": None,
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=3)),
    }

    with _as_user(test_app, "patient-1", FIXED_NOW):
        # Default days=7, no type filter -> 3 readings newest first, trend is None
        res_all = client.get("/readings", headers=_auth_headers("patient-1"))
        assert res_all.status_code == 200
        body_all = res_all.json()
        assert [r["id"] for r in body_all["readings"]] == [
            "r-sugar-1h",
            "r-bp-3h",
            "r-sugar-2d",
        ]
        assert body_all["trend"] is None

        # Filter type=sugar, default days=7 -> excludes 15d reading
        res_sugar_7 = client.get("/readings?type=sugar", headers=_auth_headers("patient-1"))
        assert res_sugar_7.status_code == 200
        assert [r["id"] for r in res_sugar_7.json()["readings"]] == [
            "r-sugar-1h",
            "r-sugar-2d",
        ]

        # Filter type=sugar, days=30 -> includes 15d reading, newest first
        res_sugar_30 = client.get(
            "/readings?type=sugar&days=30", headers=_auth_headers("patient-1")
        )
        assert res_sugar_30.status_code == 200
        assert [r["id"] for r in res_sugar_30.json()["readings"]] == [
            "r-sugar-1h",
            "r-sugar-2d",
            "r-sugar-old-15d",
        ]

        # Filter type=bp
        res_bp = client.get("/readings?type=bp&days=90", headers=_auth_headers("patient-1"))
        assert res_bp.status_code == 200
        assert [r["id"] for r in res_bp.json()["readings"]] == ["r-bp-3h"]

        # Reject days > 90
        res_bad_days = client.get("/readings?days=91", headers=_auth_headers("patient-1"))
        assert res_bad_days.status_code == 422


# 9. test_trend_calculation
def test_trend_calculation(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Trend computes count, average, min, max, and direction (up/down/stable)."""
    _setup_user(fake_db, "patient-1", role="patient")
    readings_store = fake_db.store.setdefault("users/patient-1/readings", {})

    # Upward sugar trend: [100, 110, 150, 160] (oldest -> newest)
    # older_mean = 105, newer_mean = 155 -> +47.6% -> "up"
    sugar_samples = [
        ("r1", 4, 100.0),
        ("r2", 3, 110.0),
        ("r3", 2, 150.0),
        ("r4", 1, 160.0),
    ]
    for rid, days_ago, val in sugar_samples:
        ts = to_iso_dhaka(FIXED_NOW - timedelta(days=days_ago))
        readings_store[rid] = {
            "id": rid,
            "type": "sugar",
            "value": val,
            "unit": "mg/dL",
            "systolic": None,
            "diastolic": None,
            "context": "fasting",
            "measured_at": ts,
            "notes": None,
            "created_at": ts,
        }

    # Downward BP trend: [160/100, 150/95, 130/85, 120/80] (oldest -> newest)
    bp_samples = [
        ("b1", 4, 160, 100),
        ("b2", 3, 150, 95),
        ("b3", 2, 130, 85),
        ("b4", 1, 120, 80),
    ]
    for rid, days_ago, sys_val, dia_val in bp_samples:
        ts = to_iso_dhaka(FIXED_NOW - timedelta(days=days_ago))
        readings_store[rid] = {
            "id": rid,
            "type": "bp",
            "value": None,
            "unit": "mmHg",
            "systolic": sys_val,
            "diastolic": dia_val,
            "context": None,
            "measured_at": ts,
            "notes": None,
            "created_at": ts,
        }

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res_up = client.get("/readings?type=sugar&days=7", headers=_auth_headers("patient-1"))
        assert res_up.status_code == 200
        trend_up = res_up.json()["trend"]
        assert trend_up == {
            "type": "sugar",
            "unit": "mg/dL",
            "count": 4,
            "average": 130.0,
            "min": 100.0,
            "max": 160.0,
            "diastolic": None,
            "direction": "up",
        }

        res_down = client.get("/readings?type=bp&days=7", headers=_auth_headers("patient-1"))
        assert res_down.status_code == 200
        trend_down = res_down.json()["trend"]
        assert trend_down == {
            "type": "bp",
            "unit": "mmHg",
            "count": 4,
            "average": 140.0,
            "min": 120.0,
            "max": 160.0,
            "diastolic": {
                "average": 90.0,
                "min": 80.0,
                "max": 100.0,
            },
            "direction": "down",
        }

        # Stable trend check (1 reading within last 1 day: r4 and b4)
        res_single = client.get("/readings?type=sugar&days=1", headers=_auth_headers("patient-1"))
        assert res_single.status_code == 200
        assert res_single.json()["trend"]["count"] == 1
        assert res_single.json()["trend"]["direction"] == "stable"


# 10. test_trend_mixed_units
def test_trend_mixed_units(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Mixed sugar units are converted to the most recent reading's unit before trend calculation."""
    _setup_user(fake_db, "patient-1", role="patient")
    readings_store = fake_db.store.setdefault("users/patient-1/readings", {})

    # Oldest: 108 mg/dL (6.0 mmol/L), middle: 8.0 mmol/L (144 mg/dL), newest: 10.0 mmol/L (180 mg/dL)
    entries = [
        ("m1", 3, 108.0, "mg/dL"),
        ("m2", 2, 8.0, "mmol/L"),
        ("m3", 1, 10.0, "mmol/L"),
    ]
    for rid, days_ago, val, unit in entries:
        ts = to_iso_dhaka(FIXED_NOW - timedelta(days=days_ago))
        readings_store[rid] = {
            "id": rid,
            "type": "sugar",
            "value": val,
            "unit": unit,
            "systolic": None,
            "diastolic": None,
            "context": "fasting",
            "measured_at": ts,
            "notes": None,
            "created_at": ts,
        }

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res_mmol = client.get("/readings?type=sugar&days=7", headers=_auth_headers("patient-1"))
        assert res_mmol.status_code == 200
        trend_mmol = res_mmol.json()["trend"]
        # Most recent unit is mmol/L: [6.0, 8.0, 10.0] -> avg=8.0, min=6.0, max=10.0, up
        assert trend_mmol["unit"] == "mmol/L"
        assert trend_mmol["count"] == 3
        assert trend_mmol["average"] == 8.0
        assert trend_mmol["min"] == 6.0
        assert trend_mmol["max"] == 10.0
        assert trend_mmol["direction"] == "up"

        # Now add an even newer reading in mg/dL (180 mg/dL = 10.0 mmol/L)
        ts_newest = to_iso_dhaka(FIXED_NOW - timedelta(hours=2))
        readings_store["m4"] = {
            "id": "m4",
            "type": "sugar",
            "value": 180.0,
            "unit": "mg/dL",
            "systolic": None,
            "diastolic": None,
            "context": "after_meal",
            "measured_at": ts_newest,
            "notes": None,
            "created_at": ts_newest,
        }
        res_mgdl = client.get("/readings?type=sugar&days=7", headers=_auth_headers("patient-1"))
        assert res_mgdl.status_code == 200
        trend_mgdl = res_mgdl.json()["trend"]
        # Most recent unit is mg/dL: [108, 144, 180, 180] -> avg=153.0, min=108.0, max=180.0, up
        assert trend_mgdl["unit"] == "mg/dL"
        assert trend_mgdl["count"] == 4
        assert trend_mgdl["average"] == 153.0
        assert trend_mgdl["min"] == 108.0
        assert trend_mgdl["max"] == 180.0
        assert trend_mgdl["direction"] == "up"


# 11. test_unit_conversion
def test_unit_conversion() -> None:
    """Unit tests for modules/readings/units.py (1 mmol/L = 18 mg/dL)."""
    assert mmol_to_mgdl(1.0) == 18.0
    assert mmol_to_mgdl(10.0) == 180.0
    assert mgdl_to_mmol(18.0) == 1.0
    assert mgdl_to_mmol(90.0) == 5.0
    assert convert_sugar(7.5, "mmol/L", "mg/dL") == 135.0
    assert convert_sugar(144.0, "mg/dL", "mmol/L") == 8.0
    assert convert_sugar(120, "mg/dL", "mg/dL") == 120.0
    assert convert_sugar(6.5, "mmol/L", "mmol/L") == 6.5

    with pytest.raises(ValueError):
        convert_sugar(100, "g/L", "mg/dL")
    with pytest.raises(ValueError):
        convert_sugar(100, "mg/dL", "unknown")


# 12. test_daily_summary_latest_updated
def test_daily_summary_latest_updated(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """POST /readings updates daily_summary.{latest_sugar, latest_bp} in the same transaction."""
    _setup_user(fake_db, "patient-1", role="patient")
    today_str = FIXED_NOW.strftime("%Y-%m-%d")

    # Existing adherence summary for today should be preserved
    summaries = fake_db.store.setdefault("users/patient-1/daily_summaries", {})
    summaries[today_str] = {
        "date": today_str,
        "total_doses": 4,
        "taken_doses": 2,
        "missed_doses": 0,
        "pending_doses": 2,
        "due_doses": 2,
        "adherence_pct": 100,
        "adherence_status": "green",
        "has_emergency": False,
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
    }

    sugar_time = to_iso_dhaka(FIXED_NOW - timedelta(minutes=30))
    bp_time = to_iso_dhaka(FIXED_NOW - timedelta(minutes=15))

    with _as_user(test_app, "patient-1", FIXED_NOW):
        res_sugar = client.post(
            "/readings",
            json={
                "type": "sugar",
                "value": 8.2,
                "unit": "mmol/L",
                "context": "fasting",
                "measured_at": sugar_time,
            },
            headers=_auth_headers("patient-1"),
        )
        assert res_sugar.status_code == 201

        res_bp = client.post(
            "/readings",
            json={
                "type": "bp",
                "systolic": 138,
                "diastolic": 88,
                "measured_at": bp_time,
            },
            headers=_auth_headers("patient-1"),
        )
        assert res_bp.status_code == 201

    summary = summaries[today_str]
    assert summary["total_doses"] == 4
    assert summary["taken_doses"] == 2
    assert summary["latest_sugar"] == {
        "value": 8.2,
        "unit": "mmol/L",
        "context": "fasting",
        "measured_at": sugar_time,
    }
    assert summary["latest_bp"] == {
        "systolic": 138,
        "diastolic": 88,
        "measured_at": bp_time,
    }


# 13. test_backdated_reading_does_not_overwrite_latest
def test_backdated_reading_does_not_overwrite_latest(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """A backdated reading is stored but does not overwrite a newer latest value in daily_summary."""
    _setup_user(fake_db, "patient-1", role="patient")
    today_str = FIXED_NOW.strftime("%Y-%m-%d")

    newer_time = to_iso_dhaka(FIXED_NOW - timedelta(minutes=10))  # 09:50
    older_time = to_iso_dhaka(FIXED_NOW - timedelta(hours=3))     # 07:00
    newest_time = to_iso_dhaka(FIXED_NOW)                         # 10:00

    with _as_user(test_app, "patient-1", FIXED_NOW):
        # 1. Record newer sugar & BP at 09:50
        res1 = client.post(
            "/readings",
            json={
                "type": "sugar",
                "value": 165,
                "unit": "mg/dL",
                "context": "after_meal",
                "measured_at": newer_time,
            },
            headers=_auth_headers("patient-1"),
        )
        assert res1.status_code == 201

        res_bp1 = client.post(
            "/readings",
            json={
                "type": "bp",
                "systolic": 140,
                "diastolic": 90,
                "measured_at": newer_time,
            },
            headers=_auth_headers("patient-1"),
        )
        assert res_bp1.status_code == 201

        # 2. Record backdated readings at 07:00
        res2 = client.post(
            "/readings",
            json={
                "type": "sugar",
                "value": 6.1,
                "unit": "mmol/L",
                "context": "fasting",
                "measured_at": older_time,
            },
            headers=_auth_headers("patient-1"),
        )
        assert res2.status_code == 201

        res_bp2 = client.post(
            "/readings",
            json={
                "type": "bp",
                "systolic": 120,
                "diastolic": 80,
                "measured_at": older_time,
            },
            headers=_auth_headers("patient-1"),
        )
        assert res_bp2.status_code == 201

        # Both backdated readings are persisted in readings subcollection
        assert len(fake_db.store["users/patient-1/readings"]) == 4

        # daily_summary still holds 09:50 as latest
        summary = fake_db.store["users/patient-1/daily_summaries"][today_str]
        assert summary["latest_sugar"] == {
            "value": 165.0,
            "unit": "mg/dL",
            "context": "after_meal",
            "measured_at": newer_time,
        }
        assert summary["latest_bp"] == {
            "systolic": 140,
            "diastolic": 90,
            "measured_at": newer_time,
        }

        # 3. A newer reading at 10:00 DOES update latest_sugar
        res3 = client.post(
            "/readings",
            json={
                "type": "sugar",
                "value": 7.5,
                "unit": "mmol/L",
                "context": "random",
                "measured_at": newest_time,
            },
            headers=_auth_headers("patient-1"),
        )
        assert res3.status_code == 201
        assert fake_db.store["users/patient-1/daily_summaries"][today_str]["latest_sugar"] == {
            "value": 7.5,
            "unit": "mmol/L",
            "context": "random",
            "measured_at": newest_time,
        }


# 14. test_other_user_cannot_see_readings
def test_other_user_cannot_see_readings(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    """Patients only see their own readings; guardians and doctors get 403."""
    _setup_user(fake_db, "patient-1", role="patient", name="Patient 1")
    _setup_user(fake_db, "patient-2", role="patient", name="Patient 2")
    _setup_user(fake_db, "guardian-1", role="guardian", name="Guardian 1")
    _setup_user(fake_db, "doctor-1", role="doctor", name="Doctor 1")

    # Active guardian link exists, yet guardian must still get no access in this slice
    fake_db.store.setdefault("guardian_links", {})["link-1"] = {
        "id": "link-1",
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "status": "active",
    }

    with _as_user(test_app, "patient-1", FIXED_NOW):
        post_res = client.post(
            "/readings",
            json={"type": "sugar", "value": 145, "unit": "mg/dL"},
            headers=_auth_headers("patient-1"),
        )
        assert post_res.status_code == 201

    # Patient 2 sees 0 readings
    with _as_user(test_app, "patient-2", FIXED_NOW):
        res_p2 = client.get("/readings", headers=_auth_headers("patient-2"))
        assert res_p2.status_code == 200
        assert res_p2.json()["readings"] == []

    # Guardian and doctor get 403 on both GET and POST
    for non_patient in ("guardian-1", "doctor-1"):
        with _as_user(test_app, non_patient, FIXED_NOW):
            res_get = client.get("/readings", headers=_auth_headers(non_patient))
            assert res_get.status_code == 403
            assert res_get.json()["error"]["code"] == "FORBIDDEN"

            res_post = client.post(
                "/readings",
                json={"type": "sugar", "value": 120, "unit": "mg/dL"},
                headers=_auth_headers(non_patient),
            )
            assert res_post.status_code == 403
            assert res_post.json()["error"]["code"] == "FORBIDDEN"


# 15. test_hook_failure_does_not_fail_request
def test_hook_failure_does_not_fail_request(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    caplog: pytest.LogCaptureFixture,
) -> None:
    """Failure inside raise_reading_event never fails POST /readings and never logs health data."""
    _setup_user(fake_db, "patient-1", role="patient")
    today_str = FIXED_NOW.strftime("%Y-%m-%d")

    with (
        caplog.at_level(logging.WARNING),
        _as_user(test_app, "patient-1", FIXED_NOW),
        patch(
            "app.modules.readings.events.raise_reading_event",
            side_effect=RuntimeError("triage hook exploded with sensitive-180"),
        ),
    ):
        res = client.post(
            "/readings",
            json={
                "type": "sugar",
                "value": 245,
                "unit": "mg/dL",
                "notes": "SECRET_HEALTH_NOTE_XYZ",
            },
            headers=_auth_headers("patient-1"),
        )
        assert res.status_code == 201
        reading_id = res.json()["id"]
        assert reading_id in fake_db.store["users/patient-1/readings"]
        assert today_str in fake_db.store["users/patient-1/daily_summaries"]

    # Ensure logs do not leak reading value, notes, or exception message
    log_text = caplog.text
    assert "245" not in log_text
    assert "SECRET_HEALTH_NOTE_XYZ" not in log_text
    assert "sensitive-180" not in log_text
