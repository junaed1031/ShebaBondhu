from contextlib import contextmanager
from datetime import datetime
from typing import Any, Iterator
from unittest.mock import patch

from fastapi.testclient import TestClient

from app.agents.llm.factory import set_llm_provider
from app.agents.llm.fake import FakeLLMProvider
from app.agents.registry import get_tool_registry
from app.core.datetime_utils import DHAKA_TZ
from app.modules.chat.router import get_now
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 12, 8, 10, 0, 0, tzinfo=DHAKA_TZ)


def _setup_user(
    fake_db: FakeFirestore,
    uid: str,
    role: str = "patient",
    name: str = "Test User",
    language: str = "en",
    is_active: bool = True,
    **extra: Any,
) -> dict[str, Any]:
    doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "name_lower": name.strip().lower(),
        "date_of_birth": "1980-01-01T00:00:00Z",
        "gender": "female",
        "role": role,
        "language": language,
        "phone": "+8801700000000",
        "consent_given": True,
        "consent_given_at": "2026-10-22T10:00:00Z",
        "created_at": "2026-10-22T10:00:00Z",
        "updated_at": "2026-10-22T10:00:00Z",
        "is_active": is_active,
        **extra,
    }
    fake_db.store.setdefault("users", {})[uid] = doc
    return doc


def _setup_doctor(
    fake_db: FakeFirestore,
    uid: str,
    *,
    name: str = "Dr. Nasrin Akter",
    specialty: str = "medicine",
    specialty_other: str | None = None,
    city: str = "Dhaka",
    area: str = "Dhanmondi",
    chamber_address: str = "Lab Aid Hospital, Dhanmondi",
    consultation_fee: str = "800 BDT",
    verification_status: str = "approved",
    is_active: bool = True,
    bmdc_number: str = "A-12345",
    **extra: Any,
) -> dict[str, Any]:
    return _setup_user(
        fake_db,
        uid,
        role="doctor",
        name=name,
        is_active=is_active,
        specialty=specialty,
        specialty_other=specialty_other,
        city=city,
        area=area,
        chamber_address=chamber_address,
        consultation_fee=consultation_fee,
        verification_status=verification_status,
        verified_by="admin-uid-1" if verification_status == "approved" else None,
        verified_at="2026-10-23T10:00:00Z" if verification_status == "approved" else None,
        verification_documents=["https://internal.example/bmdc-doc.pdf"],
        bmdc_number=bmdc_number,
        fcm_tokens=["fcm-secret-token"],
        **extra,
    )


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


def _headers(uid: str) -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


