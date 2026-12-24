from datetime import datetime, timedelta
import re
from typing import Any

from app.agents.safety_rules import convert_bangla_digits
from app.core.datetime_utils import DHAKA_TZ, now_dhaka, parse_datetime_dhaka
from app.core.errors import NotFoundError
from app.modules.appointment.schemas import compute_age_from_dob
from app.modules.pdf.repository import MAX_ALERTS_LIMIT, MAX_READINGS_LIMIT, PdfRepository
from app.modules.readings.service import compute_trend

MAX_TABLE_ROWS = 10
MAX_NOTE_LEN = 500
_SAFE_CODE_RE = re.compile(r"[^a-z0-9_]+")
_HHMM_RE = re.compile(r"^(\d{1,2}):(\d{2})$")

LABELS: dict[str, dict[str, str]] = {
    "en": {
        "title": "ShebaBondhu Health Summary",
        "subtitle": "Doctor Summary",
        "generated_at": "Generated",
        "period_prefix": "Last",
        "days_suffix": "days",
        "patient_section": "Patient Information",
        "name": "Name",
        "age": "Age",
        "years": "years",
        "gender": "Gender",
        "blood_group": "Blood Group",
        "height": "Height",
        "weight": "Weight",
        "allergies": "Allergies",
        "conditions": "Known Conditions",
        "medicines_section": "Current Active Medicines",
        "med_name": "Medicine",
        "med_dose": "Dose",
        "med_times": "Times",
        "med_instructions": "Instructions",
        "readings_section": "Readings",
        "sugar_title": "Blood Sugar",
        "bp_title": "Blood Pressure",
        "date_time": "Date & Time",
        "value": "Value",
        "context": "Context",
        "count": "Count",
        "min": "Min",
        "max": "Max",
        "average": "Average",
        "trend": "Trend",
        "systolic": "Systolic",
        "diastolic": "Diastolic",
        "adherence_section": "Medicine Adherence",
        "adherence_pct": "Adherence",
        "taken": "Taken",
        "missed": "Missed",
        "late": "Late",
        "alerts_section": "Recent Alerts",
        "severity": "Severity",
        "reason": "Reason",
        "note_section": "Patient Note",
        "no_data": "No data recorded",
        "footer": "Generated from information entered by the patient. It is not a medical record or a diagnosis.",
        "gender_male": "Male",
        "gender_female": "Female",
        "gender_other": "Other",
        "ctx_fasting": "Fasting",
        "ctx_after_meal": "After meal",
        "ctx_random": "Random",
        "dir_up": "Rising",
        "dir_down": "Falling",
        "dir_stable": "Stable",
        "sev_red": "Urgent",
        "sev_yellow": "Attention",
    },
    "bn": {
        "title": "সেবাবন্ধু স্বাস্থ্য সারাংশ",
        "subtitle": "ডাক্তারের জন্য সারাংশ",
        "generated_at": "তৈরির সময়",
        "period_prefix": "গত",
        "days_suffix": "দিন",
        "patient_section": "রোগীর তথ্য",
        "name": "নাম",
        "age": "বয়স",
        "years": "বছর",
        "gender": "লিঙ্গ",
        "blood_group": "রক্তের গ্রুপ",
        "height": "উচ্চতা",
        "weight": "ওজন",
        "allergies": "অ্যালার্জি",
        "conditions": "জানা রোগসমূহ",
        "medicines_section": "চলমান ওষুধ",
        "med_name": "ওষুধের নাম",
        "med_dose": "ডোজ",
        "med_times": "সময়",
        "med_instructions": "নির্দেশনা",
        "readings_section": "পরিমাপ",
        "sugar_title": "রক্তে শর্করা (সুগার)",
        "bp_title": "রক্তচাপ",
        "date_time": "তারিখ ও সময়",
        "value": "মান",
        "context": "কখন",
        "count": "সংখ্যা",
        "min": "সর্বনিম্ন",
        "max": "সর্বোচ্চ",
        "average": "গড়",
        "trend": "প্রবণতা",
        "systolic": "উপরের চাপ",
        "diastolic": "নিচের চাপ",
        "adherence_section": "ওষুধ গ্রহণের হার",
        "adherence_pct": "মোট হার",
        "taken": "নিয়েছেন",
        "missed": "মিস হয়েছে",
        "late": "দেরিতে",
        "alerts_section": "সাম্প্রতিক সতর্কতা",
        "severity": "মাত্রা",
        "reason": "কারণ",
        "note_section": "রোগীর নোট",
        "no_data": "কোনো তথ্য নথিভুক্ত নেই",
        "footer": "রোগীর দেওয়া তথ্য থেকে তৈরি। এটি কোনো মেডিকেল রেকর্ড বা রোগ নির্ণয় নয়।",
        "gender_male": "পুরুষ",
        "gender_female": "মহিলা",
        "gender_other": "অন্যান্য",
        "ctx_fasting": "খালি পেটে",
        "ctx_after_meal": "খাবারের পরে",
        "ctx_random": "যেকোনো সময়",
        "dir_up": "বাড়ছে",
        "dir_down": "কমছে",
        "dir_stable": "স্থিতিশীল",
        "sev_red": "জরুরি",
        "sev_yellow": "সতর্কতা",
    },
}

