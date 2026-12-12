from datetime import date, datetime, timedelta
import re
from typing import Any

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.agents.medicine_reads import (
    format_time_12h,
    is_english,
    localize_digits,
    parse_time_input,
)
from app.agents.registry import (
    CardField,
    ConfirmationCard,
    PrepareWriteResult,
    ToolRegistry,
    ToolResult,
)
from app.agents.runtime import get_execution_identity
from app.agents.safety_rules import convert_bangla_digits
from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    validate_date_format,
)
from app.core.errors import NotRegisteredError
from app.core.security import User
from app.modules.appointment.schemas import (
    AppointmentCreateRequest,
    MAX_REASON_LENGTH,
    PREFERRED_TIME_WINDOWS,
    VALID_FILTER_STATUSES,
)
from app.modules.appointment.service import MAX_ADVANCE_DAYS, get_appointment_service
from app.modules.chat.service import get_chat_service
from app.modules.profile.service import ProfileService

_ORDINAL_PATTERNS: list[tuple[int, re.Pattern[str]]] = [
    (0, re.compile(r"\b(?:1|1st|first|one)\b|প্রথম|১ম|১", re.IGNORECASE)),
    (1, re.compile(r"\b(?:2|2nd|second|two)\b|দ্বিতীয়|দ্বিতীয়|২য়|২", re.IGNORECASE)),
    (2, re.compile(r"\b(?:3|3rd|third|three)\b|তৃতীয়|তৃতীয়|৩য়|৩", re.IGNORECASE)),
    (3, re.compile(r"\b(?:4|4th|fourth|four)\b|চতুর্থ|৪র্থ|৪", re.IGNORECASE)),
    (4, re.compile(r"\b(?:5|5th|fifth|five)\b|পঞ্চম|৫ম|৫", re.IGNORECASE)),
]

_LAST_ORDINAL_RE = re.compile(r"\b(?:last)\b|শেষ|শেষের", re.IGNORECASE)
_DOCTOR_PREFIX_RE = re.compile(r"^(?:dr\.?|doctor|ডা\.?|ডাক্তার)\s+", re.IGNORECASE)
_WEEKDAYS_MAP: dict[str, int] = {
    "monday": 0,
    "mon": 0,
    "সোমবার": 0,
    "tuesday": 1,
    "tue": 1,
    "tues": 1,
    "মঙ্গলবার": 1,
    "wednesday": 2,
    "wed": 2,
    "বুধবার": 2,
    "thursday": 3,
    "thu": 3,
    "thur": 3,
    "thurs": 3,
    "বৃহস্পতিবার": 3,
    "friday": 4,
    "fri": 4,
    "শুক্রবার": 4,
    "saturday": 5,
    "sat": 5,
    "শনিবার": 5,
    "sunday": 6,
    "sun": 6,
    "রবিবার": 6,
}

_TIME_WINDOW_ALIASES: dict[str, str] = {
    "morning": "morning",
    "in the morning": "morning",
    "সকাল": "morning",
    "সকালে": "morning",
    "সকালবেলা": "morning",
    "ভোর": "morning",
    "ভোরে": "morning",
    "sokal": "morning",
    "sokale": "morning",
    "shokal": "morning",
    "shokale": "morning",
    "afternoon": "afternoon",
    "in the afternoon": "afternoon",
    "noon": "afternoon",
    "দুপুর": "afternoon",
    "দুপুরে": "afternoon",
    "বিকাল": "afternoon",
    "বিকালে": "afternoon",
    "বিকেল": "afternoon",
    "বিকেলে": "afternoon",
    "dupur": "afternoon",
    "dupure": "afternoon",
    "bikal": "afternoon",
    "bikale": "afternoon",
    "bikel": "afternoon",
    "bikele": "afternoon",
    "evening": "evening",
    "in the evening": "evening",
    "night": "evening",
    "at night": "evening",
    "সন্ধ্যা": "evening",
    "সন্ধ্যায়": "evening",
    "সন্ধ্যায়": "evening",
    "সন্ধে": "evening",
    "রাত": "evening",
    "রাতে": "evening",
    "sondha": "evening",
    "shondha": "evening",
    "rat": "evening",
    "rate": "evening",
    "raat": "evening",
}


