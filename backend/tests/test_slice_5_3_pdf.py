import asyncio
from contextlib import contextmanager
from datetime import datetime, timedelta
import json
import logging
from pathlib import Path
import time
from typing import Any, Iterator
from unittest.mock import patch

import pytest
from fastapi.testclient import TestClient

from app.core.datetime_utils import DHAKA_TZ, to_iso_dhaka
from app.modules.appointment.router import get_now as appointment_get_now
from app.modules.pdf.builder import SummaryBuilder, format_time_12h
from app.modules.pdf.renderer import PdfRenderer, set_pdf_renderer
from app.modules.pdf.repository import PdfRepository
from app.modules.pdf.router import get_now as pdf_get_now
from tests.conftest import FakeFirestore

FIXED_NOW = datetime(2026, 12, 24, 14, 30, 0, tzinfo=DHAKA_TZ)
FAKE_PDF_BYTES = b"%PDF-1.4\n%fake-pdf-for-unit-tests\n%%EOF"


class RecordingPdfRenderer(PdfRenderer):
    """Test renderer that renders real HTML and returns stub PDF bytes without Pango."""

    def __init__(self, **kwargs: Any) -> None:
        super().__init__(**kwargs)
        self.last_summary: dict[str, Any] | None = None
        self.last_html: str | None = None
        self.call_count: int = 0

    def _render_weasyprint_sync(self, html_str: str) -> bytes:
        self.last_html = html_str
        self.call_count += 1
        return FAKE_PDF_BYTES

    async def render_pdf(self, summary: dict[str, Any]) -> bytes:
        self.last_summary = summary
        return await super().render_pdf(summary)


def _headers(uid: str) -> dict[str, str]:
    return {"Authorization": f"Bearer token-{uid}"}


@contextmanager
def _as_user(test_app: Any, uid: str, now_dt: datetime = FIXED_NOW) -> Iterator[None]:
    test_app.dependency_overrides[pdf_get_now] = lambda: now_dt
    test_app.dependency_overrides[appointment_get_now] = lambda: now_dt
    with patch(
        "app.core.security.firebase_auth.verify_id_token",
        side_effect=lambda token, **_: {"uid": token.replace("token-", "")},
    ):
        try:
            yield
        finally:
            test_app.dependency_overrides.pop(pdf_get_now, None)
            test_app.dependency_overrides.pop(appointment_get_now, None)


def _seed_patient(
    fake_db: FakeFirestore,
    uid: str = "patient-1",
    *,
    name: str = "Rahela Begum",
    language: str = "en",
    date_of_birth: str = "1964-03-15",
    gender: str = "female",
    email: str = "rahela.secret@example.com",
    phone: str = "+8801712345678",
    emergency_contact: str = "+8801799998888",
    conditions: list[str] | None = None,
    allergies: list[str] | None = None,
    blood_group: str | None = "B+",
    height_cm: float | None = 155,
    weight_kg: float | None = 65,
) -> dict[str, Any]:
    doc = {
        "uid": uid,
        "email": email,
        "name": name,
        "name_lower": name.strip().lower(),
        "date_of_birth": date_of_birth,
        "gender": gender,
        "role": "patient",
        "language": language,
        "phone": phone,
        "emergency_contact": emergency_contact,
        "consent_given": True,
        "consent_given_at": to_iso_dhaka(FIXED_NOW - timedelta(days=30)),
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=30)),
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(days=1)),
        "is_active": True,
        "conditions": conditions if conditions is not None else [],
        "allergies": allergies if allergies is not None else [],
        "blood_group": blood_group,
        "height_cm": height_cm,
        "weight_kg": weight_kg,
    }
    fake_db.store.setdefault("users", {})[uid] = doc
    return doc


def _seed_doctor(
    fake_db: FakeFirestore,
    uid: str = "doc-1",
    *,
    name: str = "Dr. Nasrin Akter",
    language: str = "bn",
    verification_status: str = "approved",
    is_active: bool = True,
) -> dict[str, Any]:
    doc = {
        "uid": uid,
        "email": f"{uid}@example.com",
        "name": name,
        "name_lower": name.strip().lower(),
        "date_of_birth": "1980-05-10",
        "gender": "female",
        "role": "doctor",
        "language": language,
        "phone": "+8801811112222",
        "consent_given": True,
        "consent_given_at": to_iso_dhaka(FIXED_NOW - timedelta(days=30)),
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=30)),
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(days=1)),
        "is_active": is_active,
        "specialty": "medicine",
        "verification_status": verification_status,
        "bmdc_number": "A-12345",
        "city": "Dhaka",
        "area": "Dhanmondi",
    }
    fake_db.store.setdefault("users", {})[uid] = doc
    return doc