REASON_LABELS: dict[str, dict[str, str]] = {
    "chest_pain": {
        "en": "Chest pain or pressure",
        "bn": "বুকে ব্যথা বা চাপ",
    },
    "breathing_difficulty": {
        "en": "Difficulty breathing",
        "bn": "শ্বাসকষ্ট",
    },
    "stroke_signs": {
        "en": "Possible stroke signs",
        "bn": "স্ট্রোকের সম্ভাব্য লক্ষণ",
    },
    "loss_of_consciousness": {
        "en": "Loss of consciousness or fainting",
        "bn": "জ্ঞান হারানো বা অজ্ঞান হওয়া",
    },
    "seizure": {
        "en": "Seizure or convulsions",
        "bn": "খিঁচুনি",
    },
    "severe_bleeding": {
        "en": "Severe bleeding",
        "bn": "তীব্র রক্তপাত",
    },
    "blood_sugar_emergency": {
        "en": "Blood sugar warning with symptoms",
        "bn": "উপসর্গসহ রক্তে শর্করার সতর্কতা",
    },
    "sugar_critical": {
        "en": "Critically abnormal blood sugar",
        "bn": "অত্যধিক অস্বাভাবিক রক্তে শর্করা",
    },
    "sugar_ambiguous_unit": {
        "en": "Unclear high/low blood sugar value",
        "bn": "অস্পষ্ট রক্তে শর্করার মান",
    },
    "bp_crisis": {
        "en": "Very high blood pressure",
        "bn": "অত্যধিক উচ্চ রক্তচাপ",
    },
    "sugar_high_with_symptoms": {
        "en": "High blood sugar with symptoms",
        "bn": "উপসর্গসহ উচ্চ রক্তে শর্করা",
    },
    "saved_reading_with_symptoms": {
        "en": "Abnormal recent reading with symptoms",
        "bn": "উপসর্গসহ সাম্প্রতিক অস্বাভাবিক পরিমাপ",
    },
    "reading_emergency": {
        "en": "Critical health reading recorded",
        "bn": "জরুরি স্বাস্থ্য পরিমাপ নথিভুক্ত",
    },
    "emergency_alert": {
        "en": "Urgent triage alert",
        "bn": "জরুরি সতর্কতা",
    },
    "doctor_follow_up_advised": {
        "en": "Doctor follow-up advised",
        "bn": "ডাক্তারের পরামর্শ প্রয়োজন",
    },
    "persistent_fever": {
        "en": "Persistent fever",
        "bn": "দীর্ঘস্থায়ী জ্বর",
    },
    "high_fever": {
        "en": "High fever",
        "bn": "তীব্র জ্বর",
    },
    "mild_fever": {
        "en": "Fever",
        "bn": "জ্বর",
    },
    "dizziness": {
        "en": "Dizziness",
        "bn": "মাথা ঘোরা",
    },
    "high_bp": {
        "en": "Elevated blood pressure",
        "bn": "উচ্চ রক্তচাপ",
    },
    "high_sugar": {
        "en": "Elevated blood sugar",
        "bn": "উচ্চ রক্তে শর্করা",
    },
    "low_sugar": {
        "en": "Low blood sugar",
        "bn": "কম রক্তে শর্করা",
    },
    "headache": {
        "en": "Headache",
        "bn": "মাথাব্যথা",
    },
    "rule_fallback_invalid_tool_call": {
        "en": "Health alert recorded",
        "bn": "স্বাস্থ্য সতর্কতা নথিভুক্ত",
    },
}