def _normalize_now_dt(now: Any | None) -> datetime:
    if isinstance(now, datetime):
        if now.tzinfo is None:
            return now.replace(tzinfo=DHAKA_TZ)
        return now.astimezone(DHAKA_TZ)
    if isinstance(now, str):
        parsed = parse_datetime_dhaka(now)
        if parsed is not None:
            return parsed
    return now_dhaka()


def _normalize_doctor_name(raw: str) -> str:
    cleaned = re.sub(r"\s+", " ", (raw or "").strip().lower())
    cleaned = _DOCTOR_PREFIX_RE.sub("", cleaned).strip()
    return re.sub(r"[.\-]+", " ", cleaned).strip()


def _resolve_doctor_from_session(
    doctor_ref: str,
    session_doctors: list[dict[str, Any]],
) -> tuple[str, dict[str, Any] | list[dict[str, Any]] | None]:
    """
    Resolve a doctor ONLY from the ordered results of the last search_doctors call
    in the current session. Supports exact ID, ordinal ('the first doctor', '1st', 'প্রথম'),
    and unambiguous name matching.
    """
    ref_clean = (doctor_ref or "").strip()
    if not ref_clean or not session_doctors:
        return "not_found", None

    # 1. Exact ID match within the session's last search results
    for doc in session_doctors:
        if str(doc.get("id") or "") == ref_clean:
            return "matched", doc

    # 2. Ordinal match ("the first doctor", "2nd", "প্রথম ডাক্তার", "last")
    if _LAST_ORDINAL_RE.search(ref_clean):
        return "matched", session_doctors[-1]

    ref_ascii = convert_bangla_digits(ref_clean)
    for idx, pattern in _ORDINAL_PATTERNS:
        if pattern.search(ref_ascii):
            if idx < len(session_doctors):
                return "matched", session_doctors[idx]
            return "not_found", None

    # 3. Name match against session_doctors only
    norm_ref = _normalize_doctor_name(ref_clean)
    if not norm_ref:
        return "not_found", None

    exact_matches = [
        doc
        for doc in session_doctors
        if _normalize_doctor_name(str(doc.get("name") or "")) == norm_ref
    ]
    if len(exact_matches) == 1:
        return "matched", exact_matches[0]
    if len(exact_matches) > 1:
        return "ambiguous", exact_matches

    partial_matches: list[dict[str, Any]] = []
    ref_tokens = [tok for tok in norm_ref.split() if len(tok) >= 2]
    for doc in session_doctors:
        doc_norm = _normalize_doctor_name(str(doc.get("name") or ""))
        if not doc_norm:
            continue
        if norm_ref in doc_norm or (
            ref_tokens and all(tok in doc_norm.split() or tok in doc_norm for tok in ref_tokens)
        ):
            partial_matches.append(doc)

    if len(partial_matches) == 1:
        return "matched", partial_matches[0]
    if len(partial_matches) > 1:
        return "ambiguous", partial_matches

    return "not_found", None


def _parse_preferred_date_input(
    raw_date: str | None,
    today_dhaka: date,
) -> tuple[str | None, str | None]:
    """
    Parse YYYY-MM-DD or relative date phrases ('tomorrow', 'কাল', 'next Sunday')
    relative to today_dhaka, and enforce today <= date <= today + 60 days.
    """
    if not raw_date or not isinstance(raw_date, str) or not raw_date.strip():
        return None, "missing"

    cleaned = convert_bangla_digits(raw_date).strip()
    low = re.sub(r"\s+", " ", cleaned.lower())

    target: date | None = None
    if validate_date_format(cleaned):
        try:
            target = date.fromisoformat(cleaned)
        except ValueError:
            return None, "invalid"
    elif low in {"today", "আজ", "আজকে", "aaj", "aj", "ajke"}:
        target = today_dhaka
    elif low in {"tomorrow", "কাল", "আগামীকাল", "kal", "kal ke", "kalk", "agamikal"}:
        target = today_dhaka + timedelta(days=1)
    elif low in {"day after tomorrow", "পরশু", "আগামী পরশু", "porshu"}:
        target = today_dhaka + timedelta(days=2)
    elif low in {"yesterday", "গতকাল", "gotokal"}:
        target = today_dhaka - timedelta(days=1)
    else:
        for kw, weekday_idx in _WEEKDAYS_MAP.items():
            if low == kw or low in {
                f"next {kw}",
                f"this {kw}",
                f"coming {kw}",
                f"আগামী {kw}",
            }:
                days_ahead = (weekday_idx - today_dhaka.weekday()) % 7
                if low.startswith(("next ", "coming ", "আগামী ")) and days_ahead == 0:
                    days_ahead = 7
                elif days_ahead == 0 and low == kw:
                    days_ahead = 7
                target = today_dhaka + timedelta(days=days_ahead)
                break

    if target is None:
        return None, "invalid"
    if target < today_dhaka:
        return None, "past"
    if target > today_dhaka + timedelta(days=MAX_ADVANCE_DAYS):
        return None, "too_far"
    return target.isoformat(), None


