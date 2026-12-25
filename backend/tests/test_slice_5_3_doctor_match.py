from contextlib import contextmanager
from datetime import datetime
from typing import Any, Iterator
from unittest.mock import patch

from fastapi.testclient import TestClient

from app.agents.doctor_match import (
    DoctorMatchService,
    load_specialty_hints,
    pick_specialties_with_reasons,
    set_doctor_match_service,
)
from app.agents.llm.base import LLMProvider, LLMResponse, LLMToolResponse
from app.agents.llm.factory import set_llm_provider
from app.agents.llm.fake import FakeLLMProvider
from app.agents.prompts.triage_prompt import get_triage_system_prompt
from app.agents.registry import get_tool_registry, pydantic_model_to_json_schema
from app.core.datetime_utils import DHAKA_TZ
from app.modules.chat.router import get_now
from app.modules.doctor.specialties import get_valid_specialty_ids
from app.modules.pdf.service import PdfService, set_pdf_service
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 12, 24, 10, 0, 0, tzinfo=DHAKA_TZ)

PUBLIC_SUGGESTION_ALLOWED_KEYS = {
    "id",
    "name",
    "specialty",
    "specialty_name",
    "specialty_en",
    "specialty_bn",
    "city",
    "area",
    "chamber_address",
    "consultation_fee",
    "reason",
}


class FailingLLMProvider(LLMProvider):
    """LLM spy that fails loudly if invoked."""

    def __init__(self) -> None:
        self.calls = 0

    async def generate(self, *args: Any, **kwargs: Any) -> LLMResponse:
        self.calls += 1
        raise AssertionError("LLM generate() must not be called")

    async def generate_with_tools(self, *args: Any, **kwargs: Any) -> LLMToolResponse:
        self.calls += 1
        raise AssertionError("LLM generate_with_tools() must not be called")


def _seed_user(
    fake_db: FakeFirestore,
    uid: str,
    *,
    role: str = "patient",
    name: str = "Rahela Begum",
    language: str = "en",
    is_active: bool = True,
    conditions: list[str] | None = None,
    city: str | None = None,
    **extra: Any,
) -> dict[str, Any]:
    doc: dict[str, Any] = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "name_lower": name.strip().lower(),
        "date_of_birth": "1964-03-15",
        "gender": "female",
        "role": role,
        "language": language,
        "phone": "+8801712345678",
        "consent_given": True,
        "consent_given_at": "2026-10-22T10:00:00Z",
        "created_at": "2026-10-22T10:00:00Z",
        "updated_at": "2026-10-22T10:00:00Z",
        "is_active": is_active,
        **extra,
    }
    if conditions is not None:
        doc["conditions"] = conditions
    if city is not None:
        doc["city"] = city
    fake_db.store.setdefault("users", {})[uid] = doc
    return doc


def _seed_doctor(
    fake_db: FakeFirestore,
    uid: str,
    *,
    name: str,
    specialty: str = "medicine",
    city: str = "Dhaka",
    area: str = "Dhanmondi",
    chamber_address: str = "Lab Aid Hospital, Dhanmondi",
    consultation_fee: str = "800 BDT",
    verification_status: str = "approved",
    is_active: bool = True,
) -> dict[str, Any]:
    return _seed_user(
        fake_db,
        uid,
        role="doctor",
        name=name,
        specialty=specialty,
        city=city,
        area=area,
        chamber_address=chamber_address,
        consultation_fee=consultation_fee,
        verification_status=verification_status,
        is_active=is_active,
        bmdc_number="A-99999",
        verified_by="admin-1" if verification_status == "approved" else None,
        verification_documents=["https://internal.example/doc.pdf"],
        fcm_tokens=["secret-fcm-token"],
    )