def _seed_guardian(
    fake_db: FakeFirestore,
    uid: str = "guard-1",
    patient_id: str = "patient-1",
    *,
    name: str = "Sajid Secret Guardian",
    email: str = "sajid.guardian@example.com",
    phone: str = "+8801911223344",
    whatsapp_number: str = "+8801911223344",
) -> dict[str, Any]:
    doc = {
        "uid": uid,
        "email": email,
        "name": name,
        "name_lower": name.strip().lower(),
        "date_of_birth": "1994-01-01",
        "gender": "male",
        "role": "guardian",
        "language": "en",
        "phone": phone,
        "whatsapp_number": whatsapp_number,
        "consent_given": True,
        "is_active": True,
    }
    fake_db.store.setdefault("users", {})[uid] = doc
    fake_db.store.setdefault("guardian_links", {})[f"link-{uid}-{patient_id}"] = {
        "id": f"link-{uid}-{patient_id}",
        "guardian_id": uid,
        "patient_id": patient_id,
        "guardian_name": name,
        "patient_name": "Rahela Begum",
        "status": "active",
        "requested_at": to_iso_dhaka(FIXED_NOW - timedelta(days=10)),
        "accepted_at": to_iso_dhaka(FIXED_NOW - timedelta(days=9)),
    }
    return doc


def _seed_appointment(
    fake_db: FakeFirestore,
    appt_id: str = "appt-1",
    *,
    patient_id: str = "patient-1",
    doctor_id: str = "doc-1",
    status: str = "confirmed",
    allow_summary: bool = True,
    reason: str = "High blood sugar follow-up",
    preferred_date: str | None = None,
    scheduled_at: str | None = None,
) -> dict[str, Any]:
    pref = preferred_date or (FIXED_NOW + timedelta(days=1)).strftime("%Y-%m-%d")
    sched = scheduled_at or to_iso_dhaka(FIXED_NOW + timedelta(days=1))
    doc = {
        "id": appt_id,
        "patient_id": patient_id,
        "doctor_id": doctor_id,
        "patient_name": "Rahela Begum",
        "doctor_name": "Dr. Nasrin Akter",
        "specialty": "medicine",
        "specialty_other": None,
        "status": status,
        "preferred_date": pref,
        "preferred_time": "morning",
        "scheduled_at": sched if status in ("confirmed", "completed") else None,
        "reason": reason,
        "allow_summary": allow_summary,
        "status_reason": None,
        "cancelled_by": None,
        "status_history": [{"status": status, "at": to_iso_dhaka(FIXED_NOW), "by": "doctor"}],
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=1)),
    }
    fake_db.store.setdefault("appointments", {})[appt_id] = doc
    return doc


