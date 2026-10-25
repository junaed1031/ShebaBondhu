from typing import Any
from unittest.mock import patch

from fastapi.testclient import TestClient

from tests.conftest import FakeFirestore


def test_register_creates_user(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /auth/register creates user document in Firestore and returns 201."""
    payload = {
        "name": "Rahela Begum",
        "date_of_birth": "1964-03-15",
        "gender": "female",
        "role": "patient",
        "language": "bn",
        "phone": "+8801712345678",
    }
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "rahela@example.com"},
    ):
        response = client.post(
            "/auth/register",
            json=payload,
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 201

        data = response.json()
        assert data["uid"] == "uid-patient-1"
        assert data["name"] == "Rahela Begum"
        assert data["role"] == "patient"
        assert data["language"] == "bn"
        assert "created_at" in data

        # Verify Firestore document
        assert "users" in fake_db.store
        user_doc = fake_db.store["users"]["uid-patient-1"]
        assert user_doc["email"] == "rahela@example.com"
        assert user_doc["gender"] == "female"
        assert user_doc["phone"] == "+8801712345678"
        assert user_doc["consent_given"] is False
        assert user_doc["consent_given_at"] is None
        assert user_doc["is_active"] is True
        assert "verification_status" not in user_doc


def test_register_duplicate_409(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /auth/register returns 409 ALREADY_REGISTERED if user document already exists."""
    # Pre-populate user document
    fake_db.store.setdefault("users", {})["uid-patient-1"] = {
        "uid": "uid-patient-1",
        "email": "rahela@example.com",
        "name": "Rahela Begum",
        "role": "patient",
    }

    payload = {
        "name": "Rahela Begum",
        "date_of_birth": "1964-03-15",
        "gender": "female",
        "role": "patient",
        "language": "bn",
    }
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "rahela@example.com"},
    ):
        response = client.post(
            "/auth/register",
            json=payload,
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 409

        data = response.json()
        assert "error" in data
        assert data["error"]["code"] == "ALREADY_REGISTERED"
        assert "request_id" in data["error"]


def test_register_rejects_admin_role(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /auth/register rejects admin role with 422 VALIDATION_ERROR."""
    payload = {
        "name": "Admin User",
        "date_of_birth": "1980-01-01",
        "gender": "male",
        "role": "admin",
        "language": "en",
    }
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-admin-1", "email": "admin@example.com"},
    ):
        response = client.post(
            "/auth/register",
            json=payload,
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 422

        data = response.json()
        assert "error" in data
        assert data["error"]["code"] == "VALIDATION_ERROR"
        # User must not be saved
        assert "uid-admin-1" not in fake_db.store.get("users", {})


def test_register_rejects_future_dob(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /auth/register rejects future date_of_birth with 422 VALIDATION_ERROR."""
    payload = {
        "name": "Time Traveler",
        "date_of_birth": "2099-01-01",
        "gender": "other",
        "role": "patient",
        "language": "bn",
    }
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-future-1", "email": "future@example.com"},
    ):
        response = client.post(
            "/auth/register",
            json=payload,
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 422

        data = response.json()
        assert "error" in data
        assert data["error"]["code"] == "VALIDATION_ERROR"


def test_doctor_starts_pending(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /auth/register gives doctors verification_status 'pending', while other roles have none."""
    payload = {
        "name": "Dr. Rafiqul Islam",
        "date_of_birth": "1975-05-20",
        "gender": "male",
        "role": "doctor",
        "language": "bn",
        "phone": "+8801711112222",
    }
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-doctor-1", "email": "dr.rafiq@example.com"},
    ):
        response = client.post(
            "/auth/register",
            json=payload,
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 201

        doc = fake_db.store["users"]["uid-doctor-1"]
        assert doc["role"] == "doctor"
        assert doc["verification_status"] == "pending"


def test_me_returns_profile(client: TestClient, fake_db: FakeFirestore) -> None:
    """GET /me returns full user profile document."""
    fake_db.store.setdefault("users", {})["uid-patient-1"] = {
        "uid": "uid-patient-1",
        "email": "rahela@example.com",
        "name": "Rahela Begum",
        "date_of_birth": "1964-03-15T00:00:00Z",
        "gender": "female",
        "role": "patient",
        "language": "bn",
        "phone": "+8801712345678",
        "consent_given": False,
        "consent_given_at": None,
        "created_at": "2026-10-22T10:00:00Z",
        "updated_at": "2026-10-22T10:00:00Z",
        "is_active": True,
        "conditions": ["diabetes"],
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "rahela@example.com"},
    ):
        response = client.get(
            "/me",
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 200

        data = response.json()
        assert data["uid"] == "uid-patient-1"
        assert data["email"] == "rahela@example.com"
        assert data["name"] == "Rahela Begum"
        assert data["role"] == "patient"
        assert data["language"] == "bn"
        assert data["conditions"] == ["diabetes"]


def test_me_unregistered_404(client: TestClient, fake_db: FakeFirestore) -> None:
    """GET /me returns 404 NOT_REGISTERED if user is not in Firestore."""
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-unregistered", "email": "unregistered@example.com"},
    ):
        response = client.get(
            "/me",
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 404

        data = response.json()
        assert "error" in data
        assert data["error"]["code"] == "NOT_REGISTERED"
        assert "request_id" in data["error"]


def test_consent_recorded(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /me/consent records consent and timestamp in Firestore."""
    fake_db.store.setdefault("users", {})["uid-patient-1"] = {
        "uid": "uid-patient-1",
        "email": "rahela@example.com",
        "name": "Rahela Begum",
        "role": "patient",
        "consent_given": False,
        "consent_given_at": None,
        "is_active": True,
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "rahela@example.com"},
    ):
        response = client.post(
            "/me/consent",
            json={"consent_given": True},
            headers={"Authorization": "Bearer mock-firebase-token"},
        )
        assert response.status_code == 200

        data = response.json()
        assert data["consent_given"] is True
        assert data["consent_given_at"] is not None

        # Verify Firestore
        user_doc = fake_db.store["users"]["uid-patient-1"]
        assert user_doc["consent_given"] is True
        assert user_doc["consent_given_at"] == data["consent_given_at"]


def test_fcm_token_upsert(client: TestClient, fake_db: FakeFirestore) -> None:
    """PUT /notifications/fcm-token stores and upserts tokens by device_id."""
    fake_db.store.setdefault("users", {})["uid-patient-1"] = {
        "uid": "uid-patient-1",
        "name": "Rahela Begum",
        "role": "patient",
        "is_active": True,
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "uid-patient-1", "email": "rahela@example.com"},
    ):
        auth_header = {"Authorization": "Bearer mock-firebase-token"}

        # 1. Insert first device token
        res1 = client.put(
            "/notifications/fcm-token",
            json={
                "token": "tok-device-alpha",
                "device_id": "device-alpha",
                "platform": "android",
            },
            headers=auth_header,
        )
        assert res1.status_code == 200
        assert res1.json()["status"] == "ok"

        tokens = fake_db.store["fcm_tokens"]["uid-patient-1"]["tokens"]
        assert len(tokens) == 1
        assert tokens[0]["device_id"] == "device-alpha"
        assert tokens[0]["token"] == "tok-device-alpha"

        # 2. Update existing device token (upsert)
        res2 = client.put(
            "/notifications/fcm-token",
            json={
                "token": "tok-device-alpha-v2",
                "device_id": "device-alpha",
                "platform": "android",
            },
            headers=auth_header,
        )
        assert res2.status_code == 200

        tokens = fake_db.store["fcm_tokens"]["uid-patient-1"]["tokens"]
        assert len(tokens) == 1
        assert tokens[0]["device_id"] == "device-alpha"
        assert tokens[0]["token"] == "tok-device-alpha-v2"

        # 3. Add second device token (insert into existing document)
        res3 = client.put(
            "/notifications/fcm-token",
            json={
                "token": "tok-device-beta",
                "device_id": "device-beta",
                "platform": "android",
            },
            headers=auth_header,
        )
        assert res3.status_code == 200

        tokens = fake_db.store["fcm_tokens"]["uid-patient-1"]["tokens"]
        assert len(tokens) == 2
        devices = {t["device_id"]: t["token"] for t in tokens}
        assert devices["device-alpha"] == "tok-device-alpha-v2"
        assert devices["device-beta"] == "tok-device-beta"