def _seed_chat_triage_message(
    fake_db: FakeFirestore,
    user_id: str,
    *,
    session_id: str = "session-1",
    msg_id: str = "msg-1",
    severity: str = "yellow",
    reason_code: str = "high_sugar",
    created_at: str = "2026-12-24T09:00:00+06:00",
    seq: int = 2,
    content: str = "PRIVATE CHAT TEXT MUST NOT BE READ",
) -> None:
    session_col = f"users/{user_id}/chat_sessions"
    fake_db.store.setdefault(session_col, {})[session_id] = {
        "id": session_id,
        "title": "triage",
        "created_at": created_at,
        "updated_at": created_at,
        "is_active": True,
        "last_severity": severity,
        "message_count": seq,
    }
    msg_col = f"users/{user_id}/chat_sessions/{session_id}/messages"
    fake_db.store.setdefault(msg_col, {})[msg_id] = {
        "id": msg_id,
        "role": "assistant",
        "content": content,
        "language": "en",
        "severity": severity,
        "metadata": {"reason_code": reason_code},
        "created_at": created_at,
        "seq": seq,
    }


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


# 1. test_hints_map_reason_codes_and_conditions
def test_hints_map_reason_codes_and_conditions() -> None:
    hints = load_specialty_hints()
    valid_ids = get_valid_specialty_ids()

    # Every specialty referenced in specialty_hints.json must exist in specialties.json
    for sid in hints.fallback.specialties:
        assert sid in valid_ids
    for entry in hints.reason_codes.values():
        assert all(sid in valid_ids for sid in entry.specialties)
        assert entry.reason_en and entry.reason_bn
    for entry in hints.conditions.values():
        assert all(sid in valid_ids for sid in entry.specialties)
        assert entry.reason_en and entry.reason_bn

    # Triage reason code + condition picks up to 2 distinct specialties with plain reasons
    choices = pick_specialties_with_reasons(
        triage_reason_code="high_bp",
        conditions=["Diabetes", "Asthma"],
    )
    assert len(choices) == 2
    assert choices[0].specialty_id == "cardiology"
    assert choices[1].specialty_id == "diabetes_endocrinology"
    assert "diabetes" in choices[1].reason_en.lower()
    assert choices[1].reason_bn

    # Exact mobile checklist keys all map cleanly (including Bangla aliases)
    for checklist_cond, expected_first in [
        ("Diabetes", "diabetes_endocrinology"),
        ("Hypertension", "cardiology"),
        ("Heart Disease", "cardiology"),
        ("Kidney Disease", "medicine"),
        ("Asthma", "medicine"),
        ("ডায়াবেটিস", "diabetes_endocrinology"),
    ]:
        picked = pick_specialties_with_reasons(conditions=[checklist_cond])
        assert picked[0].specialty_id == expected_first
        assert len(picked) <= 2


# 2. test_suggestions_only_approved
def test_suggestions_only_approved(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "patient-1", role="patient", conditions=["Diabetes"])
    for idx in range(6):
        _seed_doctor(
            fake_db,
            f"doc-app-{idx}",
            name=f"Dr. Approved {idx}",
            specialty="diabetes_endocrinology" if idx < 4 else "medicine",
            verification_status="approved",
            is_active=True,
        )
    _seed_doctor(fake_db, "doc-pending", name="Dr. Pending", specialty="diabetes_endocrinology", verification_status="pending")
    _seed_doctor(fake_db, "doc-rejected", name="Dr. Rejected", specialty="diabetes_endocrinology", verification_status="rejected")
    _seed_doctor(fake_db, "doc-inactive", name="Dr. Inactive", specialty="diabetes_endocrinology", verification_status="approved", is_active=False)

    with _as_user(test_app, "patient-1"):
        res = client.get("/doctors/suggestions", headers=_headers("patient-1"))

    assert res.status_code == 200
    body = res.json()
    suggestions = body["suggestions"]
    assert len(suggestions) == 5
    returned_ids = {d["id"] for d in suggestions}
    assert "doc-pending" not in returned_ids
    assert "doc-rejected" not in returned_ids
    assert "doc-inactive" not in returned_ids

    for doc in suggestions:
        assert set(doc.keys()) == PUBLIC_SUGGESTION_ALLOWED_KEYS
        assert doc["reason"]
        for forbidden in ("email", "phone", "bmdc_number", "uid", "fcm_tokens", "verification_documents", "date_of_birth"):
            assert forbidden not in doc