def _to_dhaka(dt: datetime) -> datetime:
    if dt.tzinfo is None:
        return dt.replace(tzinfo=DHAKA_TZ)
    return dt.astimezone(DHAKA_TZ)


def _ascii_digits(text: str) -> str:
    return convert_bangla_digits(text)


def _format_number(value: Any, *, decimals: int = 1) -> str:
    """Format a numeric value with English digits, trimming trailing '.0'."""
    if value is None or isinstance(value, bool):
        return ""
    try:
        num = float(value)
    except (TypeError, ValueError):
        return _ascii_digits(str(value))
    if num.is_integer():
        return str(int(num))
    rounded = round(num, decimals)
    if rounded.is_integer():
        return str(int(rounded))
    return f"{rounded:.{decimals}f}".rstrip("0").rstrip(".")


def format_time_12h(value: str | datetime) -> str:
    """Format a time ('HH:MM') or datetime into 12-hour AM/PM using English digits."""
    if isinstance(value, datetime):
        dt = _to_dhaka(value)
        hour = dt.hour
        minute = dt.minute
    else:
        raw = _ascii_digits(str(value or "").strip())
        match = _HHMM_RE.match(raw)
        if match:
            hour = int(match.group(1))
            minute = int(match.group(2))
        else:
            parsed = parse_datetime_dhaka(raw)
            if parsed is None:
                return raw
            hour = parsed.hour
            minute = parsed.minute

    if not (0 <= hour <= 23 and 0 <= minute <= 59):
        return _ascii_digits(str(value))

    period = "AM" if hour < 12 else "PM"
    hour_12 = hour % 12 or 12
    return f"{hour_12}:{minute:02d} {period}"


def format_date_en(dt: datetime) -> str:
    """Format date as YYYY-MM-DD in Asia/Dhaka with English digits."""
    return _to_dhaka(dt).strftime("%Y-%m-%d")


def format_datetime_dhaka(dt: datetime) -> str:
    """Format datetime as 'YYYY-MM-DD, h:mm AM/PM' in Asia/Dhaka with English digits."""
    local = _to_dhaka(dt)
    return f"{local.strftime('%Y-%m-%d')}, {format_time_12h(local)}"


def _clean_string_list(raw: Any) -> list[str]:
    if not isinstance(raw, list):
        return []
    out: list[str] = []
    for item in raw:
        if isinstance(item, str):
            cleaned = _ascii_digits(item.strip())
            if cleaned:
                out.append(cleaned)
    return out


def _reason_label(reason_code: str, severity: str, language: str) -> str:
    """Map a stored snake_case reason_code to a plain label (never raw chat text)."""
    clean_code = _SAFE_CODE_RE.sub("_", str(reason_code or "").strip().lower()).strip("_")
    if not clean_code or "self_harm" in clean_code or "suicid" in clean_code:
        return ""
    entry = REASON_LABELS.get(clean_code)
    if entry:
        return entry[language]
    if language == "bn":
        return "জরুরি সতর্কতা" if severity == "red" else "ডাক্তারের পরামর্শ প্রয়োজন"
    label = clean_code.replace("_", " ").strip().capitalize()
    return label[:60] if len(label) > 60 else label