# 1. test_search_only_approved
def test_search_only_approved(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient")
    _setup_doctor(fake_db, "doc-approved", name="Dr. Approved", verification_status="approved", is_active=True)
    _setup_doctor(fake_db, "doc-pending", name="Dr. Pending", verification_status="pending", is_active=True)
    _setup_doctor(fake_db, "doc-rejected", name="Dr. Rejected", verification_status="rejected", is_active=True)
    _setup_doctor(fake_db, "doc-inactive", name="Dr. Inactive", verification_status="approved", is_active=False)

    with _as_user(test_app, "patient-1"):
        res = client.get("/doctors/search", headers=_headers("patient-1"))
    assert res.status_code == 200
    ids = [d["id"] for d in res.json()["doctors"]]
    assert ids == ["doc-approved"]


# 2. test_pending_doctor_hidden_from_search
def test_pending_doctor_hidden_from_search(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient")
    _setup_doctor(
        fake_db,
        "doc-pending-1",
        name="Dr. Tariq",
        specialty="cardiology",
        city="Dhaka",
        area="Banani",
        verification_status="pending",
    )

    with _as_user(test_app, "patient-1"):
        res = client.get(
            "/doctors/search?specialty=cardiology&city=Dhaka&area=Banani&name=Dr.%20Tariq",
            headers=_headers("patient-1"),
        )
    assert res.status_code == 200
    assert res.json()["doctors"] == []


# 3. test_pending_doctor_profile_404
def test_pending_doctor_profile_404(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient")
    _setup_doctor(fake_db, "doc-pending", verification_status="pending", is_active=True)
    _setup_doctor(fake_db, "doc-rejected", verification_status="rejected", is_active=True)
    _setup_doctor(fake_db, "doc-deactivated", verification_status="approved", is_active=False)

    with _as_user(test_app, "patient-1"):
        for doc_id in ("doc-pending", "doc-rejected", "doc-deactivated", "patient-1", "missing-id"):
            res = client.get(f"/doctors/{doc_id}", headers=_headers("patient-1"))
            assert res.status_code == 404
            assert res.json()["error"]["code"] == "NOT_FOUND"


# 4. test_filter_by_specialty_city_area
def test_filter_by_specialty_city_area(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient")
    _setup_doctor(
        fake_db,
        "doc-1",
        name="Dr. Ayesha",
        specialty="cardiology",
        city="Dhaka",
        area="Dhanmondi",
    )
    _setup_doctor(
        fake_db,
        "doc-2",
        name="Dr. Bashir",
        specialty="cardiology",
        city="Dhaka",
        area="Uttara",
    )
    _setup_doctor(
        fake_db,
        "doc-3",
        name="Dr. Champa",
        specialty="medicine",
        city="Chattogram",
        area="GEC",
    )

    with _as_user(test_app, "patient-1"):
        res_spec = client.get("/doctors/search?specialty=cardiology", headers=_headers("patient-1"))
        assert res_spec.status_code == 200
        assert [d["id"] for d in res_spec.json()["doctors"]] == ["doc-1", "doc-2"]

        res_city_area = client.get(
            "/doctors/search?specialty=cardiology&city=dhaka&area=dhanmondi",
            headers=_headers("patient-1"),
        )
        assert res_city_area.status_code == 200
        assert [d["id"] for d in res_city_area.json()["doctors"]] == ["doc-1"]

        res_city = client.get("/doctors/search?city=chattogram", headers=_headers("patient-1"))
        assert res_city.status_code == 200
        assert [d["id"] for d in res_city.json()["doctors"]] == ["doc-3"]


# 5. test_name_prefix_search
def test_name_prefix_search(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient")
    _setup_doctor(fake_db, "doc-nasrin", name="Dr. Nasrin Akter")
    _setup_doctor(fake_db, "doc-nasim", name="Dr. Nasim Uddin")
    _setup_doctor(fake_db, "doc-karim", name="Dr. Karim Rahman")

    with _as_user(test_app, "patient-1"):
        res = client.get("/doctors/search?name=dr.%20nas", headers=_headers("patient-1"))
    assert res.status_code == 200
    # Ordered by name ascending: Dr. Nasim Uddin before Dr. Nasrin Akter
    assert [d["id"] for d in res.json()["doctors"]] == ["doc-nasim", "doc-nasrin"]


# 6. test_pagination
def test_pagination(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient")
    for idx, suffix in enumerate(("E", "B", "D", "A", "C")):
        _setup_doctor(fake_db, f"doc-{suffix.lower()}", name=f"Dr. {suffix} Doctor")

    with _as_user(test_app, "patient-1"):
        p1 = client.get("/doctors/search?limit=2", headers=_headers("patient-1"))
        assert p1.status_code == 200
        b1 = p1.json()
        assert [d["id"] for d in b1["doctors"]] == ["doc-a", "doc-b"]
        assert b1["next_cursor"] == "doc-b"

        p2 = client.get(
            f"/doctors/search?limit=2&cursor={b1['next_cursor']}",
            headers=_headers("patient-1"),
        )
        assert p2.status_code == 200
        b2 = p2.json()
        assert [d["id"] for d in b2["doctors"]] == ["doc-c", "doc-d"]
        assert b2["next_cursor"] == "doc-d"

        p3 = client.get(
            f"/doctors/search?limit=2&cursor={b2['next_cursor']}",
            headers=_headers("patient-1"),
        )
        assert p3.status_code == 200
        b3 = p3.json()
        assert [d["id"] for d in b3["doctors"]] == ["doc-e"]
        assert b3["next_cursor"] is None


# 7. test_public_profile_allowlist
def test_public_profile_allowlist(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient")
    _setup_doctor(
        fake_db,
        "doc-public",
        name="Dr. Nasrin Akter",
        specialty="diabetes_endocrinology",
        city="Dhaka",
        area="Dhanmondi",
        chamber_address="Lab Aid Hospital",
        consultation_fee="800 BDT",
        bio="Should not leak if not in docs",
        languages=["bn", "en"],
        years_of_experience=12,
        availability="Sat-Wed",
    )

    forbidden_keys = {
        "email",
        "phone",
        "date_of_birth",
        "uid",
        "bmdc_number",
        "verified_by",
        "verified_at",
        "verification_status",
        "verification_documents",
        "fcm_tokens",
        "is_active",
        "role",
        "name_lower",
        "bio",
        "languages",
        "years_of_experience",
        "availability",
    }

    with _as_user(test_app, "patient-1"):
        res_profile = client.get("/doctors/doc-public", headers=_headers("patient-1"))
        res_search = client.get("/doctors/search", headers=_headers("patient-1"))

    assert res_profile.status_code == 200
    profile_data = res_profile.json()
    assert profile_data["id"] == "doc-public"
    assert profile_data["name"] == "Dr. Nasrin Akter"
    assert profile_data["specialty"] == "diabetes_endocrinology"
    assert profile_data["specialty_en"] == "Diabetes & Endocrinology"
    assert profile_data["city"] == "Dhaka"
    assert profile_data["area"] == "Dhanmondi"
    assert profile_data["chamber_address"] == "Lab Aid Hospital"
    assert profile_data["consultation_fee"] == "800 BDT"
    for key in forbidden_keys:
        assert key not in profile_data

    assert res_search.status_code == 200
    search_item = res_search.json()["doctors"][0]
    for key in forbidden_keys:
        assert key not in search_item


# 8. test_specialty_validation_on_doctor_profile
def test_specialty_validation_on_doctor_profile(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_doctor(fake_db, "doc-1", specialty="", verification_status="pending")

    with _as_user(test_app, "doc-1"):
        # Invalid specialty id -> 422
        r_bad = client.patch(
            "/me",
            json={"specialty": "astrology"},
            headers=_headers("doc-1"),
        )
        assert r_bad.status_code == 422
        assert r_bad.json()["error"]["code"] == "VALIDATION_ERROR"

        # "other" without specialty_other -> 422
        r_other_missing = client.patch(
            "/me",
            json={"specialty": "other"},
            headers=_headers("doc-1"),
        )
        assert r_other_missing.status_code == 422

        # "other" with valid specialty_other -> 200
        r_other_ok = client.patch(
            "/me",
            json={"specialty": "other", "specialty_other": "Nephrology"},
            headers=_headers("doc-1"),
        )
        assert r_other_ok.status_code == 200
        assert r_other_ok.json()["specialty"] == "other"
        assert r_other_ok.json()["specialty_other"] == "Nephrology"

        # Non-"other" specialty with non-empty specialty_other -> 422
        r_conflict = client.patch(
            "/me",
            json={"specialty": "cardiology", "specialty_other": "Something"},
            headers=_headers("doc-1"),
        )
        assert r_conflict.status_code == 422

        # Valid canonical specialty id -> 200 and clears stale specialty_other
        r_ok = client.patch(
            "/me",
            json={"specialty": "cardiology"},
            headers=_headers("doc-1"),
        )
        assert r_ok.status_code == 200
        assert r_ok.json()["specialty"] == "cardiology"
        assert fake_db.store["users"]["doc-1"]["specialty_other"] is None


# 9. test_guardian_can_search
def test_guardian_can_search(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "guardian-1", role="guardian")
    _setup_doctor(fake_db, "doc-1", name="Dr. Guardian Visible")

    with _as_user(test_app, "guardian-1"):
        res_search = client.get("/doctors/search", headers=_headers("guardian-1"))
        res_detail = client.get("/doctors/doc-1", headers=_headers("guardian-1"))
    assert res_search.status_code == 200
    assert [d["id"] for d in res_search.json()["doctors"]] == ["doc-1"]
    assert res_detail.status_code == 200
    assert res_detail.json()["id"] == "doc-1"


# 10. test_search_requires_auth
def test_search_requires_auth(client: TestClient, fake_db: FakeFirestore) -> None:
    _setup_doctor(fake_db, "doc-1")
    res_search = client.get("/doctors/search")
    res_detail = client.get("/doctors/doc-1")
    assert res_search.status_code == 401
    assert res_detail.status_code == 401


# 11. test_search_doctors_tool_is_read_and_executes_without_card
def test_search_doctors_tool_is_read_and_executes_without_card(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    reg = get_tool_registry()
    tool_def = reg.get("search_doctors")
    assert tool_def is not None
    assert tool_def.kind == "read"
    assert "specialties" in tool_def.description.lower()
    assert "cardiology" in tool_def.description
    assert "হৃদরোগ" in tool_def.description
    assert "hridrog" in tool_def.description

    _setup_user(fake_db, "patient-1", role="patient", language="en")
    _setup_doctor(
        fake_db,
        "doc-cardio-1",
        name="Dr. Heart Care",
        specialty="cardiology",
        city="Dhaka",
        area="Dhanmondi",
        consultation_fee="1000 BDT",
    )
    _setup_doctor(
        fake_db,
        "doc-pending",
        name="Dr. Heart Pending",
        specialty="cardiology",
        city="Dhaka",
        area="Dhanmondi",
        verification_status="pending",
    )

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "search_doctors",
                    "args": {"specialty": "cardiology", "area": "Dhanmondi"},
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1"):
        res = client.post(
            "/chat/messages",
            json={"message": "I need a heart doctor in Dhanmondi"},
            headers=_headers("patient-1"),
        )

    assert res.status_code == 200
    body = res.json()
    assert body["pending_action"] is None
    assert body["agent"] == "doctor"
    assert isinstance(body["doctor_results"], list)
    assert len(body["doctor_results"]) == 1
    card = body["doctor_results"][0]
    assert card["id"] == "doc-cardio-1"
    assert card["name"] == "Dr. Heart Care"
    assert card["specialty"] == "Cardiology"
    assert card["area"] == "Dhanmondi"
    assert card["fee"] == "1000 BDT"
    assert "1 verified doctor" in body["assistant_message"]["content"]
    assert fake_db.store.get("users/patient-1/pending_actions", {}) == {}


# 12. test_tool_returns_max_5
def test_tool_returns_max_5(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient", language="en")
    for idx in range(7):
        _setup_doctor(
            fake_db,
            f"doc-{idx}",
            name=f"Dr. Medicine {idx}",
            specialty="medicine",
            city="Dhaka",
        )

    fake_llm = FakeLLMProvider(
        tool_responses=[[{"name": "search_doctors", "args": {"specialty": "medicine"}}]]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1"):
        res = client.post(
            "/chat/messages",
            json={"message": "Find medicine doctors"},
            headers=_headers("patient-1"),
        )

    assert res.status_code == 200
    body = res.json()
    assert len(body["doctor_results"]) == 5


# 13. test_tool_no_match_message
def test_tool_no_match_message(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient", language="en")
    _setup_doctor(fake_db, "doc-1", specialty="medicine", city="Dhaka", area="Dhanmondi")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "search_doctors",
                    "args": {"specialty": "neurology", "area": "Mirpur"},
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1"):
        res = client.post(
            "/chat/messages",
            json={"message": "Find a neurologist in Mirpur"},
            headers=_headers("patient-1"),
        )

    assert res.status_code == 200
    body = res.json()
    assert body["doctor_results"] == []
    reply_text = body["assistant_message"]["content"].lower()
    assert "no verified doctors matched" in reply_text
    assert "widen" in reply_text


# 14. test_unknown_specialty_asks_question
def test_unknown_specialty_asks_question(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_user(fake_db, "patient-1", role="patient", language="en")
    _setup_doctor(fake_db, "doc-1", specialty="medicine")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [{"name": "search_doctors", "args": {"specialty": "alien_medicine"}}]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1"):
        res = client.post(
            "/chat/messages",
            json={"message": "Find an alien_medicine doctor"},
            headers=_headers("patient-1"),
        )

    assert res.status_code == 200
    body = res.json()
    assert body["doctor_results"] == []
    assert body["reason_code"] == "unknown_specialty"
    assert "which specialty" in body["assistant_message"]["content"].lower()


# 15. test_doctor_sees_own_verification_status
def test_doctor_sees_own_verification_status(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _setup_doctor(fake_db, "doc-waiting", verification_status="pending")

    with _as_user(test_app, "doc-waiting"):
        res = client.get("/me", headers=_headers("doc-waiting"))

    assert res.status_code == 200
    data = res.json()
    assert data["uid"] == "doc-waiting"
    assert data["role"] == "doctor"
    assert data["verification_status"] == "pending"