def _normalize_preferred_time_input(raw_time: str | None) -> tuple[str | None, bool]:
    """
    Normalize time preference into 'morning', 'afternoon', 'evening', or 'HH:MM'.
    Returns (normalized_value, is_valid).
    """
    if raw_time is None:
        return None, True
    cleaned = convert_bangla_digits(str(raw_time)).strip()
    if not cleaned:
        return None, True
    low = re.sub(r"\s+", " ", cleaned.lower())
    if low in PREFERRED_TIME_WINDOWS:
        return low, True
    if low in _TIME_WINDOW_ALIASES:
        return _TIME_WINDOW_ALIASES[low], True

    hhmm, is_suggested = parse_time_input(cleaned)
    if hhmm is not None and not is_suggested:
        return hhmm, True
    return None, False


def _format_preferred_time_display(val: str | None, language: str | None) -> str:
    en = is_english(language)
    if not val:
        return "Not specified" if en else "উল্লেখ করা হয়নি"
    low = val.strip().lower()
    window_labels = {
        "morning": ("Morning", "সকাল"),
        "afternoon": ("Afternoon", "বিকাল"),
        "evening": ("Evening", "সন্ধ্যা"),
    }
    if low in window_labels:
        return window_labels[low][0] if en else window_labels[low][1]
    return format_time_12h(val, language=language)