def _format_sugar_reading_value(reading: dict[str, Any]) -> str:
    val = reading.get("value")
    unit = str(reading.get("unit") or "").strip()
    if val is None or isinstance(val, bool):
        return ""
    num_str = _format_number(val, decimals=1)
    return f"{num_str} {unit}".strip()


def _format_bp_reading_value(reading: dict[str, Any]) -> str:
    sys_val = reading.get("systolic")
    dia_val = reading.get("diastolic")
    if sys_val is None or dia_val is None:
        return ""
    return f"{_format_number(sys_val, decimals=0)}/{_format_number(dia_val, decimals=0)} mmHg"


class SummaryBuilder:
    """
    Collects minimal, allowlisted patient health data for the doctor summary PDF.
    Never imports WeasyPrint, never copies chat message text, never includes
    self_harm events, and never includes guardian info, email, or phone numbers.
    """

    def __init__(self, repo: PdfRepository) -> None:
        self.repo = repo

    async def build(
        self,
        *,
        patient_id: str,
        language: str = "en",
        days: int = 14,
        note: str | None = None,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        lang = "bn" if str(language or "").strip().lower() == "bn" else "en"
        labels = LABELS[lang]
        no_data = labels["no_data"]

        now_dt = _to_dhaka(now) if now is not None else now_dhaka()
        today_date = now_dt.date()
        cutoff_dt = now_dt - timedelta(days=days)
        cutoff_iso = cutoff_dt.isoformat()

        patient_doc = await self.repo.get_user(patient_id)
        if not patient_doc:
            raise NotFoundError(
                message="Patient profile not found",
                error_code="NOT_FOUND",
            )

        # 1. Patient block (explicit allowlist ONLY — no email, phone, emergency_contact, UID, DOB)
        raw_name = patient_doc.get("name")
        name_display = (
            _ascii_digits(raw_name.strip())
            if isinstance(raw_name, str) and raw_name.strip()
            else no_data
        )
        age = compute_age_from_dob(patient_doc.get("date_of_birth"), today_date)
        age_display = f"{age} {labels['years']}" if age is not None else no_data

        raw_gender = str(patient_doc.get("gender") or "").strip().lower()
        gender_key = f"gender_{raw_gender}"
        gender_display = labels.get(gender_key, no_data)

        raw_blood = patient_doc.get("blood_group")
        blood_display = (
            _ascii_digits(raw_blood.strip())
            if isinstance(raw_blood, str) and raw_blood.strip()
            else no_data
        )

        height_cm = patient_doc.get("height_cm")
        height_display = (
            f"{_format_number(height_cm)} cm"
            if height_cm is not None and not isinstance(height_cm, bool)
            else no_data
        )

        weight_kg = patient_doc.get("weight_kg")
        weight_display = (
            f"{_format_number(weight_kg)} kg"
            if weight_kg is not None and not isinstance(weight_kg, bool)
            else no_data
        )

        patient_block: dict[str, Any] = {
            "name": name_display,
            "age": age,
            "age_display": age_display,
            "gender": raw_gender or None,
            "gender_display": gender_display,
            "blood_group": blood_display,
            "height_cm": height_cm if not isinstance(height_cm, bool) else None,
            "height_display": height_display,
            "weight_kg": weight_kg if not isinstance(weight_kg, bool) else None,
            "weight_display": weight_display,
        }

        # 2. Allergies and conditions
        allergies = _clean_string_list(patient_doc.get("allergies"))
        conditions = _clean_string_list(patient_doc.get("conditions"))

        # 3. Current active medicines
        raw_meds = await self.repo.list_active_medicines(patient_id)
        medicines: list[dict[str, Any]] = []
        for med in raw_meds:
            med_name = _ascii_digits(str(med.get("name") or "").strip())
            if not med_name:
                continue
            dose_text = _ascii_digits(str(med.get("dose") or "").strip()) or no_data
            raw_times = med.get("times") if isinstance(med.get("times"), list) else []
            formatted_times = [
                format_time_12h(str(t)) for t in raw_times if str(t or "").strip()
            ]
            instructions = _ascii_digits(str(med.get("instructions") or "").strip())
            medicines.append(
                {
                    "name": med_name,
                    "dose": dose_text,
                    "times": formatted_times,
                    "times_display": ", ".join(formatted_times) if formatted_times else no_data,
                    "instructions": instructions if instructions else no_data,
                }
            )
        medicines.sort(key=lambda m: m["name"].lower())

        # 4. Readings in period (limit 60, newest first) + trend from readings module
        raw_readings = await self.repo.list_readings_in_period(
            patient_id, cutoff_iso=cutoff_iso, limit=MAX_READINGS_LIMIT
        )
        epoch_min = datetime.min.replace(tzinfo=DHAKA_TZ)
        sugar_raw: list[dict[str, Any]] = []
        bp_raw: list[dict[str, Any]] = []

        for reading in raw_readings:
            measured_dt = parse_datetime_dhaka(reading.get("measured_at"))
            if measured_dt is None or measured_dt < cutoff_dt:
                continue
            r_type = str(reading.get("type") or "").strip().lower()
            if r_type == "sugar":
                sugar_raw.append(reading)
            elif r_type == "bp":
                bp_raw.append(reading)

        sugar_raw.sort(
            key=lambda r: parse_datetime_dhaka(r.get("measured_at")) or epoch_min,
            reverse=True,
        )
        bp_raw.sort(
            key=lambda r: parse_datetime_dhaka(r.get("measured_at")) or epoch_min,
            reverse=True,
        )

        sugar_trend = compute_trend(sugar_raw, "sugar")
        bp_trend = compute_trend(bp_raw, "bp")

        sugar_rows: list[dict[str, str]] = []
        for r in sugar_raw[:MAX_TABLE_ROWS]:
            measured_dt = parse_datetime_dhaka(r.get("measured_at"))
            ctx_raw = str(r.get("context") or "").strip().lower()
            ctx_label = labels.get(f"ctx_{ctx_raw}", "-") if ctx_raw else "-"
            sugar_rows.append(
                {
                    "date_time": format_datetime_dhaka(measured_dt) if measured_dt else no_data,
                    "value": _format_sugar_reading_value(r) or no_data,
                    "context": ctx_label,
                }
            )

        sugar_stats: dict[str, Any] | None = None
        if sugar_trend and sugar_trend["count"] > 0:
            unit = str(sugar_trend.get("unit") or "")
            direction = str(sugar_trend.get("direction") or "stable")
            sugar_stats = {
                "count": sugar_trend["count"],
                "unit": unit,
                "min": sugar_trend["min"],
                "max": sugar_trend["max"],
                "average": sugar_trend["average"],
                "min_display": f"{_format_number(sugar_trend['min'])} {unit}".strip(),
                "max_display": f"{_format_number(sugar_trend['max'])} {unit}".strip(),
                "average_display": f"{_format_number(sugar_trend['average'])} {unit}".strip(),
                "direction": direction,
                "direction_display": labels.get(f"dir_{direction}", direction),
            }

        bp_rows: list[dict[str, str]] = []
        for r in bp_raw[:MAX_TABLE_ROWS]:
            measured_dt = parse_datetime_dhaka(r.get("measured_at"))
            bp_rows.append(
                {
                    "date_time": format_datetime_dhaka(measured_dt) if measured_dt else no_data,
                    "value": _format_bp_reading_value(r) or no_data,
                }
            )

        bp_stats: dict[str, Any] | None = None
        if bp_trend and bp_trend["count"] > 0:
            direction = str(bp_trend.get("direction") or "stable")
            dia = bp_trend.get("diastolic") or {}
            bp_stats = {
                "count": bp_trend["count"],
                "unit": "mmHg",
                "min": bp_trend["min"],
                "max": bp_trend["max"],
                "average": bp_trend["average"],
                "diastolic": dia,
                "min_display": f"{_format_number(bp_trend['min'])}/{_format_number(dia.get('min'))} mmHg",
                "max_display": f"{_format_number(bp_trend['max'])}/{_format_number(dia.get('max'))} mmHg",
                "average_display": (
                    f"{_format_number(bp_trend['average'])}/{_format_number(dia.get('average'))} mmHg"
                ),
                "direction": direction,
                "direction_display": labels.get(f"dir_{direction}", direction),
            }

        # 5. Medicine adherence from daily_summaries (no dose_logs scanned)
        date_strs = [
            (today_date - timedelta(days=i)).strftime("%Y-%m-%d")
            for i in range(days)
        ]
        summaries = await self.repo.list_daily_summaries(patient_id, date_strs)

        taken_total = 0
        missed_total = 0
        late_total = 0
        due_total = 0
        for s in summaries:
            t_count = int(s.get("taken_doses") or 0)
            m_count = int(s.get("missed_doses") or 0)
            l_count = int(s.get("late_count") or 0)
            d_count = max(int(s.get("due_doses") or 0), t_count + m_count)
            taken_total += t_count
            missed_total += m_count
            late_total += l_count
            due_total += d_count

        has_adherence_data = bool(
            due_total > 0 or taken_total > 0 or missed_total > 0 or late_total > 0
        )
        adherence_pct: int | None = None
        if due_total > 0:
            adherence_pct = min(100, max(0, round((taken_total / due_total) * 100)))

        adherence_block: dict[str, Any] = {
            "has_data": has_adherence_data,
            "percent": adherence_pct,
            "percent_display": f"{adherence_pct}%" if adherence_pct is not None else no_data,
            "taken": taken_total,
            "missed": missed_total,
            "late": late_total,
            "due": due_total,
        }

        # 6. Recent alerts (limit 10; date, severity, plain reason label ONLY)
        raw_alerts = await self.repo.list_recent_triage_alerts(
            patient_id, cutoff_dt=cutoff_dt, limit=MAX_ALERTS_LIMIT
        )
        alerts: list[dict[str, str]] = []
        for entry in raw_alerts:
            severity = str(entry.get("severity") or "").strip().lower()
            if severity not in ("red", "yellow"):
                continue
            reason_code = str(entry.get("reason_code") or "").strip()
            if "self_harm" in reason_code.lower():
                continue
            reason_label = _reason_label(reason_code, severity, lang)
            if not reason_label:
                continue
            at_dt = parse_datetime_dhaka(entry.get("at"))
            alerts.append(
                {
                    "date_display": format_datetime_dhaka(at_dt) if at_dt else no_data,
                    "severity": severity,
                    "severity_label": labels.get(f"sev_{severity}", severity),
                    "reason_label": reason_label,
                }
            )

        # 7. Optional patient note
        cleaned_note: str | None = None
        if isinstance(note, str):
            stripped = _ascii_digits(note.strip())
            if stripped:
                cleaned_note = stripped[:MAX_NOTE_LEN]

        return {
            "language": lang,
            "labels": labels,
            "no_data_text": no_data,
            "generated_date_iso": format_date_en(now_dt),
            "generated_at_display": f"{format_datetime_dhaka(now_dt)} (Asia/Dhaka)",
            "period_days": days,
            "period_display": f"{labels['period_prefix']} {days} {labels['days_suffix']}",
            "patient": patient_block,
            "allergies": allergies,
            "conditions": conditions,
            "medicines": medicines,
            "readings": {
                "sugar": {
                    "rows": sugar_rows,
                    "stats": sugar_stats,
                },
                "bp": {
                    "rows": bp_rows,
                    "stats": bp_stats,
                },
            },
            "adherence": adherence_block,
            "alerts": alerts,
            "note": cleaned_note,
            "footer": labels["footer"],
        }