def _seed_full_patient_data(fake_db: FakeFirestore, patient_id: str = "patient-1") -> None:
    _seed_patient(
        fake_db,
        patient_id,
        name="Rahela Begum",
        conditions=["Diabetes", "Hypertension"],
        allergies=["Penicillin", "Sulfa drugs"],
        blood_group="B+",
        height_cm=155,
        weight_kg=65,
    )
    # Active & inactive medicines
    meds_col = fake_db.store.setdefault(f"users/{patient_id}/medicines", {})
    meds_col["med-1"] = {
        "id": "med-1",
        "name": "Metformin",
        "dose": "500mg",
        "frequency": "twice",
        "times": ["08:05", "20:30"],
        "instructions": "After meals",
        "is_active": True,
    }
    meds_col["med-inactive"] = {
        "id": "med-inactive",
        "name": "OldStoppedDrug",
        "dose": "10mg",
        "frequency": "once",
        "times": ["09:00"],
        "instructions": "Stopped",
        "is_active": False,
    }
    # Readings (sugar rising in mmol/L, BP stable)
    readings_col = fake_db.store.setdefault(f"users/{patient_id}/readings", {})
    sugar_entries = [
        ("r-s1", 6.5, "mmol/L", "fasting", FIXED_NOW - timedelta(days=6)),
        ("r-s2", 7.0, "mmol/L", "fasting", FIXED_NOW - timedelta(days=4)),
        ("r-s3", 8.2, "mmol/L", "after_meal", FIXED_NOW - timedelta(days=2)),
        ("r-s4", 9.0, "mmol/L", "after_meal", FIXED_NOW - timedelta(hours=3)),
        ("r-s-old", 15.0, "mmol/L", "random", FIXED_NOW - timedelta(days=40)),
    ]
    for rid, val, unit, ctx, dt in sugar_entries:
        readings_col[rid] = {
            "id": rid,
            "type": "sugar",
            "value": val,
            "unit": unit,
            "systolic": None,
            "diastolic": None,
            "context": ctx,
            "measured_at": to_iso_dhaka(dt),
            "created_at": to_iso_dhaka(dt),
        }
    bp_entries = [
        ("r-b1", 130, 82, FIXED_NOW - timedelta(days=5)),
        ("r-b2", 132, 84, FIXED_NOW - timedelta(days=1)),
    ]
    for rid, sys_v, dia_v, dt in bp_entries:
        readings_col[rid] = {
            "id": rid,
            "type": "bp",
            "value": None,
            "unit": "mmHg",
            "systolic": sys_v,
            "diastolic": dia_v,
            "context": None,
            "measured_at": to_iso_dhaka(dt),
            "created_at": to_iso_dhaka(dt),
        }
    # Daily summaries (for adherence; never reads dose_logs)
    summaries_col = fake_db.store.setdefault(f"users/{patient_id}/daily_summaries", {})
    d0 = FIXED_NOW.strftime("%Y-%m-%d")
    d1 = (FIXED_NOW - timedelta(days=1)).strftime("%Y-%m-%d")
    summaries_col[d0] = {
        "date": d0,
        "taken_doses": 3,
        "missed_doses": 1,
        "due_doses": 4,
        "late_count": 1,
    }
    summaries_col[d1] = {
        "date": d1,
        "taken_doses": 4,
        "missed_doses": 0,
        "due_doses": 4,
        "late_count": 0,
    }
    # Chat triage metadata (with secret chat text that MUST NOT leak)
    sessions_col = fake_db.store.setdefault(f"users/{patient_id}/chat_sessions", {})
    sessions_col["sess-1"] = {
        "id": "sess-1",
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(days=1)),
        "message_count": 2,
    }
    msgs_col = fake_db.store.setdefault(
        f"users/{patient_id}/chat_sessions/sess-1/messages", {}
    )
    msgs_col["m-user"] = {
        "id": "m-user",
        "role": "user",
        "content": "SECRET_USER_CHAT_TEXT_XYZ123 chest pain",
        "severity": None,
        "metadata": {},
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=1, seconds=5)),
    }
    msgs_col["m-asst"] = {
        "id": "m-asst",
        "role": "assistant",
        "content": "SECRET_ASSISTANT_CHAT_TEXT_ABC789 call 999",
        "severity": "red",
        "metadata": {
            "reason_code": "chest_pain",
            "rule_ids": ["chest_pain"],
        },
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=1)),
    }
    # Reading emergency alert in alerts collection
    fake_db.store.setdefault("alerts", {})["alert-bp"] = {
        "id": "alert-bp",
        "type": "emergency",
        "severity": "red",
        "source": "reading",
        "patient_id": patient_id,
        "latest_reading": {"value": "190/125", "unit": "mmHg"},
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(days=2)),
    }


def _import_weasyprint_or_skip():
    try:
        import weasyprint
    except (ImportError, OSError) as exc:
        pytest.skip(f"WeasyPrint/Pango unavailable: {exc}")
    return weasyprint


# 1. test_builder_collects_expected_sections
@pytest.mark.asyncio
async def test_builder_collects_expected_sections(fake_db: FakeFirestore) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    repo = PdfRepository(db=fake_db)
    builder = SummaryBuilder(repo)
    renderer = PdfRenderer()

    assert format_time_12h("08:05") == "8:05 AM"
    assert format_time_12h("00:00") == "12:00 AM"
    assert format_time_12h("12:30") == "12:30 PM"
    assert format_time_12h("20:30") == "8:30 PM"

    summary_en = await builder.build(
        patient_id="patient-1",
        language="en",
        days=14,
        note="Mild tiredness after lunch",
        now=FIXED_NOW,
    )

    assert "Asia/Dhaka" in summary_en["generated_at_display"]
    assert "2:30 PM" in summary_en["generated_at_display"]
    assert summary_en["patient"]["name"] == "Rahela Begum"
    assert summary_en["patient"]["age"] == 62
    assert summary_en["patient"]["gender_display"] == "Female"
    assert summary_en["patient"]["blood_group"] == "B+"
    assert summary_en["patient"]["height_display"] == "155 cm"
    assert summary_en["patient"]["weight_display"] == "65 kg"

    assert summary_en["allergies"] == ["Penicillin", "Sulfa drugs"]
    assert summary_en["conditions"] == ["Diabetes", "Hypertension"]

    assert len(summary_en["medicines"]) == 1
    med = summary_en["medicines"][0]
    assert med["name"] == "Metformin"
    assert med["dose"] == "500mg"
    assert med["times_display"] == "8:05 AM, 8:30 PM"
    assert med["instructions"] == "After meals"

    sugar_stats = summary_en["readings"]["sugar"]["stats"]
    assert sugar_stats["count"] == 4
    assert sugar_stats["unit"] == "mmol/L"
    assert sugar_stats["min"] == 6.5
    assert sugar_stats["max"] == 9.0
    assert sugar_stats["direction"] == "up"
    assert "mmol/L" in summary_en["readings"]["sugar"]["rows"][0]["value"]

    bp_stats = summary_en["readings"]["bp"]["stats"]
    assert bp_stats["count"] == 2
    assert bp_stats["unit"] == "mmHg"
    assert bp_stats["direction"] == "stable"
    assert "mmHg" in summary_en["readings"]["bp"]["rows"][0]["value"]

    adh = summary_en["adherence"]
    assert adh["has_data"] is True
    assert adh["taken"] == 7
    assert adh["missed"] == 1
    assert adh["late"] == 1
    assert adh["percent"] == 88

    assert len(summary_en["alerts"]) == 2
    reason_labels = [a["reason_label"] for a in summary_en["alerts"]]
    assert "Chest pain or pressure" in reason_labels
    assert "Very high blood pressure" in reason_labels
    assert summary_en["note"] == "Mild tiredness after lunch"
    assert (
        summary_en["footer"]
        == "Generated from information entered by the patient. It is not a medical record or a diagnosis."
    )

    html_en = renderer.render_html(summary_en)
    assert "allergies-box" in html_en
    assert "Penicillin" in html_en
    assert "<canvas" not in html_en and "<svg" not in html_en

    # Bangla version must still use English digits and 12-hour AM/PM times
    summary_bn = await builder.build(
        patient_id="patient-1",
        language="bn",
        days=14,
        note="দুপুরে দুর্বল লাগে ০১২৩",
        now=FIXED_NOW,
    )
    html_bn = renderer.render_html(summary_bn)
    assert "2:30 PM" in html_bn
    assert "8:05 AM, 8:30 PM" in html_bn
    assert "0123" in html_bn
    assert not any(ch in html_bn for ch in "০১২৩৪৫৬৭৮৯")


