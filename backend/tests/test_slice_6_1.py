from datetime import datetime, timedelta, timezone
from unittest.mock import MagicMock, patch

from fastapi.testclient import TestClient
from firebase_admin import messaging

from app.core.datetime_utils import now_dhaka, to_iso_dhaka
from tests.conftest import FakeFirestore


def _setup_users(fake_db: FakeFirestore) -> None:
    fake_db.store.setdefault("users", {})["patient-1"] = {
        "uid": "patient-1",
        "name": "Rahela Begum",
        "email": "rahela@example.com",
        "role": "patient",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})["patient-2"] = {
        "uid": "patient-2",
        "name": "Karim Mia",
        "email": "karim@example.com",
        "role": "patient",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})["guardian-1"] = {
        "uid": "guardian-1",
        "name": "Sajid",
        "email": "sajid@example.com",
        "role": "guardian",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})["guardian-2"] = {
        "uid": "guardian-2",
        "name": "Fatema",
        "email": "fatema@example.com",
        "role": "guardian",
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})["doctor-1"] = {
        "uid": "doctor-1",
        "name": "Dr. Nasrin",
        "email": "nasrin@example.com",
        "role": "doctor",
        "is_active": True,
    }


# 1. test_generate_invite_code
def test_generate_invite_code(client: TestClient, fake_db: FakeFirestore) -> None:
    """POST /guardian/invite generates 8-char secure code, expires in 48h, stored in invite_codes."""
    _setup_users(fake_db)
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        res = client.post(
            "/guardian/invite",
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 201
        data = res.json()
        assert "code" in data
        assert "expires_at" in data
        code = data["code"]

        # Exactly 8 characters
        assert len(code) == 8
        # No easily confused characters (0, O, 1, I)
        for bad_char in ["0", "O", "1", "I"]:
            assert bad_char not in code.upper()

        # Stored in invite_codes collection
        assert "invite_codes" in fake_db.store
        assert code in fake_db.store["invite_codes"]
        code_doc = fake_db.store["invite_codes"][code]
        assert code_doc["patient_id"] == "patient-1"
        assert code_doc["patient_name"] == "Rahela Begum"
        assert code_doc["used"] is False

        # Users document MUST NOT have an invite_code field
        user_doc = fake_db.store["users"]["patient-1"]
        assert "invite_code" not in user_doc


# 2. test_new_code_invalidates_old
def test_new_code_invalidates_old(client: TestClient, fake_db: FakeFirestore) -> None:
    """Generating a new invite code invalidates any previous active code for that patient."""
    _setup_users(fake_db)
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        # Generate code 1
        res1 = client.post(
            "/guardian/invite",
            headers={"Authorization": "Bearer mock-token"},
        )
        code1 = res1.json()["code"]

        # Generate code 2
        res2 = client.post(
            "/guardian/invite",
            headers={"Authorization": "Bearer mock-token"},
        )
        code2 = res2.json()["code"]
        assert code1 != code2

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        with patch("firebase_admin.messaging.send"):
            # Attempt to connect with code 1 -> rejected
            res_connect1 = client.post(
                "/guardian/connect",
                json={"invite_code": code1},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res_connect1.status_code == 404
            assert res_connect1.json()["error"]["code"] == "CODE_NOT_FOUND"

            # Connect with code 2 -> succeeds
            res_connect2 = client.post(
                "/guardian/connect",
                json={"invite_code": code2},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res_connect2.status_code == 201


# 3. test_connect_with_code
def test_connect_with_code(client: TestClient, fake_db: FakeFirestore) -> None:
    """Guardian connects with valid code, creates pending link, and sends FCM push to patient."""
    _setup_users(fake_db)
    # Pre-populate code
    code = "7X9K2BMA"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": False,
        "used_by": None,
        "created_at": to_iso_dhaka(now_dhaka()),
    }
    # Pre-populate patient FCM token
    fake_db.store.setdefault("fcm_tokens", {})["patient-1"] = {
        "user_id": "patient-1",
        "tokens": [{"token": "patient-fcm-token", "device_id": "dev1", "platform": "android"}],
    }

    mock_send = MagicMock()
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        with patch("firebase_admin.messaging.send", mock_send):
            res = client.post(
                "/guardian/connect",
                json={"invite_code": code},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 201
            data = res.json()
            assert data["status"] == "pending"
            assert data["patient_id"] == "patient-1"
            assert data["guardian_id"] == "guardian-1"
            link_id = data["id"]

            # Code marked used
            assert fake_db.store["invite_codes"][code]["used"] is True
            assert fake_db.store["invite_codes"][code]["used_by"] == "guardian-1"

            # Check FCM push sent to patient
            assert mock_send.called
            sent_msg = mock_send.call_args[0][0]
            assert sent_msg.token == "patient-fcm-token"
            assert "Sajid wants to connect as your guardian" in sent_msg.notification.body
            assert sent_msg.data["type"] == "guardian_request"
            assert sent_msg.data["link_id"] == link_id


# 4. test_code_is_case_insensitive
def test_code_is_case_insensitive(client: TestClient, fake_db: FakeFirestore) -> None:
    """Invite code matching works case-insensitively."""
    _setup_users(fake_db)
    code = "234ABCDE"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": False,
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        with patch("firebase_admin.messaging.send"):
            # Provide lower-case code
            res = client.post(
                "/guardian/connect",
                json={"invite_code": "234abcde"},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 201
            assert res.json()["status"] == "pending"


# 5. test_expired_code_rejected
def test_expired_code_rejected(client: TestClient, fake_db: FakeFirestore) -> None:
    """Expired invite code is rejected with 404 CODE_NOT_FOUND."""
    _setup_users(fake_db)
    code = "EXPIRED8"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() - timedelta(hours=1)),
        "used": False,
        "created_at": to_iso_dhaka(now_dhaka() - timedelta(hours=49)),
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        res = client.post(
            "/guardian/connect",
            json={"invite_code": code},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 404
        assert res.json()["error"]["code"] == "CODE_NOT_FOUND"


# 6. test_used_code_rejected
def test_used_code_rejected(client: TestClient, fake_db: FakeFirestore) -> None:
    """Already used invite code cannot be reused (single-use constraint)."""
    _setup_users(fake_db)
    code = "ALRDYUSD"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": True,
        "used_by": "guardian-1",
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-2", "email": "fatema@example.com"},
    ):
        res = client.post(
            "/guardian/connect",
            json={"invite_code": code},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 404
        assert res.json()["error"]["code"] == "CODE_NOT_FOUND"


# 7. test_cannot_connect_to_self
def test_cannot_connect_to_self(client: TestClient, fake_db: FakeFirestore) -> None:
    """User cannot connect as guardian to their own code."""
    _setup_users(fake_db)
    code = "SELFCONN"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "guardian-1",
        "patient_name": "Sajid",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": False,
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        res = client.post(
            "/guardian/connect",
            json={"invite_code": code},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 400
        assert res.json()["error"]["code"] == "CANNOT_CONNECT_TO_SELF"


# 8. test_duplicate_link_rejected
def test_duplicate_link_rejected(client: TestClient, fake_db: FakeFirestore) -> None:
    """Cannot create duplicate link if pending or active link already exists between users."""
    _setup_users(fake_db)
    # Existing active link
    fake_db.store.setdefault("guardian_links", {})["link-existing"] = {
        "id": "link-existing",
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "status": "active",
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    code = "NEWCODE1"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": False,
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        res = client.post(
            "/guardian/connect",
            json={"invite_code": code},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 409
        assert res.json()["error"]["code"] == "ALREADY_CONNECTED"


# 9. test_accept_guardian
def test_accept_guardian(client: TestClient, fake_db: FakeFirestore) -> None:
    """Patient accepts pending guardian request; link becomes active and guardian receives push."""
    _setup_users(fake_db)
    link_id = "link-to-accept"
    fake_db.store.setdefault("guardian_links", {})[link_id] = {
        "id": link_id,
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "pending",
        "requested_at": to_iso_dhaka(now_dhaka()),
        "created_at": to_iso_dhaka(now_dhaka()),
        "accepted_at": None,
        "revoked_at": None,
    }
    fake_db.store.setdefault("fcm_tokens", {})["guardian-1"] = {
        "user_id": "guardian-1",
        "tokens": [{"token": "guardian-token-1", "device_id": "gdev1", "platform": "android"}],
    }

    mock_send = MagicMock()
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        with patch("firebase_admin.messaging.send", mock_send):
            res = client.patch(
                f"/guardian/links/{link_id}",
                json={"action": "accept"},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 200
            data = res.json()
            assert data["status"] == "active"
            assert data["accepted_at"] is not None

            # Verify Firestore updated
            assert fake_db.store["guardian_links"][link_id]["status"] == "active"

            # Guardian received push
            assert mock_send.called
            sent_msg = mock_send.call_args[0][0]
            assert sent_msg.token == "guardian-token-1"
            assert sent_msg.data["type"] == "guardian_accepted"
            assert sent_msg.data["link_id"] == link_id


# 10. test_decline_guardian
def test_decline_guardian(client: TestClient, fake_db: FakeFirestore) -> None:
    """Patient declines pending guardian request; link closed and guardian receives push."""
    _setup_users(fake_db)
    link_id = "link-to-decline"
    fake_db.store.setdefault("guardian_links", {})[link_id] = {
        "id": link_id,
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "pending",
        "requested_at": to_iso_dhaka(now_dhaka()),
        "created_at": to_iso_dhaka(now_dhaka()),
        "accepted_at": None,
        "revoked_at": None,
    }
    fake_db.store.setdefault("fcm_tokens", {})["guardian-1"] = {
        "user_id": "guardian-1",
        "tokens": [{"token": "guardian-token-1", "device_id": "gdev1", "platform": "android"}],
    }

    mock_send = MagicMock()
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        with patch("firebase_admin.messaging.send", mock_send):
            res = client.patch(
                f"/guardian/links/{link_id}",
                json={"action": "decline"},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 200
            data = res.json()
            assert data["status"] == "declined"
            assert data["declined_at"] is not None

            # Verify Firestore
            assert fake_db.store["guardian_links"][link_id]["status"] == "declined"

            # Push sent to guardian
            assert mock_send.called
            sent_msg = mock_send.call_args[0][0]
            assert sent_msg.token == "guardian-token-1"
            assert sent_msg.data["type"] == "guardian_declined"
            assert sent_msg.data["link_id"] == link_id


# 11. test_revoke_by_patient
def test_revoke_by_patient(client: TestClient, fake_db: FakeFirestore) -> None:
    """Patient revokes guardian link; status is revoked, record kept, guardian gets push, can reconnect later."""
    _setup_users(fake_db)
    link_id = "link-to-revoke"
    fake_db.store.setdefault("guardian_links", {})[link_id] = {
        "id": link_id,
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "active",
        "requested_at": to_iso_dhaka(now_dhaka()),
        "created_at": to_iso_dhaka(now_dhaka()),
        "accepted_at": to_iso_dhaka(now_dhaka()),
        "revoked_at": None,
    }
    fake_db.store.setdefault("fcm_tokens", {})["guardian-1"] = {
        "user_id": "guardian-1",
        "tokens": [{"token": "guardian-token-1", "device_id": "gdev1", "platform": "android"}],
    }

    mock_send = MagicMock()
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        with patch("firebase_admin.messaging.send", mock_send):
            res = client.delete(
                f"/guardian/links/{link_id}",
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 200
            assert res.json()["status"] == "revoked"

            # Record is kept with status 'revoked'
            assert link_id in fake_db.store["guardian_links"]
            assert fake_db.store["guardian_links"][link_id]["status"] == "revoked"
            assert fake_db.store["guardian_links"][link_id]["revoked_at"] is not None

            # Guardian gets push
            assert mock_send.called
            sent_msg = mock_send.call_args[0][0]
            assert sent_msg.token == "guardian-token-1"
            assert sent_msg.data["type"] == "guardian_revoked"
            assert sent_msg.data["link_id"] == link_id

    # The same two people can connect again later with a new code
    new_code = "RECONN88"
    fake_db.store.setdefault("invite_codes", {})[new_code] = {
        "code": new_code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": False,
        "created_at": to_iso_dhaka(now_dhaka()),
    }
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        with patch("firebase_admin.messaging.send"):
            res_reconn = client.post(
                "/guardian/connect",
                json={"invite_code": new_code},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res_reconn.status_code == 201
            assert res_reconn.json()["status"] == "pending"


# 12. test_guardian_removes_self
def test_guardian_removes_self(client: TestClient, fake_db: FakeFirestore) -> None:
    """Guardian removes themselves from a link; patient receives FCM push."""
    _setup_users(fake_db)
    link_id = "link-guardian-remove"
    fake_db.store.setdefault("guardian_links", {})[link_id] = {
        "id": link_id,
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "active",
        "requested_at": to_iso_dhaka(now_dhaka()),
        "created_at": to_iso_dhaka(now_dhaka()),
        "accepted_at": to_iso_dhaka(now_dhaka()),
        "revoked_at": None,
    }
    fake_db.store.setdefault("fcm_tokens", {})["patient-1"] = {
        "user_id": "patient-1",
        "tokens": [{"token": "patient-token-1", "device_id": "pdev1", "platform": "android"}],
    }

    mock_send = MagicMock()
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        with patch("firebase_admin.messaging.send", mock_send):
            res = client.delete(
                f"/guardian/links/{link_id}",
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 200
            assert res.json()["status"] == "revoked"
            assert fake_db.store["guardian_links"][link_id]["status"] == "revoked"

            # Patient gets push
            assert mock_send.called
            sent_msg = mock_send.call_args[0][0]
            assert sent_msg.token == "patient-token-1"
            assert sent_msg.data["type"] == "guardian_revoked"


# 13. test_other_patient_cannot_accept
def test_other_patient_cannot_accept(client: TestClient, fake_db: FakeFirestore) -> None:
    """Another patient cannot accept a link intended for patient-1."""
    _setup_users(fake_db)
    link_id = "link-patient-1"
    fake_db.store.setdefault("guardian_links", {})[link_id] = {
        "id": link_id,
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "status": "pending",
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    # patient-2 attempts to accept
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-2", "email": "karim@example.com"},
    ):
        res = client.patch(
            f"/guardian/links/{link_id}",
            json={"action": "accept"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"


# 14. test_guardian_cannot_accept_own_link
def test_guardian_cannot_accept_own_link(client: TestClient, fake_db: FakeFirestore) -> None:
    """Guardian cannot accept or update their own link."""
    _setup_users(fake_db)
    link_id = "link-guardian-accept"
    fake_db.store.setdefault("guardian_links", {})[link_id] = {
        "id": link_id,
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "status": "pending",
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    # guardian-1 attempts to PATCH
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        res = client.patch(
            f"/guardian/links/{link_id}",
            json={"action": "accept"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"


# 15. test_wrong_role_403
def test_wrong_role_403(client: TestClient, fake_db: FakeFirestore) -> None:
    """Endpoints reject callers with the wrong role with 403 FORBIDDEN."""
    _setup_users(fake_db)

    # 1. Guardian calling /guardian/invite (patient-only)
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        res = client.post("/guardian/invite", headers={"Authorization": "Bearer mock-token"})
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"

    # 2. Patient calling /guardian/connect (guardian-only)
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        res = client.post(
            "/guardian/connect",
            json={"invite_code": "CODE1234"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"

    # 3. Guardian calling /guardian/my-guardians (patient-only)
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        res = client.get("/guardian/my-guardians", headers={"Authorization": "Bearer mock-token"})
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"

    # 4. Patient calling /guardian/my-patients (guardian-only)
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        res = client.get("/guardian/my-patients", headers={"Authorization": "Bearer mock-token"})
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"

    # 5. Doctor calling /guardian/invite
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "doctor-1", "email": "nasrin@example.com"},
    ):
        res = client.post("/guardian/invite", headers={"Authorization": "Bearer mock-token"})
        assert res.status_code == 403
        assert res.json()["error"]["code"] == "FORBIDDEN"


# 16. test_connect_rate_limit
def test_connect_rate_limit(client: TestClient, fake_db: FakeFirestore) -> None:
    """Rate limit: at most 5 failed attempts per hour per guardian stored in Firestore."""
    _setup_users(fake_db)

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        # 5 failed attempts with non-existent codes
        for i in range(5):
            res = client.post(
                "/guardian/connect",
                json={"invite_code": f"BADCODE{i}"},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 404

        # Verify attempts are stored in Firestore
        assert "guardian_connect_attempts" in fake_db.store
        assert "guardian-1" in fake_db.store["guardian_connect_attempts"]
        attempts = fake_db.store["guardian_connect_attempts"]["guardian-1"]["failed_attempts"]
        assert len(attempts) == 5

        # 6th attempt must be rejected with 429 RATE_LIMITED
        res6 = client.post(
            "/guardian/connect",
            json={"invite_code": "BADCODE6"},
            headers={"Authorization": "Bearer mock-token"},
        )
        assert res6.status_code == 429
        assert res6.json()["error"]["code"] == "RATE_LIMITED"


# 17. test_lists_return_allowed_fields_only
def test_lists_return_allowed_fields_only(client: TestClient, fake_db: FakeFirestore) -> None:
    """GET /guardian/my-guardians and /guardian/my-patients return only id, name, status, created_at (no health data)."""
    _setup_users(fake_db)

    # Pre-populate link with extraneous sensitive/health fields
    fake_db.store.setdefault("guardian_links", {})["link-1"] = {
        "id": "link-1",
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "active",
        "created_at": to_iso_dhaka(now_dhaka()),
        "patient_conditions": ["diabetes", "hypertension"],
        "secret_health_data": "sensitive",
    }
    # Pre-populate a revoked link (should not be listed)
    fake_db.store["guardian_links"]["link-revoked"] = {
        "id": "link-revoked",
        "guardian_id": "guardian-1",
        "patient_id": "patient-1",
        "guardian_name": "Sajid",
        "patient_name": "Rahela Begum",
        "status": "revoked",
        "created_at": to_iso_dhaka(now_dhaka()),
    }

    # 1. Patient checks /guardian/my-guardians
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "patient-1", "email": "rahela@example.com"},
    ):
        res = client.get("/guardian/my-guardians", headers={"Authorization": "Bearer mock-token"})
        assert res.status_code == 200
        guardians = res.json()["guardians"]
        assert len(guardians) == 1
        item = guardians[0]
        assert set(item.keys()) == {"id", "name", "status", "created_at"}
        assert item["name"] == "Sajid"
        assert item["status"] == "active"
        assert "patient_conditions" not in item
        assert "secret_health_data" not in item

    # 2. Guardian checks /guardian/my-patients
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        res = client.get("/guardian/my-patients", headers={"Authorization": "Bearer mock-token"})
        assert res.status_code == 200
        patients = res.json()["patients"]
        assert len(patients) == 1
        p_item = patients[0]
        assert set(p_item.keys()) == {"id", "patient_id", "name", "status", "created_at", "today_status"}
        assert p_item["patient_id"] == "patient-1"
        assert p_item["name"] == "Rahela Begum"
        assert p_item["status"] == "active"
        assert p_item["today_status"] == "green"
        assert "patient_conditions" not in p_item
        assert "secret_health_data" not in p_item


# 18. test_push_failure_does_not_fail_request
def test_push_failure_does_not_fail_request(client: TestClient, fake_db: FakeFirestore) -> None:
    """FCM failure must never fail the main request; errors are caught and logged."""
    _setup_users(fake_db)
    code = "PUSHERR1"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": False,
        "created_at": to_iso_dhaka(now_dhaka()),
    }
    fake_db.store.setdefault("fcm_tokens", {})["patient-1"] = {
        "user_id": "patient-1",
        "tokens": [{"token": "patient-fcm-token", "device_id": "dev1", "platform": "android"}],
    }

    # Mock FCM to raise an unexpected server exception
    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        with patch("firebase_admin.messaging.send", side_effect=Exception("FCM connection down")):
            res = client.post(
                "/guardian/connect",
                json={"invite_code": code},
                headers={"Authorization": "Bearer mock-token"},
            )
            # The HTTP request succeeds despite push error
            assert res.status_code == 201
            assert res.json()["status"] == "pending"


# 19. test_invalid_token_removed
def test_invalid_token_removed(client: TestClient, fake_db: FakeFirestore) -> None:
    """If FCM reports token as unregistered or invalid, that token is deleted from fcm_tokens."""
    _setup_users(fake_db)
    code = "INVTOK01"
    fake_db.store.setdefault("invite_codes", {})[code] = {
        "code": code,
        "patient_id": "patient-1",
        "patient_name": "Rahela Begum",
        "expires_at": to_iso_dhaka(now_dhaka() + timedelta(hours=48)),
        "used": False,
        "created_at": to_iso_dhaka(now_dhaka()),
    }
    fake_db.store.setdefault("fcm_tokens", {})["patient-1"] = {
        "user_id": "patient-1",
        "tokens": [
            {"token": "bad-unregistered-token", "device_id": "dev-bad", "platform": "android"},
            {"token": "good-token", "device_id": "dev-good", "platform": "android"},
        ],
    }

    def mock_send_impl(msg: messaging.Message) -> str:
        if msg.token == "bad-unregistered-token":
            # Raise UnregisteredError
            raise messaging.UnregisteredError("Registration token is not registered")
        return "message-id-123"

    with patch(
        "firebase_admin.auth.verify_id_token",
        return_value={"uid": "guardian-1", "email": "sajid@example.com"},
    ):
        with patch("firebase_admin.messaging.send", side_effect=mock_send_impl):
            res = client.post(
                "/guardian/connect",
                json={"invite_code": code},
                headers={"Authorization": "Bearer mock-token"},
            )
            assert res.status_code == 201

            # Check that bad-unregistered-token was removed from fcm_tokens
            tokens = fake_db.store["fcm_tokens"]["patient-1"]["tokens"]
            assert len(tokens) == 1
            assert tokens[0]["token"] == "good-token"
            assert tokens[0]["device_id"] == "dev-good"

