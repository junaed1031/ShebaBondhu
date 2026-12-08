from typing import Any
from unittest.mock import patch

from fastapi.testclient import TestClient

from tests.conftest import FakeFirestore


def _setup_user(
    fake_db: FakeFirestore,
    uid: str,
    role: str = "patient",
    name: str = "Test User",
    email: str = "user@example.com",
    **extra: Any,
) -> None:
    fake_db.store.setdefault("users", {})[uid] = {
        "uid": uid,
        "email": email,
        "name": name,
        "date_of_birth": "1980-01-01",
        "gender": "female",
        "role": role,
        "language": "bn",
        "phone": "+8801700000000",
        "consent_given": True,
        "consent_given_at": "2026-10-22T10:00:00Z",
        "created_at": "2026-10-22T10:00:00Z",
        "updated_at": "2026-10-22T10:00:00Z",
        "is_active": True,
        **extra,
    }


def test_update_patient_health_profile_success(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """PATCH /me successfully updates patient health fields."""
    _setup_user(fake_db, "uid-patient-1", role="patient")

    payload = {
        "conditions": ["diabetes", "hypertension"],
        "allergies": ["penicillin"],
        "blood_group": "B+",
        "height_cm": 155.5,
        "weight_kg": 65.0,
        "emergency_contact": "+8801798765432",
        "name": "Rahela Begum Updated",
        "language": "en",
        "phone": "+8801711112222",
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json=payload,
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 200
        data = response.json()
        assert data["conditions"] == ["diabetes", "hypertension"]
        assert data["allergies"] == ["penicillin"]
        assert data["blood_group"] == "B+"
        assert data["height_cm"] == 155.5
        assert data["weight_kg"] == 65.0
        assert data["emergency_contact"] == "+8801798765432"
        assert data["name"] == "Rahela Begum Updated"
        assert data["language"] == "en"
        assert data["phone"] == "+8801711112222"

        # Check firestore document
        doc = fake_db.store["users"]["uid-patient-1"]
        assert doc["blood_group"] == "B+"
        assert doc["height_cm"] == 155.5
        assert doc["conditions"] == ["diabetes", "hypertension"]
        assert doc["updated_at"] != "2026-10-22T10:00:00Z"


def test_update_guardian_profile_success(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """PATCH /me successfully updates guardian fields."""
    _setup_user(fake_db, "uid-guardian-1", role="guardian")

    payload = {
        "whatsapp_number": "+8801712345678",
        "name": "Sajid Guardian",
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-guardian-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json=payload,
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 200
        data = response.json()
        assert data["whatsapp_number"] == "+8801712345678"
        assert data["name"] == "Sajid Guardian"

        doc = fake_db.store["users"]["uid-guardian-1"]
        assert doc["whatsapp_number"] == "+8801712345678"


def test_update_doctor_profile_success(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """PATCH /me successfully updates doctor fields."""
    _setup_user(
        fake_db,
        "uid-doctor-1",
        role="doctor",
        verification_status="pending",
    )

    payload = {
        "specialty": "cardiology",
        "bmdc_number": "A-12345",
        "city": "Dhaka",
        "area": "Dhanmondi",
        "chamber_address": "Popular Diagnostic, Dhanmondi",
        "consultation_fee": "1000 BDT",
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-doctor-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json=payload,
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 200
        data = response.json()
        assert data["specialty"] == "cardiology"
        assert data["bmdc_number"] == "A-12345"
        assert data["city"] == "Dhaka"
        assert data["area"] == "Dhanmondi"
        assert data["chamber_address"] == "Popular Diagnostic, Dhanmondi"
        assert data["consultation_fee"] == "1000 BDT"
        assert data["verification_status"] == "pending"


def test_reject_forbidden_role_field(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Changing role is strictly forbidden with 422."""
    _setup_user(fake_db, "uid-patient-1", role="patient")

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json={"role": "doctor"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 422
        data = response.json()
        assert data["error"]["code"] == "VALIDATION_ERROR"
        assert "role" in data["error"]["message"]


def test_reject_forbidden_uid_field(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Changing uid is strictly forbidden with 422."""
    _setup_user(fake_db, "uid-patient-1", role="patient")

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json={"uid": "new-uid"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "VALIDATION_ERROR"


def test_reject_forbidden_email_field(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Changing email is strictly forbidden with 422."""
    _setup_user(fake_db, "uid-patient-1", role="patient")

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json={"email": "hacked@example.com"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "VALIDATION_ERROR"


def test_reject_forbidden_verification_status_field(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Changing verification_status is strictly forbidden with 422."""
    _setup_user(
        fake_db, "uid-doctor-1", role="doctor", verification_status="pending"
    )

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-doctor-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json={"verification_status": "approved"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "VALIDATION_ERROR"


def test_reject_forbidden_consent_fields(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Changing consent fields via PATCH /me is forbidden with 422."""
    _setup_user(fake_db, "uid-patient-1", role="patient")

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        response = client.patch(
            "/me",
            json={"consent_given": False},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response.status_code == 422
        assert response.json()["error"]["code"] == "VALIDATION_ERROR"

        response2 = client.patch(
            "/me",
            json={"consent_given_at": "2026-10-25T10:00:00Z"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert response2.status_code == 422
        assert response2.json()["error"]["code"] == "VALIDATION_ERROR"


def test_reject_fields_outside_role_list(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Fields outside caller's role list must be rejected with 422."""
    # Patient trying to set guardian field (whatsapp_number) or doctor field (bmdc_number)
    _setup_user(fake_db, "uid-patient-1", role="patient")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        res = client.patch(
            "/me",
            json={"whatsapp_number": "+8801700000000"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "VALIDATION_ERROR"

        res = client.patch(
            "/me",
            json={"bmdc_number": "BMDC-1234"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "VALIDATION_ERROR"

    # Guardian trying to set patient field (conditions)
    _setup_user(fake_db, "uid-guardian-1", role="guardian")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-guardian-1", "email": "user@example.com"},
    ):
        res = client.patch(
            "/me",
            json={"conditions": ["diabetes"]},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "VALIDATION_ERROR"

    # Doctor trying to set patient field (allergies)
    _setup_user(fake_db, "uid-doctor-1", role="doctor")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-doctor-1", "email": "user@example.com"},
    ):
        res = client.patch(
            "/me",
            json={"allergies": ["dust"]},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "VALIDATION_ERROR"


def test_reject_arbitrary_unknown_field(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Arbitrary field outside role list is rejected with 422."""
    _setup_user(fake_db, "uid-patient-1", role="patient")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        res = client.patch(
            "/me",
            json={"unknown_field": "some_value"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "VALIDATION_ERROR"


def test_reject_empty_body(client: TestClient, fake_db: FakeFirestore) -> None:
    """Empty body in PATCH /me is rejected with 422."""
    _setup_user(fake_db, "uid-patient-1", role="patient")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        res = client.patch(
            "/me",
            json={},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422
        assert res.json()["error"]["code"] == "VALIDATION_ERROR"


def test_reject_invalid_field_values(
    client: TestClient, fake_db: FakeFirestore
) -> None:
    """Invalid data types and ranges are rejected with 422."""
    _setup_user(fake_db, "uid-patient-1", role="patient")
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "user@example.com"},
    ):
        # Invalid blood group
        res = client.patch(
            "/me",
            json={"blood_group": "XYZ"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422

        # Invalid height (negative)
        res = client.patch(
            "/me",
            json={"height_cm": -10},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422

        # Invalid weight (zero)
        res = client.patch(
            "/me",
            json={"weight_kg": 0},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422

        # Conditions not a list
        res = client.patch(
            "/me",
            json={"conditions": "diabetes"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422

        # Invalid language
        res = client.patch(
            "/me",
            json={"language": "fr"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422

        # Empty name
        res = client.patch(
            "/me",
            json={"name": "   "},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 422