class RequestAppointmentArgs(BaseModel):
    """Arguments for staging an appointment request (allow_summary is always false)."""

    doctor_ref: str | None = Field(
        default=None,
        description=(
            "Doctor reference from the last search_doctors results in this session "
            "(doctor name, ordinal such as 'first' / '1', or doctor id from the search results)."
        ),
    )
    preferred_date: str | None = Field(
        default=None,
        description="Preferred appointment date in YYYY-MM-DD format (today to 60 days ahead).",
    )
    preferred_time: str | None = Field(
        default=None,
        description="Optional time preference: 'morning', 'afternoon', 'evening', or 'HH:MM'.",
    )
    reason: str | None = Field(
        default=None,
        description="Reason for the appointment (max 300 characters).",
    )

    # Server-only resolved fields (hidden from LLM JSON schema).
    resolved_doctor_id: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_doctor_name: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_specialty_name: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )

    model_config = ConfigDict(extra="ignore")

    @model_validator(mode="before")
    @classmethod
    def _accept_field_aliases(cls, data: Any) -> Any:
        if not isinstance(data, dict):
            return data
        copied = dict(data)
        if "doctor_ref" not in copied:
            for alias in ("doctor", "doctor_name", "doctor_id"):
                if alias in copied and copied[alias] is not None:
                    copied["doctor_ref"] = copied[alias]
                    break
        if "preferred_date" not in copied and "date" in copied:
            copied["preferred_date"] = copied["date"]
        if "preferred_time" not in copied:
            for alias in ("time_preference", "time"):
                if alias in copied and copied[alias] is not None:
                    copied["preferred_time"] = copied[alias]
                    break
        return copied

    @field_validator("doctor_ref", "preferred_date", "preferred_time", "reason", mode="before")
    @classmethod
    def _clean_optional_str(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        return cleaned or None


def _summarise_request_appointment(
    args: RequestAppointmentArgs,
    language: str,
) -> ConfirmationCard:
    en = is_english(language)
    not_spec = "Not specified" if en else "উল্লেখ করা হয়নি"
    doctor_val = (args.resolved_doctor_name or args.doctor_ref or "").strip() or not_spec
    specialty_val = (args.resolved_specialty_name or "").strip() or not_spec
    date_val = localize_digits(args.preferred_date or "", language) or not_spec
    time_val = _format_preferred_time_display(args.preferred_time, language)
    reason_val = (args.reason or "").strip() or not_spec
    summary_line = (
        "Health summary sharing: Off"
        if en
        else "স্বাস্থ্য সারসংক্ষেপ শেয়ার: বন্ধ"
    )

    if en:
        fields = [
            CardField(label="Doctor", value=doctor_val),
            CardField(label="Specialty", value=specialty_val),
            CardField(label="Date", value=date_val),
            CardField(label="Time preference", value=time_val),
            CardField(label="Reason", value=reason_val),
            CardField(label="Health summary sharing", value="Off"),
        ]
    else:
        fields = [
            CardField(label="ডাক্তার", value=doctor_val),
            CardField(label="বিশেষজ্ঞ", value=specialty_val),
            CardField(label="তারিখ", value=date_val),
            CardField(label="পছন্দের সময়", value=time_val),
            CardField(label="কারণ", value=reason_val),
            CardField(label="স্বাস্থ্য সারসংক্ষেপ শেয়ার", value="বন্ধ"),
        ]

    return ConfirmationCard(
        title="Request Appointment" if en else "অ্যাপয়েন্টমেন্ট অনুরোধ",
        fields=fields,
        warnings=[summary_line],
    )


def _format_candidate_names(candidates: list[dict[str, Any]]) -> str:
    return ", ".join(
        str(c.get("name") or "") for c in candidates if str(c.get("name") or "").strip()
    )


async def _prepare_request_appointment(
    *,
    user_id: str | None,
    args: RequestAppointmentArgs,
    language: str = "bn",
    now: Any = None,
) -> PrepareWriteResult:
    en = is_english(language)
    now_dt = _normalize_now_dt(now)
    today_dhaka = now_dt.date()

    session_id = get_execution_identity().session_id
    session_doctors = await get_chat_service().get_session_last_doctor_results(
        user_id, session_id
    )

    if not session_doctors:
        q = (
            "Please search for a doctor first so I know which doctor you want to book."
            if en
            else "কোন ডাক্তারের সাথে অ্যাপয়েন্টমেন্ট নিতে চান তা বুঝতে অনুগ্রহ করে আগে ডাক্তার খুঁজে নিন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="no_search_results")

    if not args.doctor_ref:
        names = _format_candidate_names(session_doctors)
        q = (
            f"Which doctor from your search results would you like to book ({names})?"
            if en
            else f"আপনার খোঁজা ডাক্তারদের মধ্য থেকে কাকে দেখাতে চান ({names})?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="missing_doctor")

    status, matched_or_list = _resolve_doctor_from_session(args.doctor_ref, session_doctors)
    if status == "ambiguous" and isinstance(matched_or_list, list):
        names = _format_candidate_names(matched_or_list)
        q = (
            f"Multiple doctors matched that name ({names}). Which one would you like to book?"
            if en
            else f"এই নামে একাধিক ডাক্তার পাওয়া গেছে ({names})। আপনি ঠিক কার সাথে অ্যাপয়েন্টমেন্ট নিতে চান?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="ambiguous_doctor")

    if status != "matched" or not isinstance(matched_or_list, dict):
        names = _format_candidate_names(session_doctors)
        q = (
            f"I could not match that doctor from your recent search results ({names}). Which one would you like?"
            if en
            else f"আপনার সাম্প্রতিক খোঁজা ডাক্তারদের তালিকায় ({names}) এই নামটি মেলেনি। কাকে বেছে নিতে চান?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="unknown_doctor")

    resolved_date, date_err = _parse_preferred_date_input(args.preferred_date, today_dhaka)
    if date_err is not None or resolved_date is None:
        if date_err == "past":
            q = (
                "That date is in the past. Which upcoming date would you like for the appointment?"
                if en
                else "এই তারিখটি পার হয়ে গেছে। আপনি সামনের কোন তারিখে অ্যাপয়েন্টমেন্ট নিতে চান?"
            )
        elif date_err == "too_far":
            q = (
                "Appointments can be requested up to 60 days ahead. Which date within the next 60 days would you like?"
                if en
                else "সর্বোচ্চ ৬০ দিন সামনের তারিখের জন্য অ্যাপয়েন্টমেন্ট নেওয়া যায়। অনুগ্রহ করে ৬০ দিনের ভেতরের একটি তারিখ বলুন।"
            )
        else:
            q = (
                "Which date would you like for the appointment?"
                if en
                else "আপনি কোন তারিখে অ্যাপয়েন্টমেন্ট নিতে চান?"
            )
        return PrepareWriteResult(clarifying_question=q, reason_code="missing_or_invalid_date")

    norm_time, time_ok = _normalize_preferred_time_input(args.preferred_time)
    if not time_ok:
        q = (
            "Would you prefer morning, afternoon, evening, or a specific time (like 10:00 AM)?"
            if en
            else "আপনি কি সকাল, বিকাল, সন্ধ্যা নাকি নির্দিষ্ট কোনো সময় (যেমন সকাল ১০:০০) পছন্দ করেন?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="invalid_time_preference")

    if not args.reason:
        q = (
            "What is the brief reason for this appointment?"
            if en
            else "এই অ্যাপয়েন্টমেন্টের কারণটি সংক্ষেপে কী লিখব?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="missing_reason")

    if len(args.reason) > MAX_REASON_LENGTH:
        q = (
            f"Could you shorten the appointment reason to under {MAX_REASON_LENGTH} characters?"
            if en
            else f"অনুগ্রহ করে অ্যাপয়েন্টমেন্টের কারণটি {localize_digits(str(MAX_REASON_LENGTH), 'bn')} অক্ষরের মধ্যে সংক্ষেপে বলুন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="reason_too_long")

    resolved_args = RequestAppointmentArgs(
        doctor_ref=args.doctor_ref,
        preferred_date=resolved_date,
        preferred_time=norm_time,
        reason=args.reason,
        resolved_doctor_id=str(matched_or_list.get("id") or ""),
        resolved_doctor_name=str(matched_or_list.get("name") or ""),
        resolved_specialty_name=(
            str(matched_or_list.get("specialty"))
            if matched_or_list.get("specialty")
            else None
        ),
    )
    return PrepareWriteResult(
        args=resolved_args,
        card=_summarise_request_appointment(resolved_args, language),
    )


async def _load_patient_user(user_id: str, language: str) -> User:
    try:
        profile = await ProfileService().get_profile(user_id)
        if isinstance(profile, dict):
            return User(**profile)
    except NotRegisteredError:
        pass
    except Exception:
        pass
    return User(uid=user_id, role="patient", name="Patient", language=language)


class ListAppointmentsArgs(BaseModel):
    """Arguments for the read-only list_appointments agent tool."""

    status: str | None = Field(
        default=None,
        description="Optional status filter: requested, confirmed, completed, cancelled, rejected, or expired.",
    )
    limit: int = Field(
        default=10,
        ge=1,
        le=20,
        description="Maximum number of appointments to show (1 to 20).",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("status", mode="before")
    @classmethod
    def _clean_status(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip().lower()
        return cleaned or None


def _status_label(status: str, language: str | None) -> str:
    en = is_english(language)
    labels_en = {
        "requested": "Requested",
        "confirmed": "Confirmed",
        "completed": "Completed",
        "cancelled": "Cancelled",
        "rejected": "Declined",
        "expired": "Expired",
    }
    labels_bn = {
        "requested": "অনুরোধকৃত",
        "confirmed": "নিশ্চিত",
        "completed": "সম্পন্ন",
        "cancelled": "বাতিল",
        "rejected": "প্রত্যাখ্যাত",
        "expired": "মেয়াদোত্তীর্ণ",
    }
    table = labels_en if en else labels_bn
    return table.get(status, status)


def _format_appointments_list(
    appointments: list[dict[str, Any]],
    language: str | None,
) -> str:
    en = is_english(language)
    if not appointments:
        return (
            "You do not have any appointments yet."
            if en
            else "আপনার এখনো কোনো অ্যাপয়েন্টমেন্ট নেই।"
        )

    upcoming: list[dict[str, Any]] = []
    recent: list[dict[str, Any]] = []
    for appt in appointments:
        st = str(appt.get("status") or "")
        if st in ("requested", "confirmed"):
            upcoming.append(appt)
        else:
            recent.append(appt)

    def _format_line(appt: dict[str, Any]) -> str:
        doc_name = str(appt.get("doctor_name") or ("Doctor" if en else "ডাক্তার"))
        pref_date = localize_digits(str(appt.get("preferred_date") or ""), language)
        time_part = _format_preferred_time_display(appt.get("preferred_time"), language)
        st_lbl = _status_label(str(appt.get("status") or ""), language)
        return f"{doc_name} - {pref_date} ({time_part}) [{st_lbl}]"

    sections: list[str] = []
    if upcoming:
        header = "Upcoming appointments:" if en else "আসন্ন অ্যাপয়েন্টমেন্ট:"
        sections.append(header + "\n" + "\n".join(_format_line(a) for a in upcoming))
    if recent:
        header = "Recent appointments:" if en else "সাম্প্রতিক অ্যাপয়েন্টমেন্ট:"
        sections.append(header + "\n" + "\n".join(_format_line(a) for a in recent))
    return "\n\n".join(sections)


def register_appointment_tools(registry: ToolRegistry) -> None:
    """Register request_appointment (write) and list_appointments (read) tools."""

    @registry.tool(
        name="request_appointment",
        description=(
            "Request an appointment with a doctor from the last search_doctors results in this session. "
            "Requires a doctor reference (name, ordinal like 'first', or id from search results), "
            "a date (YYYY-MM-DD), optional time preference ('morning', 'afternoon', 'evening', or 'HH:MM'), "
            "and a brief reason. Health summary sharing is always off from chat."
        ),
        args_model=RequestAppointmentArgs,
        kind="write",
        allowed_roles=("patient",),
        summariser=_summarise_request_appointment,
        preparer=_prepare_request_appointment,
    )
    async def request_appointment_tool(
        *,
        user_id: str | None = None,
        args: RequestAppointmentArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            raise ValueError("user_id is required")
        if not args.resolved_doctor_id or not args.preferred_date or not args.reason:
            raise ValueError("Resolved doctor_id, preferred_date, and reason are required")

        now_dt = _normalize_now_dt(now)
        patient_user = await _load_patient_user(user_id, language)
        payload = AppointmentCreateRequest(
            doctor_id=args.resolved_doctor_id,
            preferred_date=args.preferred_date,
            preferred_time=args.preferred_time,
            reason=args.reason,
            allow_summary=False,
        )
        created = await get_appointment_service().create_appointment(
            patient=patient_user,
            payload=payload,
            now=now_dt,
        )

        en = is_english(language)
        doc_name = str(created.get("doctor_name") or args.resolved_doctor_name or "")
        date_str = localize_digits(str(created.get("preferred_date") or ""), language)
        msg = (
            f"Appointment requested with {doc_name} for {date_str}."
            if en
            else f"{doc_name}-এর সাথে {date_str} তারিখে অ্যাপয়েন্টমেন্টের অনুরোধ পাঠানো হয়েছে।"
        )
        return ToolResult(
            message=msg,
            items=[created],
            metadata={
                "agent": "doctor",
                "appointment_id": created.get("id"),
            },
        )

    @registry.tool(
        name="list_appointments",
        description=(
            "List the patient's own upcoming and recent appointments (read-only). "
            "Optionally filter by status."
        ),
        args_model=ListAppointmentsArgs,
        kind="read",
        allowed_roles=("patient",),
    )
    async def list_appointments_tool(
        *,
        user_id: str | None = None,
        args: ListAppointmentsArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            raise ValueError("user_id is required")
        now_dt = _normalize_now_dt(now)
        status_clean = (
            args.status if args.status in VALID_FILTER_STATUSES else None
        )
        patient_user = User(uid=user_id, role="patient", language=language)
        res = await get_appointment_service().list_appointments(
            current_user=patient_user,
            status=status_clean,
            limit=args.limit,
            now=now_dt,
        )
        appointments = list(res.get("appointments") or [])
        return ToolResult(
            message=_format_appointments_list(appointments, language),
            items=appointments,
            metadata={
                "agent": "doctor",
                "reason_code": "list_appointments",
            },
        )