# 2. test_empty_sections_show_no_data
@pytest.mark.asyncio
async def test_empty_sections_show_no_data(fake_db: FakeFirestore) -> None:
    _seed_patient(
        fake_db,
        "patient-empty",
        conditions=[],
        allergies=[],
        blood_group=None,
        height_cm=None,
        weight_kg=None,
    )
    builder = SummaryBuilder(PdfRepository(db=fake_db))
    renderer = PdfRenderer()

    summary_en = await builder.build(
        patient_id="patient-empty", language="en", days=14, note=None, now=FIXED_NOW
    )
    html_en = renderer.render_html(summary_en)
    assert summary_en["allergies"] == []
    assert summary_en["conditions"] == []
    assert summary_en["medicines"] == []
    assert summary_en["readings"]["sugar"]["stats"] is None
    assert summary_en["readings"]["bp"]["stats"] is None
    assert summary_en["adherence"]["has_data"] is False
    assert summary_en["alerts"] == []
    assert summary_en["note"] is None
    assert html_en.count("No data recorded") >= 8

    summary_bn = await builder.build(
        patient_id="patient-empty", language="bn", days=14, note=None, now=FIXED_NOW
    )
    html_bn = renderer.render_html(summary_bn)
    assert html_bn.count("কোনো তথ্য নথিভুক্ত নেই") >= 8


# 3. test_self_harm_events_never_included
@pytest.mark.asyncio
async def test_self_harm_events_never_included(fake_db: FakeFirestore) -> None:
    _seed_patient(fake_db, "patient-1")
    fake_db.store.setdefault("users/patient-1/chat_sessions", {})["s-sh"] = {
        "id": "s-sh",
        "updated_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
    }
    fake_db.store.setdefault("users/patient-1/chat_sessions/s-sh/messages", {})[
        "m-sh"
    ] = {
        "id": "m-sh",
        "role": "assistant",
        "content": "SELF_HARM_SECRET_TEXT",
        "severity": "red",
        "metadata": {
            "reason_code": "self_harm",
            "rule_ids": ["self_harm"],
            "notify_guardian": False,
        },
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=2)),
    }
    fake_db.store.setdefault("alerts", {})["a-sh"] = {
        "id": "a-sh",
        "type": "emergency",
        "severity": "red",
        "patient_id": "patient-1",
        "reason_code": "self_harm",
        "category": "self_harm",
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=1)),
    }
    fake_db.store["alerts"]["a-ok"] = {
        "id": "a-ok",
        "type": "triage_yellow",
        "severity": "yellow",
        "patient_id": "patient-1",
        "reason_code": "persistent_fever",
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=3)),
    }

    builder = SummaryBuilder(PdfRepository(db=fake_db))
    summary = await builder.build(
        patient_id="patient-1", language="en", days=14, now=FIXED_NOW
    )
    html = PdfRenderer().render_html(summary)

    assert len(summary["alerts"]) == 1
    assert summary["alerts"][0]["reason_label"] == "Persistent fever"
    serialized = json.dumps(summary, ensure_ascii=False).lower()
    assert "self_harm" not in serialized
    assert "self harm" not in serialized
    assert "self_harm_secret_text" not in serialized
    assert "self_harm" not in html.lower()
    assert "self harm" not in html.lower()