# 3. test_suggestions_city_ordering
def test_suggestions_city_ordering(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(
        fake_db,
        "patient-1",
        role="patient",
        conditions=["Hypertension"],
        city="Chattogram",
    )
    _seed_doctor(fake_db, "doc-dhk-1", name="Dr. Alpha", specialty="cardiology", city="Dhaka")
    _seed_doctor(fake_db, "doc-ctg-1", name="Dr. Zeta", specialty="cardiology", city="Chattogram")
    _seed_doctor(fake_db, "doc-ctg-2", name="Dr. Beta", specialty="medicine", city="chattogram")
    _seed_doctor(fake_db, "doc-syl-1", name="Dr. Gamma", specialty="cardiology", city="Sylhet")

    with _as_user(test_app, "patient-1"):
        res = client.get("/doctors/suggestions", headers=_headers("patient-1"))

    assert res.status_code == 200
    ordered_ids = [d["id"] for d in res.json()["suggestions"]]
    # City matches come first (specialty priority then name), then non-matching cities
    assert ordered_ids == ["doc-ctg-1", "doc-ctg-2", "doc-dhk-1", "doc-syl-1"]


# 4. test_suggestions_no_llm_call
def test_suggestions_no_llm_call(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    spy_llm = FailingLLMProvider()
    set_llm_provider(spy_llm)

    _seed_user(fake_db, "patient-1", role="patient", conditions=["Diabetes"], city="Dhaka")
    _seed_chat_triage_message(
        fake_db,
        "patient-1",
        severity="yellow",
        reason_code="high_sugar",
    )
    _seed_doctor(fake_db, "doc-1", name="Dr. Rahim", specialty="diabetes_endocrinology", city="Dhaka")

    with _as_user(test_app, "patient-1"):
        res = client.get("/doctors/suggestions", headers=_headers("patient-1"))
    assert res.status_code == 200
    assert len(res.json()["suggestions"]) == 1
    assert spy_llm.calls == 0

    # Also works with no LLM configured at all
    set_llm_provider(None)
    with _as_user(test_app, "patient-1"):
        res2 = client.get("/doctors/suggestions", headers=_headers("patient-1"))
    assert res2.status_code == 200
    assert len(res2.json()["suggestions"]) == 1


# 5. test_yellow_chat_response_has_suggestions
def test_yellow_chat_response_has_suggestions(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "patient-1", role="patient", language="en", conditions=["Diabetes"], city="Dhaka")
    for idx in range(5):
        _seed_doctor(
            fake_db,
            f"doc-{idx}",
            name=f"Dr. Sugar {idx}",
            specialty="diabetes_endocrinology",
            city="Dhaka",
        )

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "reply",
                    "args": {
                        "severity": "yellow",
                        "reason_code": "high_sugar",
                        "text": "Please consider seeing a doctor soon.",
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1"):
        res = client.post(
            "/chat/messages",
            headers=_headers("patient-1"),
            json={"message": "My sugar has stayed elevated for two days"},
        )

    assert res.status_code == 200
    body = res.json()
    assert body["severity"] == "yellow"
    assert body["suggest_doctor"] is True
    suggestions = body["doctor_suggestions"]
    assert isinstance(suggestions, list)
    assert len(suggestions) == 3
    for card in suggestions:
        assert card["id"].startswith("doc-")
        assert card["reason"]


# 6. test_green_response_has_none
def test_green_response_has_none(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "patient-1", role="patient", language="en", conditions=["Diabetes"])
    _seed_doctor(fake_db, "doc-1", name="Dr. Rahim", specialty="diabetes_endocrinology")

    fake_llm = FakeLLMProvider(
        tool_responses=[
            [
                {
                    "name": "reply",
                    "args": {
                        "severity": "green",
                        "reason_code": "general_guidance",
                        "text": "Rest and drink plenty of water.",
                    },
                }
            ]
        ]
    )
    set_llm_provider(fake_llm)

    with _as_user(test_app, "patient-1"):
        res_green = client.post(
            "/chat/messages",
            headers=_headers("patient-1"),
            json={"message": "How much water should I drink today?"},
        )
    assert res_green.status_code == 200
    assert res_green.json()["severity"] == "green"
    assert res_green.json()["doctor_suggestions"] is None

    # Red response also has no doctor_suggestions
    with _as_user(test_app, "patient-1"):
        res_red = client.post(
            "/chat/messages",
            headers=_headers("patient-1"),
            json={"message": "I have chest pain right now"},
        )
    assert res_red.status_code == 200
    assert res_red.json()["severity"] == "red"
    assert res_red.json()["doctor_suggestions"] is None


# 7. test_suggestion_failure_does_not_fail_chat
def test_suggestion_failure_does_not_fail_chat(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "patient-1", role="patient", language="en")

    class ExplodingDoctorMatchService(DoctorMatchService):
        async def suggest_for_patient(self, **kwargs: Any) -> dict[str, Any]:
            raise RuntimeError("Firestore temporary failure")

    set_doctor_match_service(ExplodingDoctorMatchService())
    set_llm_provider(
        FakeLLMProvider(
            tool_responses=[
                [
                    {
                        "name": "reply",
                        "args": {
                            "severity": "yellow",
                            "reason_code": "persistent_fever",
                            "text": "Please consider seeing a doctor soon.",
                        },
                    }
                ]
            ]
        )
    )

    with _as_user(test_app, "patient-1"):
        res = client.post(
            "/chat/messages",
            headers=_headers("patient-1"),
            json={"message": "I have had fever for four days"},
        )

    assert res.status_code == 200
    body = res.json()
    assert body["severity"] == "yellow"
    assert body["suggest_doctor"] is True
    assert body["doctor_suggestions"] is None


# 8. test_suggest_doctors_tool_is_read
def test_suggest_doctors_tool_is_read(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    registry = get_tool_registry()
    tool_def = registry.get("suggest_doctors")
    assert tool_def is not None
    assert tool_def.kind == "read"
    assert tool_def.summariser is None

    _seed_user(fake_db, "patient-en", role="patient", language="en", conditions=["Diabetes"], city="Dhaka")
    _seed_user(fake_db, "patient-bn", role="patient", language="bn", conditions=["Diabetes"], city="Dhaka")
    _seed_doctor(fake_db, "doc-1", name="Dr. Karim", specialty="diabetes_endocrinology", city="Dhaka")

    set_llm_provider(
        FakeLLMProvider(
            tool_responses=[
                [{"name": "suggest_doctors", "args": {}}],
                [{"name": "suggest_doctors", "args": {}}],
            ]
        )
    )

    with _as_user(test_app, "patient-en"):
        res_en = client.post(
            "/chat/messages",
            headers=_headers("patient-en"),
            json={"message": "I need a doctor"},
        )
    assert res_en.status_code == 200
    body_en = res_en.json()
    assert body_en["pending_action"] is None
    assert body_en["agent"] == "doctor"
    assert len(body_en["doctor_results"]) == 1
    assert body_en["doctor_results"][0]["id"] == "doc-1"
    assert "diabetes" in body_en["doctor_results"][0]["reason"].lower()
    assert "verified" in body_en["assistant_message"]["content"].lower()

    with _as_user(test_app, "patient-bn"):
        res_bn = client.post(
            "/chat/messages",
            headers=_headers("patient-bn"),
            json={"message": "কোন ডাক্তার দেখাব"},
        )
    assert res_bn.status_code == 200
    body_bn = res_bn.json()
    assert body_bn["pending_action"] is None
    assert body_bn["agent"] == "doctor"
    assert len(body_bn["doctor_results"]) == 1
    assert "ডায়াবেটিস" in body_bn["doctor_results"][0]["reason"]
    assert "ডাক্তার" in body_bn["assistant_message"]["content"]


# 9. test_generate_summary_tool_returns_action_not_pdf
def test_generate_summary_tool_returns_action_not_pdf(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    registry = get_tool_registry()
    tool_def = registry.get("generate_doctor_summary")
    assert tool_def is not None
    assert tool_def.kind == "read"
    assert tool_def.summariser is None

    class ForbiddenPdfService(PdfService):
        def __init__(self) -> None:
            pass

        async def generate_patient_summary(self, *args: Any, **kwargs: Any) -> Any:
            raise AssertionError("PdfService must not be called by generate_doctor_summary tool")

    set_pdf_service(ForbiddenPdfService())
    _seed_user(fake_db, "patient-en", role="patient", language="en")
    _seed_user(fake_db, "patient-bn", role="patient", language="bn")

    set_llm_provider(
        FakeLLMProvider(
            tool_responses=[
                [
                    {
                        "name": "generate_doctor_summary",
                        "args": {"days": 30, "note": "Check morning sugar"},
                    }
                ],
                [{"name": "generate_doctor_summary", "args": {}}],
            ]
        )
    )

    with _as_user(test_app, "patient-en"):
        res_en = client.post(
            "/chat/messages",
            headers=_headers("patient-en"),
            json={"message": "Make a summary for my doctor"},
        )
    assert res_en.status_code == 200
    assert "application/json" in res_en.headers.get("content-type", "")
    body_en = res_en.json()
    assert body_en["pending_action"] is None
    assert body_en["agent"] == "doctor"
    assert body_en["action"] == {
        "type": "open_summary_pdf",
        "days": 30,
        "note": "Check morning sugar",
    }
    assert "30 days" in body_en["assistant_message"]["content"]

    with _as_user(test_app, "patient-bn"):
        res_bn = client.post(
            "/chat/messages",
            headers=_headers("patient-bn"),
            json={"message": "ডাক্তারের জন্য সারাংশ তৈরি করুন"},
        )
    assert res_bn.status_code == 200
    body_bn = res_bn.json()
    assert body_bn["pending_action"] is None
    assert body_bn["action"] == {
        "type": "open_summary_pdf",
        "days": 14,
        "note": None,
    }
    assert "১৪ দিনের" in body_bn["assistant_message"]["content"]


# 10. test_tools_patient_only
def test_tools_patient_only(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "guardian-1", role="guardian")
    _seed_doctor(fake_db, "doctor-1", name="Dr. One")

    # REST endpoint is patient-only
    for uid in ("guardian-1", "doctor-1"):
        with _as_user(test_app, uid):
            res = client.get("/doctors/suggestions", headers=_headers(uid))
        assert res.status_code == 403

    # Registry declarations expose both tools only to patient
    registry = get_tool_registry()
    patient_tools = {d["name"] for d in registry.get_declarations("patient")}
    assert "suggest_doctors" in patient_tools
    assert "generate_doctor_summary" in patient_tools

    for role in ("guardian", "doctor", "admin"):
        role_tools = {d["name"] for d in registry.get_declarations(role)}
        assert "suggest_doctors" not in role_tools
        assert "generate_doctor_summary" not in role_tools

    # Neither tool exposes user_id/uid in its JSON schema
    for name in ("suggest_doctors", "generate_doctor_summary"):
        schema = pydantic_model_to_json_schema(registry.get(name).args_model)
        props = set((schema.get("properties") or {}).keys())
        assert "user_id" not in props
        assert "uid" not in props


# 11. test_unknown_reason_code_falls_back_to_general
def test_unknown_reason_code_falls_back_to_general(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_user(fake_db, "patient-1", role="patient", language="en")
    _seed_chat_triage_message(
        fake_db,
        "patient-1",
        severity="yellow",
        reason_code="completely_unknown_xyz_code",
    )
    _seed_doctor(fake_db, "doc-gp", name="Dr. GP", specialty="general_physician")
    _seed_doctor(fake_db, "doc-med", name="Dr. Med", specialty="medicine")
    _seed_doctor(fake_db, "doc-eye", name="Dr. Eye", specialty="eye")

    with _as_user(test_app, "patient-1"):
        res = client.get("/doctors/suggestions", headers=_headers("patient-1"))

    assert res.status_code == 200
    body = res.json()
    assert body["specialties"] == ["general_physician", "medicine"]
    returned_ids = [d["id"] for d in body["suggestions"]]
    assert returned_ids == ["doc-gp", "doc-med"]
    assert "general physician" in body["suggestions"][0]["reason"].lower()


def test_tool_calling_system_prompt_includes_doctor_match_rules() -> None:
    prompt_en = get_triage_system_prompt("en", now=FIXED_NOW)
    assert "suggest_doctors" in prompt_en
    assert "search_doctors" in prompt_en
    assert "generate_doctor_summary" in prompt_en
    assert "never describe medical conditions" in prompt_en.lower()
    assert "never recommend treatments" in prompt_en.lower()

    prompt_bn = get_triage_system_prompt("bn", now=FIXED_NOW)
    assert "suggest_doctors" in prompt_bn
    assert "search_doctors" in prompt_bn
    assert "generate_doctor_summary" in prompt_bn
    assert "বিবরণ দেবেন না" in prompt_bn
    assert "চিকিৎসার পরামর্শ দেবেন না" in prompt_bn