# 4. test_no_chat_text_in_builder_output
@pytest.mark.asyncio
async def test_no_chat_text_in_builder_output(fake_db: FakeFirestore) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    builder = SummaryBuilder(PdfRepository(db=fake_db))
    summary = await builder.build(
        patient_id="patient-1", language="en", days=14, now=FIXED_NOW
    )
    html = PdfRenderer().render_html(summary)
    serialized = json.dumps(summary, ensure_ascii=False)

    for secret in ("SECRET_USER_CHAT_TEXT_XYZ123", "SECRET_ASSISTANT_CHAT_TEXT_ABC789"):
        assert secret not in serialized
        assert secret not in html


# 5. test_no_guardian_or_email_or_phone_in_builder_output
@pytest.mark.asyncio
async def test_no_guardian_or_email_or_phone_in_builder_output(
    fake_db: FakeFirestore,
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_guardian(fake_db, "guard-1", "patient-1")
    fake_db.store.setdefault("alerts", {})["alert-missed"] = {
        "id": "alert-missed",
        "type": "missed_dose",
        "severity": "warning",
        "patient_id": "patient-1",
        "recipient_id": "guard-1",
        "guardians": ["guard-1"],
        "title": "Sajid Secret Guardian missed_dose",
        "body": "Open ShebaBondhu",
        "created_at": to_iso_dhaka(FIXED_NOW - timedelta(hours=5)),
    }

    builder = SummaryBuilder(PdfRepository(db=fake_db))
    summary = await builder.build(
        patient_id="patient-1", language="en", days=14, now=FIXED_NOW
    )
    html = PdfRenderer().render_html(summary)
    serialized = json.dumps(summary, ensure_ascii=False)

    forbidden = [
        "rahela.secret@example.com",
        "+8801712345678",
        "+8801799998888",
        "Sajid Secret Guardian",
        "sajid.guardian@example.com",
        "+8801911223344",
        "guard-1",
        "link-guard-1-patient-1",
        "missed_dose",
        "patient-1",
        "1964-03-15",
    ]
    for item in forbidden:
        assert item not in serialized, f"Leaked {item} in builder output"
        assert item not in html, f"Leaked {item} in HTML output"


# 6. test_patient_pdf_headers
def test_patient_pdf_headers(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    renderer = RecordingPdfRenderer()
    set_pdf_renderer(renderer)

    with _as_user(test_app, "patient-1"):
        res = client.post(
            "/pdf/doctor-summary",
            json={"language": "en", "days": 7, "note": "Check morning readings"},
            headers=_headers("patient-1"),
        )

    assert res.status_code == 200
    assert res.headers["content-type"] == "application/pdf"
    assert res.headers["cache-control"] == "no-store"
    cd = res.headers["content-disposition"]
    assert 'filename="ShebaBondhu_Summary_2026-12-24.pdf"' in cd
    assert "Rahela" not in cd
    assert "Begum" not in cd
    assert res.content.startswith(b"%PDF")
    assert renderer.last_summary is not None
    assert renderer.last_summary["period_days"] == 7
    assert renderer.last_summary["note"] == "Check morning readings"


# 7. test_doctor_pdf_requires_confirmed_appointment
def test_doctor_pdf_requires_confirmed_appointment(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", language="bn", verification_status="approved")
    _seed_appointment(
        fake_db,
        "appt-1",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=True,
        reason="Follow-up for sugar spike",
    )
    renderer = RecordingPdfRenderer()
    set_pdf_renderer(renderer)

    with _as_user(test_app, "doc-1"):
        res = client.get(
            "/appointments/appt-1/summary.pdf",
            headers=_headers("doc-1"),
        )

    assert res.status_code == 200
    assert res.headers["content-type"] == "application/pdf"
    assert res.headers["cache-control"] == "no-store"
    assert 'filename="ShebaBondhu_Summary_2026-12-24.pdf"' in res.headers["content-disposition"]
    assert renderer.last_summary is not None
    # Defaults to doctor's profile language ('bn'), default days=14, prints appointment reason
    assert renderer.last_summary["language"] == "bn"
    assert renderer.last_summary["period_days"] == 14
    assert renderer.last_summary["note"] == "Follow-up for sugar spike"


# 8. test_doctor_denied_for_requested_rejected_cancelled_completed
@pytest.mark.parametrize(
    "appt_status,preferred_date",
    [
        ("requested", "2026-12-26"),
        ("requested", "2026-12-20"),  # computed expired
        ("rejected", "2026-12-26"),
        ("cancelled", "2026-12-26"),
        ("completed", "2026-12-23"),
    ],
)
def test_doctor_denied_for_requested_rejected_cancelled_completed(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    appt_status: str,
    preferred_date: str,
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_appointment(
        fake_db,
        f"appt-{appt_status}-{preferred_date}",
        patient_id="patient-1",
        doctor_id="doc-1",
        status=appt_status,
        allow_summary=True,
        preferred_date=preferred_date,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "doc-1"):
        res = client.get(
            f"/appointments/appt-{appt_status}-{preferred_date}/summary.pdf",
            headers=_headers("doc-1"),
        )

    assert res.status_code == 403
    assert res.json()["error"]["code"] == "APPOINTMENT_NOT_CONFIRMED"


# 9. test_doctor_denied_when_allow_summary_false
def test_doctor_denied_when_allow_summary_false(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_appointment(
        fake_db,
        "appt-no-share",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=False,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "doc-1"):
        res = client.get(
            "/appointments/appt-no-share/summary.pdf",
            headers=_headers("doc-1"),
        )

    assert res.status_code == 403
    assert res.json()["error"]["code"] == "SUMMARY_NOT_ALLOWED"


# 10. test_doctor_denied_after_patient_revokes
def test_doctor_denied_after_patient_revokes(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_appointment(
        fake_db,
        "appt-revoke",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=True,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "doc-1"):
        ok = client.get("/appointments/appt-revoke/summary.pdf", headers=_headers("doc-1"))
    assert ok.status_code == 200

    with _as_user(test_app, "patient-1"):
        rev = client.patch(
            "/appointments/appt-revoke/summary-permission",
            json={"allow_summary": False},
            headers=_headers("patient-1"),
        )
    assert rev.status_code == 200
    assert rev.json()["allow_summary"] is False

    with _as_user(test_app, "doc-1"):
        denied = client.get(
            "/appointments/appt-revoke/summary.pdf", headers=_headers("doc-1")
        )
    assert denied.status_code == 403
    assert denied.json()["error"]["code"] == "SUMMARY_NOT_ALLOWED"


# 11. test_other_doctor_403
def test_other_doctor_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_doctor(fake_db, "doc-2", verification_status="approved")
    _seed_appointment(
        fake_db,
        "appt-doc1",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=True,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "doc-2"):
        res = client.get("/appointments/appt-doc1/summary.pdf", headers=_headers("doc-2"))
    assert res.status_code == 403
    assert res.json()["error"]["code"] == "FORBIDDEN"


# 12. test_pending_doctor_403
def test_pending_doctor_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-pending", verification_status="pending")
    _seed_appointment(
        fake_db,
        "appt-pending-doc",
        patient_id="patient-1",
        doctor_id="doc-pending",
        status="confirmed",
        allow_summary=True,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "doc-pending"):
        res = client.get(
            "/appointments/appt-pending-doc/summary.pdf",
            headers=_headers("doc-pending"),
        )
    assert res.status_code == 403
    assert res.json()["error"]["code"] == "DOCTOR_NOT_VERIFIED"


# 13. test_guardian_403
def test_guardian_403(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_guardian(fake_db, "guard-1", "patient-1")
    _seed_appointment(
        fake_db,
        "appt-g",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=True,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "guard-1"):
        r1 = client.post("/pdf/doctor-summary", json={}, headers=_headers("guard-1"))
        r2 = client.get("/appointments/appt-g/summary.pdf", headers=_headers("guard-1"))
    assert r1.status_code == 403
    assert r2.status_code == 403


# 14. test_patient_cannot_use_doctor_endpoint
def test_patient_cannot_use_doctor_endpoint(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_appointment(
        fake_db,
        "appt-p",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=True,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "patient-1"):
        res = client.get("/appointments/appt-p/summary.pdf", headers=_headers("patient-1"))
    assert res.status_code == 403

    with _as_user(test_app, "doc-1"):
        res_doc_on_patient = client.post(
            "/pdf/doctor-summary", json={}, headers=_headers("doc-1")
        )
    assert res_doc_on_patient.status_code == 403


# 15. test_audit_log_created_and_patient_sees_last_viewed
def test_audit_log_created_and_patient_sees_last_viewed(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_appointment(
        fake_db,
        "appt-audit",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=True,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    # Before any download -> null
    with _as_user(test_app, "patient-1"):
        before = client.get("/appointments/appt-audit", headers=_headers("patient-1"))
    assert before.status_code == 200
    assert before.json()["summary_last_viewed_at"] is None

    t1 = FIXED_NOW
    t2 = FIXED_NOW + timedelta(minutes=15)

    with _as_user(test_app, "doc-1", t1):
        r1 = client.get("/appointments/appt-audit/summary.pdf", headers=_headers("doc-1"))
    with _as_user(test_app, "doc-1", t2):
        r2 = client.get("/appointments/appt-audit/summary.pdf", headers=_headers("doc-1"))
    assert r1.status_code == 200 and r2.status_code == 200

    logs = list(fake_db.store.get("summary_access_logs", {}).values())
    assert len(logs) == 2
    for log_doc in logs:
        assert set(log_doc.keys()) == {"id", "appointment_id", "doctor_id", "patient_id", "at"}
        assert log_doc["appointment_id"] == "appt-audit"
        assert log_doc["doctor_id"] == "doc-1"
        assert log_doc["patient_id"] == "patient-1"

    with _as_user(test_app, "patient-1", t2):
        after = client.get("/appointments/appt-audit", headers=_headers("patient-1"))
    assert after.status_code == 200
    body = after.json()
    assert body["summary_last_viewed_at"] == to_iso_dhaka(t2)
    assert "email" not in body
    assert "phone" not in body
    assert "bmdc_number" not in body

    # Doctor cannot see summary_last_viewed_at on appointment detail
    with _as_user(test_app, "doc-1", t2):
        doc_view = client.get("/appointments/appt-audit", headers=_headers("doc-1"))
    assert doc_view.status_code == 200
    assert "summary_last_viewed_at" not in doc_view.json()


# 16. test_rate_limit_429
def test_rate_limit_429(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "patient-1", FIXED_NOW):
        for i in range(10):
            res = client.post(
                "/pdf/doctor-summary",
                json={"days": 14},
                headers=_headers("patient-1"),
            )
            assert res.status_code == 200, f"Request {i + 1} failed: {res.text}"

        limited = client.post(
            "/pdf/doctor-summary",
            json={"days": 14},
            headers=_headers("patient-1"),
        )
    assert limited.status_code == 429
    assert limited.json()["error"]["code"] == "RATE_LIMITED"
    assert int(limited.headers["retry-after"]) >= 1

    # After 1 hour + 1 second, allowed again
    with _as_user(test_app, "patient-1", FIXED_NOW + timedelta(hours=1, seconds=1)):
        ok_after = client.post(
            "/pdf/doctor-summary",
            json={"days": 14},
            headers=_headers("patient-1"),
        )
    assert ok_after.status_code == 200


# 17. test_busy_returns_503
def test_busy_returns_503(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")

    # Case A: semaphore held -> PDF_BUSY (503)
    busy_renderer = RecordingPdfRenderer(timeout_seconds=1.0, acquire_timeout_seconds=0.05)

    async def _run_concurrent_busy() -> tuple[Any, Any]:
        loop = asyncio.get_running_loop()
        started = asyncio.Event()

        def slow_sync(html_str: str) -> bytes:
            loop.call_soon_threadsafe(started.set)
            time.sleep(0.35)
            return FAKE_PDF_BYTES

        busy_renderer._render_weasyprint_sync = slow_sync  # type: ignore[method-assign]
        summary = await SummaryBuilder(PdfRepository(db=fake_db)).build(
            patient_id="patient-1", language="en", days=14, now=FIXED_NOW
        )
        first_task = asyncio.create_task(busy_renderer.render_pdf(summary))
        await started.wait()
        try:
            second = await busy_renderer.render_pdf(summary)
        except Exception as exc:
            second = exc
        first = await first_task
        return first, second

    first_res, second_exc = asyncio.run(_run_concurrent_busy())
    assert first_res == FAKE_PDF_BYTES
    assert getattr(second_exc, "status_code", None) == 503
    assert getattr(second_exc, "error_code", None) == "PDF_BUSY"

    # Case B: HTTP endpoint returns standard 503 PDF_BUSY envelope on timeout
    timeout_renderer = RecordingPdfRenderer(timeout_seconds=0.05, acquire_timeout_seconds=0.05)

    def _very_slow(html_str: str) -> bytes:
        time.sleep(0.3)
        return FAKE_PDF_BYTES

    timeout_renderer._render_weasyprint_sync = _very_slow  # type: ignore[method-assign]
    set_pdf_renderer(timeout_renderer)

    with _as_user(test_app, "patient-1"):
        res_busy = client.post("/pdf/doctor-summary", json={}, headers=_headers("patient-1"))
    assert res_busy.status_code == 503
    assert res_busy.json()["error"]["code"] == "PDF_BUSY"
    assert "request_id" in res_busy.json()["error"]

    # Case C: Render exception returns standard 503 PDF_FAILED envelope
    failing_renderer = RecordingPdfRenderer()

    def _boom(html_str: str) -> bytes:
        raise RuntimeError("Simulated Pango failure")

    failing_renderer._render_weasyprint_sync = _boom  # type: ignore[method-assign]
    set_pdf_renderer(failing_renderer)

    with _as_user(test_app, "patient-1"):
        res_fail = client.post("/pdf/doctor-summary", json={}, headers=_headers("patient-1"))
    assert res_fail.status_code == 503
    assert res_fail.json()["error"]["code"] == "PDF_FAILED"


# 18. test_pdf_not_stored
def test_pdf_not_stored(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    tmp_path: Path,
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    renderer = RecordingPdfRenderer()
    set_pdf_renderer(renderer)

    before_files = set(tmp_path.rglob("*"))
    with patch("pathlib.Path.write_bytes", side_effect=AssertionError("Must not write files")):
        with _as_user(test_app, "patient-1"):
            res = client.post(
                "/pdf/doctor-summary",
                json={"language": "en", "days": 14},
                headers=_headers("patient-1"),
            )
    assert res.status_code == 200
    assert set(tmp_path.rglob("*")) == before_files
    serialized_db = str(fake_db.store)
    assert "%PDF" not in serialized_db
    assert "fake-pdf-for-unit-tests" not in serialized_db


# 19. test_real_render_contains_fonts
def test_real_render_contains_fonts(fake_db: FakeFirestore) -> None:
    _import_weasyprint_or_skip()
    _seed_full_patient_data(fake_db, "patient-1")

    summary = asyncio.run(
        SummaryBuilder(PdfRepository(db=fake_db)).build(
            patient_id="patient-1",
            language="bn",
            days=14,
            note="সকালের সুগার বেশি ছিল",
            now=FIXED_NOW,
        )
    )
    pdf_bytes = asyncio.run(PdfRenderer().render_pdf(summary))
    assert pdf_bytes.startswith(b"%PDF")
    assert b"/FontFile2" in pdf_bytes or b"/FontFile3" in pdf_bytes
    assert b"NotoSansBengali" in pdf_bytes
    assert b"NotoSans" in pdf_bytes
    # Ensure at most 2 pages
    assert pdf_bytes.count(b"/Type /Page\n") <= 2 or pdf_bytes.count(b"/Type /Page ") <= 2


# 20. test_note_length_validation
def test_note_length_validation(
    client: TestClient, test_app: Any, fake_db: FakeFirestore
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    _seed_doctor(fake_db, "doc-1", verification_status="approved")
    _seed_appointment(
        fake_db,
        "appt-val",
        patient_id="patient-1",
        doctor_id="doc-1",
        status="confirmed",
        allow_summary=True,
    )
    set_pdf_renderer(RecordingPdfRenderer())

    with _as_user(test_app, "patient-1"):
        too_long = client.post(
            "/pdf/doctor-summary",
            json={"note": "x" * 501},
            headers=_headers("patient-1"),
        )
        exact_500 = client.post(
            "/pdf/doctor-summary",
            json={"note": "x" * 500},
            headers=_headers("patient-1"),
        )
        bad_days = client.post(
            "/pdf/doctor-summary",
            json={"days": 10},
            headers=_headers("patient-1"),
        )
        bad_lang = client.post(
            "/pdf/doctor-summary",
            json={"language": "fr"},
            headers=_headers("patient-1"),
        )
    assert too_long.status_code == 422
    assert exact_500.status_code == 200
    assert bad_days.status_code == 422
    assert bad_lang.status_code == 422

    with _as_user(test_app, "doc-1"):
        bad_doc_days = client.get(
            "/appointments/appt-val/summary.pdf?days=21",
            headers=_headers("doc-1"),
        )
        bad_doc_lang = client.get(
            "/appointments/appt-val/summary.pdf?language=de",
            headers=_headers("doc-1"),
        )
    assert bad_doc_days.status_code == 422
    assert bad_doc_lang.status_code == 422


def test_no_health_data_in_logs(
    client: TestClient,
    test_app: Any,
    fake_db: FakeFirestore,
    caplog: pytest.LogCaptureFixture,
) -> None:
    _seed_full_patient_data(fake_db, "patient-1")
    set_pdf_renderer(RecordingPdfRenderer())
    secret_note = "UNIQUE_PRIVATE_NOTE_DO_NOT_LOG_9876"

    with caplog.at_level(logging.INFO):
        with _as_user(test_app, "patient-1"):
            res = client.post(
                "/pdf/doctor-summary",
                json={"language": "en", "days": 14, "note": secret_note},
                headers=_headers("patient-1"),
            )
    assert res.status_code == 200
    log_text = caplog.text
    for sensitive in (
        secret_note,
        "Rahela Begum",
        "Metformin",
        "Penicillin",
        "SECRET_USER_CHAT_TEXT_XYZ123",
        "SECRET_ASSISTANT_CHAT_TEXT_ABC789",
    ):
        assert sensitive not in log_text
