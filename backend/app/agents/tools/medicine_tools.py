from datetime import datetime
from typing import Any, Callable

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from app.agents.medicine_reads import (
    format_active_medicines,
    format_medicine_ref_question,
    format_medicine_status,
    format_next_pending_dose,
    format_time_12h,
    format_times_display,
    format_today_doses,
    is_english,
    localize_digits,
    match_active_medicine,
    parse_time_input,
    parse_times_list,
)
from app.agents.registry import (
    CardField,
    ConfirmationCard,
    PrepareWriteResult,
    ToolRegistry,
    ToolResult,
)
from app.agents.safety_rules import normalize_text
from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
    validate_date_format,
)
from app.core.errors import NotFoundError, ValidationError
from app.modules.medicine.schemas import MedicineCreate, MedicineUpdate
from app.modules.medicine.service import get_medicine_service

# Pluggable verified drug-interaction entries provider (populated by Slice 4.3).
# Entries must explicitly have verified=True to ever be surfaced.
InteractionEntriesProvider = Callable[[], list[dict[str, Any]]]
_interaction_entries_provider: InteractionEntriesProvider | None = None


def set_interaction_entries_provider(
    provider: InteractionEntriesProvider | None,
) -> None:
    """Configure or clear the verified drug-interaction entries provider (Slice 4.3 hook)."""
    global _interaction_entries_provider
    _interaction_entries_provider = provider


def get_interaction_entries_provider() -> InteractionEntriesProvider | None:
    return _interaction_entries_provider


def _interaction_advice_text(
    drug_a: str,
    drug_b: str,
    language: str | None,
) -> str:
    if is_english(language):
        return (
            f"Interaction check: please confirm with your doctor or pharmacist before "
            f"taking {drug_a} together with {drug_b}."
        )
    return (
        f"ওষুধের মিথস্ক্রিয়া সতর্কতা: {drug_a} এবং {drug_b} একসাথে খাওয়ার আগে "
        f"অনুগ্রহ করে ডাক্তার বা ফার্মাসিস্টের পরামর্শ নিন।"
    )


def _entry_drug_names(entry: dict[str, Any]) -> tuple[set[str], set[str]] | None:
    """Extract normalized primary/secondary drug name sets from a verified entry."""
    if isinstance(entry.get("drugs"), (list, tuple)) and len(entry["drugs"]) >= 2:
        a_names = {normalize_text(str(entry["drugs"][0]))}
        b_names = {normalize_text(str(entry["drugs"][1]))}
    elif entry.get("drug_a") and entry.get("drug_b"):
        a_names = {normalize_text(str(entry["drug_a"]))}
        b_names = {normalize_text(str(entry["drug_b"]))}
    else:
        return None

    for alias in entry.get("drug_a_aliases") or []:
        norm = normalize_text(str(alias))
        if norm:
            a_names.add(norm)
    for alias in entry.get("drug_b_aliases") or []:
        norm = normalize_text(str(alias))
        if norm:
            b_names.add(norm)

    a_names.discard("")
    b_names.discard("")
    if not a_names or not b_names:
        return None
    return a_names, b_names


def _name_matches_group(med_name_norm: str, group: set[str]) -> bool:
    if not med_name_norm:
        return False
    tokens = set(med_name_norm.split())
    for cand in group:
        if med_name_norm == cand or cand in tokens:
            return True
    return False


def _check_verified_interactions(
    new_name: str,
    active_medicines: list[dict[str, Any]],
    language: str | None,
) -> list[str]:
    """Return fixed advice warnings ONLY for interaction entries with verified=True."""
    provider = _interaction_entries_provider
    if provider is None:
        return []
    entries = provider() or []
    new_norm = normalize_text(new_name)
    if not new_norm:
        return []

    warnings: list[str] = []
    seen: set[str] = set()
    for entry in entries:
        if not isinstance(entry, dict) or entry.get("verified") is not True:
            continue
        pair = _entry_drug_names(entry)
        if pair is None:
            continue
        group_a, group_b = pair

        for med in active_medicines:
            med_name = str(med.get("name") or "").strip()
            med_norm = normalize_text(med_name)
            if not med_norm:
                continue
            matches_pair = (
                (_name_matches_group(new_norm, group_a) and _name_matches_group(med_norm, group_b))
                or (_name_matches_group(new_norm, group_b) and _name_matches_group(med_norm, group_a))
            )
            if matches_pair:
                msg = _interaction_advice_text(new_name.strip(), med_name, language)
                if msg not in seen:
                    seen.add(msg)
                    warnings.append(msg)
    return warnings


def _doctor_change_note(language: str | None) -> str:
    if is_english(language):
        return "Change only if your doctor told you to"
    return "শুধুমাত্র আপনার ডাক্তার বলে থাকলে পরিবর্তন করুন"


def _not_specified_text(language: str | None) -> str:
    return "Not specified" if is_english(language) else "উল্লেখ করা হয়নি"


def _format_date_range(
    start_date: str | None,
    end_date: str | None,
    language: str | None,
) -> str:
    en = is_english(language)
    if not start_date and not end_date:
        return _not_specified_text(language)
    if start_date and end_date:
        return localize_digits(f"{start_date} to {end_date}" if en else f"{start_date} থেকে {end_date}", language)
    if start_date:
        return localize_digits(f"From {start_date}" if en else f"শুরু: {start_date}", language)
    return localize_digits(f"Until {end_date}" if en else f"শেষ: {end_date}", language)


def _derive_frequency(times: list[str]) -> str:
    count = len(times)
    if count == 1:
        return "once"
    if count == 2:
        return "twice"
    if count == 3:
        return "thrice"
    return "custom"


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


def _medicine_card_labels(language: str | None) -> dict[str, str]:
    if is_english(language):
        return {
            "name": "Name",
            "dose": "Dose",
            "times": "Times",
            "instructions": "Instructions",
            "dates": "Start/End date",
        }
    return {
        "name": "নাম",
        "dose": "ডোজ",
        "times": "সময়",
        "instructions": "নির্দেশনা",
        "dates": "শুরু/শেষ তারিখ",
    }


def _build_medicine_fields(
    *,
    name: str,
    dose_text: str | None,
    times: list[str],
    suggested_times: list[str] | None,
    instructions: str | None,
    start_date: str | None,
    end_date: str | None,
    language: str | None,
) -> list[CardField]:
    labels = _medicine_card_labels(language)
    not_spec = _not_specified_text(language)
    dose_val = (dose_text or "").strip() or not_spec
    times_val = (
        format_times_display(times, suggested_times, language)
        if times
        else not_spec
    )
    instr_val = (instructions or "").strip() or not_spec
    dates_val = _format_date_range(start_date, end_date, language)
    return [
        CardField(label=labels["name"], value=name),
        CardField(label=labels["dose"], value=dose_val),
        CardField(label=labels["times"], value=times_val),
        CardField(label=labels["instructions"], value=instr_val),
        CardField(label=labels["dates"], value=dates_val),
    ]


# ---------------------------------------------------------------------------
# Write Tool 1: add_medicine
# ---------------------------------------------------------------------------


class AddMedicineArgs(BaseModel):
    """Arguments for staging a new medicine schedule."""

    name: str = Field(..., min_length=1, description="Medicine name")
    dose_text: str | None = Field(
        default=None,
        description="Optional dose strength explicitly stated by user (e.g. '500mg'). Leave null if not stated.",
    )
    times: list[str] | None = Field(
        default=None,
        description="List of scheduled times as 'HH:MM' or time words like 'morning', 'সকাল', 'রাত'.",
    )
    instructions: str | None = Field(
        default=None,
        description="Optional instructions (e.g. 'After meals').",
    )
    start_date: str | None = Field(
        default=None,
        description="Optional start date in YYYY-MM-DD format.",
    )
    end_date: str | None = Field(
        default=None,
        description="Optional end date in YYYY-MM-DD format.",
    )

    # Server-only fields populated by preparer (hidden from LLM JSON schema).
    suggested_times: list[str] = Field(
        default_factory=list,
        json_schema_extra={"internal": True},
    )
    interaction_warnings: list[str] = Field(
        default_factory=list,
        json_schema_extra={"internal": True},
    )

    model_config = ConfigDict(extra="ignore")

    @model_validator(mode="before")
    @classmethod
    def _accept_dose_alias(cls, data: Any) -> Any:
        if isinstance(data, dict) and "dose_text" not in data and "dose" in data:
            copied = dict(data)
            copied["dose_text"] = copied.pop("dose")
            return copied
        return data

    @field_validator("name")
    @classmethod
    def _clean_name(cls, v: str) -> str:
        s = v.strip()
        if not s:
            raise ValueError("Medicine name cannot be blank")
        return s

    @field_validator("dose_text", "instructions", "start_date", "end_date", mode="before")
    @classmethod
    def _clean_optional_str(cls, v: Any) -> str | None:
        if v is None:
            return None
        s = str(v).strip()
        return s or None


def _summarise_add_medicine(args: AddMedicineArgs, language: str) -> ConfirmationCard:
    en = is_english(language)
    return ConfirmationCard(
        title="Add Medicine" if en else "নতুন ওষুধ যোগ করুন",
        fields=_build_medicine_fields(
            name=args.name,
            dose_text=args.dose_text,
            times=list(args.times or []),
            suggested_times=args.suggested_times,
            instructions=args.instructions,
            start_date=args.start_date,
            end_date=args.end_date,
            language=language,
        ),
        warnings=list(args.interaction_warnings or []),
    )


async def _prepare_add_medicine(
    *,
    user_id: str | None,
    args: AddMedicineArgs,
    language: str = "bn",
    now: Any = None,
) -> PrepareWriteResult:
    en = is_english(language)
    resolved_times, suggested_times, invalid_times = parse_times_list(args.times)
    if not resolved_times or invalid_times:
        q = (
            f"What specific time(s) should I set for {args.name} (for example, 8:00 AM or morning and night)?"
            if en
            else f"{args.name} কোন কোন সময়ে খাবেন (যেমন সকাল বা রাত, অথবা নির্দিষ্ট সময়)?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="missing_times")

    if args.start_date and not validate_date_format(args.start_date):
        q = (
            "Please provide the start date in YYYY-MM-DD format."
            if en
            else "শুরুর তারিখটি YYYY-MM-DD ফরম্যাটে বলুন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="invalid_date")

    if args.end_date and not validate_date_format(args.end_date):
        q = (
            "Please provide the end date in YYYY-MM-DD format."
            if en
            else "শেষের তারিখটি YYYY-MM-DD ফরম্যাটে বলুন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="invalid_date")

    if args.start_date and args.end_date and args.end_date < args.start_date:
        q = (
            "The end date cannot be earlier than the start date. Please check the dates."
            if en
            else "শেষের তারিখ শুরুর তারিখের আগে হতে পারে না। অনুগ্রহ করে তারিখগুলো যাচাই করুন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="invalid_date")

    warnings: list[str] = []
    if user_id:
        active_meds = await get_medicine_service().list_medicines(
            user_id, active_only=True
        )
        warnings = _check_verified_interactions(args.name, active_meds, language)

    prepared = AddMedicineArgs(
        name=args.name,
        dose_text=args.dose_text or "",
        times=resolved_times,
        instructions=args.instructions,
        start_date=args.start_date,
        end_date=args.end_date,
        suggested_times=suggested_times,
        interaction_warnings=warnings,
    )
    return PrepareWriteResult(
        args=prepared,
        card=_summarise_add_medicine(prepared, language),
    )


# ---------------------------------------------------------------------------
# Write Tool 2: update_medicine
# ---------------------------------------------------------------------------


class MedicineChanges(BaseModel):
    """Partial update fields for an existing active medicine."""

    name: str | None = Field(default=None, description="Updated medicine name")
    dose_text: str | None = Field(default=None, description="Updated dose strength")
    times: list[str] | None = Field(
        default=None,
        description="Updated schedule times ('HH:MM' or time words)",
    )
    instructions: str | None = Field(default=None, description="Updated instructions")
    start_date: str | None = Field(default=None, description="Updated start date YYYY-MM-DD")
    end_date: str | None = Field(default=None, description="Updated end date YYYY-MM-DD")

    model_config = ConfigDict(extra="ignore")

    @model_validator(mode="before")
    @classmethod
    def _accept_dose_alias(cls, data: Any) -> Any:
        if isinstance(data, dict) and "dose_text" not in data and "dose" in data:
            copied = dict(data)
            copied["dose_text"] = copied.pop("dose")
            return copied
        return data

    @field_validator("name", "dose_text", "instructions", "start_date", "end_date", mode="before")
    @classmethod
    def _clean_optional_str(cls, v: Any) -> str | None:
        if v is None:
            return None
        s = str(v).strip()
        return s or None


class UpdateMedicineArgs(BaseModel):
    """Arguments for updating an active medicine."""

    medicine_ref: str = Field(..., min_length=1, description="Name or partial name of the medicine to update")
    changes: MedicineChanges = Field(..., description="Fields to update")

    resolved_medicine_id: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_medicine_name: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    suggested_times: list[str] = Field(
        default_factory=list,
        json_schema_extra={"internal": True},
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("medicine_ref")
    @classmethod
    def _clean_ref(cls, v: str) -> str:
        s = v.strip()
        if not s:
            raise ValueError("medicine_ref cannot be blank")
        return s


def _summarise_update_medicine(args: UpdateMedicineArgs, language: str) -> ConfirmationCard:
    en = is_english(language)
    labels = _medicine_card_labels(language)
    ch = args.changes
    fields: list[CardField] = [
        CardField(
            label=labels["name"],
            value=ch.name or args.resolved_medicine_name or args.medicine_ref,
        )
    ]
    if ch.dose_text is not None:
        fields.append(CardField(label=labels["dose"], value=ch.dose_text))
    if ch.times is not None:
        fields.append(
            CardField(
                label=labels["times"],
                value=format_times_display(ch.times, args.suggested_times, language),
            )
        )
    if ch.instructions is not None:
        fields.append(CardField(label=labels["instructions"], value=ch.instructions))
    if ch.start_date is not None or ch.end_date is not None:
        fields.append(
            CardField(
                label=labels["dates"],
                value=_format_date_range(ch.start_date, ch.end_date, language),
            )
        )

    warnings: list[str] = []
    if ch.dose_text is not None or ch.times is not None:
        warnings.append(_doctor_change_note(language))

    return ConfirmationCard(
        title="Update Medicine" if en else "ওষুধের তথ্য পরিবর্তন",
        fields=fields,
        warnings=warnings,
    )


async def _prepare_update_medicine(
    *,
    user_id: str | None,
    args: UpdateMedicineArgs,
    language: str = "bn",
    now: Any = None,
) -> PrepareWriteResult:
    en = is_english(language)
    if not user_id:
        return PrepareWriteResult(
            clarifying_question="Unable to identify user." if en else "ব্যবহারকারী শনাক্ত করা যায়নি।",
            reason_code="missing_user",
        )

    active_meds = await get_medicine_service().list_medicines(user_id, active_only=True)
    match_res = match_active_medicine(args.medicine_ref, active_meds)
    if match_res.status != "matched" or match_res.match is None:
        q = format_medicine_ref_question(
            args.medicine_ref, match_res, active_meds, language=language
        )
        return PrepareWriteResult(
            clarifying_question=q,
            reason_code="medicine_ref_clarification",
        )

    ch = args.changes
    has_any_change = any(
        val is not None
        for val in (
            ch.name,
            ch.dose_text,
            ch.times,
            ch.instructions,
            ch.start_date,
            ch.end_date,
        )
    )
    if not has_any_change:
        med_name = str(match_res.match.get("name") or args.medicine_ref)
        q = (
            f"What would you like to change for {med_name}?"
            if en
            else f"{med_name}-এর কোন তথ্যটি পরিবর্তন করতে চান?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="missing_changes")

    suggested_times: list[str] = []
    new_times: list[str] | None = None
    if ch.times is not None:
        resolved_times, suggested_times, invalid_times = parse_times_list(ch.times)
        if not resolved_times or invalid_times:
            med_name = str(match_res.match.get("name") or args.medicine_ref)
            q = (
                f"What specific time(s) would you like to set for {med_name}?"
                if en
                else f"{med_name}-এর জন্য কোন কোন সময় নির্ধারণ করতে চান?"
            )
            return PrepareWriteResult(clarifying_question=q, reason_code="missing_times")
        new_times = resolved_times

    if ch.start_date and not validate_date_format(ch.start_date):
        q = (
            "Please provide the start date in YYYY-MM-DD format."
            if en
            else "শুরুর তারিখটি YYYY-MM-DD ফরম্যাটে বলুন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="invalid_date")

    if ch.end_date and not validate_date_format(ch.end_date):
        q = (
            "Please provide the end date in YYYY-MM-DD format."
            if en
            else "শেষের তারিখটি YYYY-MM-DD ফরম্যাটে বলুন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="invalid_date")

    eff_start = ch.start_date or match_res.match.get("start_date")
    eff_end = ch.end_date if ch.end_date is not None else match_res.match.get("end_date")
    if eff_start and eff_end and str(eff_end) < str(eff_start):
        q = (
            "The end date cannot be earlier than the start date. Please check the dates."
            if en
            else "শেষের তারিখ শুরুর তারিখের আগে হতে পারে না। অনুগ্রহ করে তারিখগুলো যাচাই করুন।"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="invalid_date")

    updated_changes = MedicineChanges(
        name=ch.name,
        dose_text=ch.dose_text,
        times=new_times,
        instructions=ch.instructions,
        start_date=ch.start_date,
        end_date=ch.end_date,
    )
    prepared = UpdateMedicineArgs(
        medicine_ref=args.medicine_ref,
        changes=updated_changes,
        resolved_medicine_id=str(match_res.match["id"]),
        resolved_medicine_name=str(match_res.match.get("name") or ""),
        suggested_times=suggested_times,
    )
    return PrepareWriteResult(
        args=prepared,
        card=_summarise_update_medicine(prepared, language),
    )


# ---------------------------------------------------------------------------
# Write Tool 3: deactivate_medicine
# ---------------------------------------------------------------------------


class DeactivateMedicineArgs(BaseModel):
    """Arguments for deactivating (stopping) an active medicine."""

    medicine_ref: str = Field(..., min_length=1, description="Name or partial name of the medicine to stop")

    resolved_medicine_id: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_medicine_name: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_dose: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_times: list[str] = Field(
        default_factory=list,
        json_schema_extra={"internal": True},
    )
    resolved_instructions: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_start_date: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_end_date: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("medicine_ref")
    @classmethod
    def _clean_ref(cls, v: str) -> str:
        s = v.strip()
        if not s:
            raise ValueError("medicine_ref cannot be blank")
        return s


def _summarise_deactivate_medicine(
    args: DeactivateMedicineArgs, language: str
) -> ConfirmationCard:
    en = is_english(language)
    return ConfirmationCard(
        title="Stop Medicine" if en else "ওষুধ বন্ধ করুন",
        fields=_build_medicine_fields(
            name=args.resolved_medicine_name or args.medicine_ref,
            dose_text=args.resolved_dose,
            times=list(args.resolved_times or []),
            suggested_times=None,
            instructions=args.resolved_instructions,
            start_date=args.resolved_start_date,
            end_date=args.resolved_end_date,
            language=language,
        ),
        warnings=[],
    )


async def _prepare_deactivate_medicine(
    *,
    user_id: str | None,
    args: DeactivateMedicineArgs,
    language: str = "bn",
    now: Any = None,
) -> PrepareWriteResult:
    en = is_english(language)
    if not user_id:
        return PrepareWriteResult(
            clarifying_question="Unable to identify user." if en else "ব্যবহারকারী শনাক্ত করা যায়নি।",
            reason_code="missing_user",
        )

    active_meds = await get_medicine_service().list_medicines(user_id, active_only=True)
    match_res = match_active_medicine(args.medicine_ref, active_meds)
    if match_res.status != "matched" or match_res.match is None:
        q = format_medicine_ref_question(
            args.medicine_ref, match_res, active_meds, language=language
        )
        return PrepareWriteResult(
            clarifying_question=q,
            reason_code="medicine_ref_clarification",
        )

    med = match_res.match
    prepared = DeactivateMedicineArgs(
        medicine_ref=args.medicine_ref,
        resolved_medicine_id=str(med["id"]),
        resolved_medicine_name=str(med.get("name") or ""),
        resolved_dose=str(med.get("dose") or ""),
        resolved_times=[str(t) for t in (med.get("times") or [])],
        resolved_instructions=med.get("instructions"),
        resolved_start_date=med.get("start_date"),
        resolved_end_date=med.get("end_date"),
    )
    return PrepareWriteResult(
        args=prepared,
        card=_summarise_deactivate_medicine(prepared, language),
    )


# ---------------------------------------------------------------------------
# Write Tool 4: mark_dose_taken
# ---------------------------------------------------------------------------


class MarkDoseTakenArgs(BaseModel):
    """Arguments for marking a scheduled dose for today as taken."""

    medicine_ref: str = Field(..., min_length=1, description="Name or partial name of the medicine")
    time: str | None = Field(
        default=None,
        description="Optional scheduled time ('HH:MM' or time word) when multiple doses exist today.",
    )
    taken_at: str | None = Field(
        default=None,
        description="Optional ISO 8601 timestamp or 'HH:MM' when the dose was taken.",
    )

    resolved_medicine_id: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_medicine_name: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_dose_log_id: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_scheduled_time: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_taken_at: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("medicine_ref")
    @classmethod
    def _clean_ref(cls, v: str) -> str:
        s = v.strip()
        if not s:
            raise ValueError("medicine_ref cannot be blank")
        return s

    @field_validator("time", "taken_at", mode="before")
    @classmethod
    def _clean_opt(cls, v: Any) -> str | None:
        if v is None:
            return None
        s = str(v).strip()
        return s or None


def _summarise_mark_dose_taken(args: MarkDoseTakenArgs, language: str) -> ConfirmationCard:
    en = is_english(language)
    med_name = args.resolved_medicine_name or args.medicine_ref
    sched = format_time_12h(args.resolved_scheduled_time or args.time or "", language)
    fields = [
        CardField(label="Medicine" if en else "ওষুধ", value=med_name),
        CardField(label="Scheduled time" if en else "নির্ধারিত সময়", value=sched),
    ]
    if args.resolved_taken_at:
        dt = parse_datetime_dhaka(args.resolved_taken_at)
        taken_disp = (
            format_time_12h(dt.strftime("%H:%M"), language)
            if dt is not None
            else localize_digits(args.resolved_taken_at, language)
        )
        fields.append(CardField(label="Taken at" if en else "গ্রহণের সময়", value=taken_disp))
    return ConfirmationCard(
        title="Mark Dose Taken" if en else "ডোজ নেওয়া হয়েছে নিশ্চিত করুন",
        fields=fields,
        warnings=[],
    )


def _match_dose_by_time(
    doses: list[dict[str, Any]],
    time_input: str,
) -> tuple[dict[str, Any] | None, bool]:
    """
    Match a dose in `doses` using explicit time or vague time word.
    Returns (matched_dose, is_valid_time_input).
    """
    parsed_hhmm, is_word = parse_time_input(time_input)
    if parsed_hhmm is None:
        return None, False

    exact = [d for d in doses if d.get("scheduled_time") == parsed_hhmm]
    if len(exact) == 1:
        return exact[0], True

    if is_word:
        # Match closest dose within +-2 hours of the default time word if unique.
        p_h, p_m = [int(p) for p in parsed_hhmm.split(":")]
        target_mins = p_h * 60 + p_m
        nearby: list[tuple[int, dict[str, Any]]] = []
        for d in doses:
            st = str(d.get("scheduled_time") or "")
            if ":" in st:
                try:
                    dh, dm = [int(p) for p in st[:5].split(":")]
                    diff = abs((dh * 60 + dm) - target_mins)
                    if diff <= 120:
                        nearby.append((diff, d))
                except ValueError:
                    continue
        if len(nearby) == 1:
            return nearby[0][1], True
    return None, True


def _resolve_taken_at_str(
    raw_taken_at: str | None, now_dt: datetime
) -> str | None:
    if not raw_taken_at:
        return None
    parsed_dt = parse_datetime_dhaka(raw_taken_at)
    if parsed_dt is not None:
        return to_iso_dhaka(parsed_dt)
    hhmm, is_word = parse_time_input(raw_taken_at)
    if hhmm is not None and not is_word:
        h, m = [int(p) for p in hhmm.split(":")]
        dt = now_dt.replace(hour=h, minute=m, second=0, microsecond=0)
        return to_iso_dhaka(dt)
    return raw_taken_at


async def _prepare_mark_dose_taken(
    *,
    user_id: str | None,
    args: MarkDoseTakenArgs,
    language: str = "bn",
    now: Any = None,
) -> PrepareWriteResult:
    en = is_english(language)
    if not user_id:
        return PrepareWriteResult(
            clarifying_question="Unable to identify user." if en else "ব্যবহারকারী শনাক্ত করা যায়নি।",
            reason_code="missing_user",
        )

    now_dt = _normalize_now_dt(now)
    svc = get_medicine_service()
    active_meds = await svc.list_medicines(user_id, active_only=True)
    match_res = match_active_medicine(args.medicine_ref, active_meds)
    if match_res.status != "matched" or match_res.match is None:
        q = format_medicine_ref_question(
            args.medicine_ref, match_res, active_meds, language=language
        )
        return PrepareWriteResult(
            clarifying_question=q,
            reason_code="medicine_ref_clarification",
        )

    med = match_res.match
    med_id = str(med["id"])
    med_name = str(med.get("name") or "")

    today_data = await svc.get_today_doses(user_id, now=now_dt)
    med_doses = [
        d for d in (today_data.get("doses") or []) if d.get("medicine_id") == med_id
    ]
    if not med_doses:
        msg = (
            f"No doses are scheduled today for {med_name}."
            if en
            else f"আজ {med_name}-এর কোনো ডোজ নির্ধারিত নেই।"
        )
        return PrepareWriteResult(clarifying_question=msg, reason_code="no_dose_today")

    chosen: dict[str, Any] | None = None
    if args.time:
        matched_dose, valid_time = _match_dose_by_time(med_doses, args.time)
        if not valid_time or matched_dose is None:
            avail_times = ", ".join(
                format_time_12h(str(d.get("scheduled_time") or ""), language)
                for d in med_doses
            )
            q = (
                f"Which scheduled time for {med_name} did you take? Today's times are: {avail_times}."
                if en
                else f"আজ {med_name}-এর কোন সময়ের ডোজটি নিয়েছেন? নির্ধারিত সময়গুলো: {avail_times}।"
            )
            return PrepareWriteResult(clarifying_question=q, reason_code="dose_time_clarification")
        chosen = matched_dose
    else:
        recordable = [d for d in med_doses if d.get("status") in ("pending", "missed")]
        if not recordable:
            msg = (
                f"All scheduled doses of {med_name} for today are already marked taken."
                if en
                else f"আজ {med_name}-এর সব নির্ধারিত ডোজ ইতিমধ্যে নেওয়া হয়েছে বলে চিহ্নিত আছে।"
            )
            return PrepareWriteResult(clarifying_question=msg, reason_code="dose_already_taken")
        if len(recordable) == 1:
            chosen = recordable[0]
        else:
            now_iso = to_iso_dhaka(now_dt)
            avail_now = [
                d
                for d in recordable
                if str(d.get("available_from") or "") <= now_iso
            ]
            if len(avail_now) == 1:
                chosen = avail_now[0]
            else:
                avail_times = ", ".join(
                    format_time_12h(str(d.get("scheduled_time") or ""), language)
                    for d in recordable
                )
                q = (
                    f"Which dose of {med_name} did you take: {avail_times}?"
                    if en
                    else f"{med_name}-এর কোন সময়ের ডোজটি নিয়েছেন: {avail_times}?"
                )
                return PrepareWriteResult(
                    clarifying_question=q,
                    reason_code="dose_time_clarification",
                )

    resolved_taken_at = _resolve_taken_at_str(args.taken_at, now_dt)
    prepared = MarkDoseTakenArgs(
        medicine_ref=args.medicine_ref,
        time=args.time,
        taken_at=args.taken_at,
        resolved_medicine_id=med_id,
        resolved_medicine_name=med_name,
        resolved_dose_log_id=str(chosen["id"]),
        resolved_scheduled_time=str(chosen.get("scheduled_time") or ""),
        resolved_taken_at=resolved_taken_at,
    )
    return PrepareWriteResult(
        args=prepared,
        card=_summarise_mark_dose_taken(prepared, language),
    )


# ---------------------------------------------------------------------------
# Write Tool 5: undo_dose
# ---------------------------------------------------------------------------


class UndoDoseArgs(BaseModel):
    """Arguments for undoing a taken dose from today."""

    medicine_ref: str = Field(..., min_length=1, description="Name or partial name of the medicine")
    time: str | None = Field(
        default=None,
        description="Optional scheduled time ('HH:MM' or time word) when multiple taken doses exist today.",
    )

    resolved_medicine_id: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_medicine_name: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_dose_log_id: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )
    resolved_scheduled_time: str | None = Field(
        default=None,
        json_schema_extra={"internal": True},
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("medicine_ref")
    @classmethod
    def _clean_ref(cls, v: str) -> str:
        s = v.strip()
        if not s:
            raise ValueError("medicine_ref cannot be blank")
        return s

    @field_validator("time", mode="before")
    @classmethod
    def _clean_time(cls, v: Any) -> str | None:
        if v is None:
            return None
        s = str(v).strip()
        return s or None


def _summarise_undo_dose(args: UndoDoseArgs, language: str) -> ConfirmationCard:
    en = is_english(language)
    med_name = args.resolved_medicine_name or args.medicine_ref
    sched = format_time_12h(args.resolved_scheduled_time or args.time or "", language)
    return ConfirmationCard(
        title="Undo Taken Dose" if en else "ডোজ বাতিল (Undo) করুন",
        fields=[
            CardField(label="Medicine" if en else "ওষুধ", value=med_name),
            CardField(label="Scheduled time" if en else "নির্ধারিত সময়", value=sched),
        ],
        warnings=[],
    )


async def _prepare_undo_dose(
    *,
    user_id: str | None,
    args: UndoDoseArgs,
    language: str = "bn",
    now: Any = None,
) -> PrepareWriteResult:
    en = is_english(language)
    if not user_id:
        return PrepareWriteResult(
            clarifying_question="Unable to identify user." if en else "ব্যবহারকারী শনাক্ত করা যায়নি।",
            reason_code="missing_user",
        )

    now_dt = _normalize_now_dt(now)
    svc = get_medicine_service()
    active_meds = await svc.list_medicines(user_id, active_only=True)
    match_res = match_active_medicine(args.medicine_ref, active_meds)
    if match_res.status != "matched" or match_res.match is None:
        q = format_medicine_ref_question(
            args.medicine_ref, match_res, active_meds, language=language
        )
        return PrepareWriteResult(
            clarifying_question=q,
            reason_code="medicine_ref_clarification",
        )

    med = match_res.match
    med_id = str(med["id"])
    med_name = str(med.get("name") or "")

    today_data = await svc.get_today_doses(user_id, now=now_dt)
    med_doses = [
        d for d in (today_data.get("doses") or []) if d.get("medicine_id") == med_id
    ]
    taken_doses = [d for d in med_doses if d.get("status") == "taken"]

    if not taken_doses:
        msg = (
            f"No taken doses for {med_name} today can be undone."
            if en
            else f"আজ {med_name}-এর কোনো নেওয়া ডোজ নেই যা বাতিল (undo) করা যাবে।"
        )
        return PrepareWriteResult(clarifying_question=msg, reason_code="no_taken_dose")

    chosen: dict[str, Any] | None = None
    if args.time:
        matched_dose, valid_time = _match_dose_by_time(taken_doses, args.time)
        if not valid_time or matched_dose is None:
            taken_times = ", ".join(
                format_time_12h(str(d.get("scheduled_time") or ""), language)
                for d in taken_doses
            )
            q = (
                f"Which taken dose of {med_name} would you like to undo? Taken today: {taken_times}."
                if en
                else f"{med_name}-এর কোন ডোজটি undo করতে চান? আজ নেওয়া হয়েছে: {taken_times}।"
            )
            return PrepareWriteResult(clarifying_question=q, reason_code="dose_time_clarification")
        chosen = matched_dose
    elif len(taken_doses) == 1:
        chosen = taken_doses[0]
    else:
        taken_times = ", ".join(
            format_time_12h(str(d.get("scheduled_time") or ""), language)
            for d in taken_doses
        )
        q = (
            f"Which taken dose of {med_name} would you like to undo: {taken_times}?"
            if en
            else f"{med_name}-এর কোন সময়ের ডোজটি undo করতে চান: {taken_times}?"
        )
        return PrepareWriteResult(clarifying_question=q, reason_code="dose_time_clarification")

    prepared = UndoDoseArgs(
        medicine_ref=args.medicine_ref,
        time=args.time,
        resolved_medicine_id=med_id,
        resolved_medicine_name=med_name,
        resolved_dose_log_id=str(chosen["id"]),
        resolved_scheduled_time=str(chosen.get("scheduled_time") or ""),
    )
    return PrepareWriteResult(
        args=prepared,
        card=_summarise_undo_dose(prepared, language),
    )


# ---------------------------------------------------------------------------
# Read Tools: get_today_doses, list_medicines
# ---------------------------------------------------------------------------


class GetTodayDosesArgs(BaseModel):
    """Arguments for querying today's medicine doses."""

    medicine_ref: str | None = Field(
        default=None,
        description="Optional medicine name to check status for a specific medicine today.",
    )
    next_only: bool = Field(
        default=False,
        description="Set true if the user only asks about their next upcoming pending dose.",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("medicine_ref", mode="before")
    @classmethod
    def _clean_ref(cls, v: Any) -> str | None:
        if v is None:
            return None
        s = str(v).strip()
        return s or None


class ListMedicinesArgs(BaseModel):
    """Arguments for listing the patient's medicines."""

    active_only: bool = Field(
        default=True,
        description="True for active medicines only; false to include inactive medicines.",
    )

    model_config = ConfigDict(extra="ignore")


def _friendly_dose_error_message(exc: Exception, language: str | None) -> str:
    en = is_english(language)
    if isinstance(exc, ValidationError):
        if exc.error_code == "TOO_EARLY":
            avail_iso = exc.details.get("available_from")
            avail_dt = parse_datetime_dhaka(avail_iso)
            if avail_dt is not None:
                avail_str = format_time_12h(avail_dt.strftime("%H:%M"), language)
                if en:
                    return f"It is too early to mark this dose taken. You can mark it starting from {avail_str}."
                return f"এখনো এই ডোজটি নেওয়ার সময় হয়নি। আপনি {avail_str} থেকে এটি নিতে পারবেন।"
            return (
                "It is too early to mark this dose taken."
                if en
                else "এখনো এই ডোজটি নেওয়া হিসেবে চিহ্নিত করার সময় হয়নি।"
            )
        if exc.error_code == "FUTURE_TIME":
            return (
                "The taken time cannot be in the future."
                if en
                else "ডোজ গ্রহণের সময় ভবিষ্যতের হতে পারে না।"
            )
        if exc.error_code == "UNDO_LIMIT":
            return (
                "This dose has reached the maximum limit of 3 undos for today."
                if en
                else "আজকের জন্য এই ডোজটি সর্বোচ্চ ৩ বার undo করা হয়ে গেছে।"
            )
        return (
            "This dose action could not be completed for today's schedule."
            if en
            else "আজকের ডোজের জন্য এই কাজটি সম্পন্ন করা যায়নি।"
        )
    if isinstance(exc, NotFoundError):
        return (
            "I could not find that dose log for today."
            if en
            else "আজকের জন্য ওই ডোজটি খুঁজে পাওয়া যায়নি।"
        )
    raise exc


def register_medicine_tools(registry: ToolRegistry) -> None:
    """Register Medicine Agent v2 read and write tools on the ToolRegistry."""

    @registry.tool(
        name="get_today_doses",
        description="Get the patient's scheduled medicine doses and status for today, next pending dose, or a specific medicine's status today.",
        args_model=GetTodayDosesArgs,
        kind="read",
        allowed_roles=("patient",),
    )
    async def get_today_doses_tool(
        *,
        user_id: str | None = None,
        args: GetTodayDosesArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            return ToolResult(message="")
        now_dt = _normalize_now_dt(now)
        svc = get_medicine_service()
        today_data = await svc.get_today_doses(user_id=user_id, now=now_dt)

        if args.medicine_ref:
            active_meds = await svc.list_medicines(user_id, active_only=True)
            match_res = match_active_medicine(args.medicine_ref, active_meds)
            if match_res.status != "matched" or match_res.match is None:
                return ToolResult(
                    message=format_medicine_ref_question(
                        args.medicine_ref, match_res, active_meds, language=language
                    )
                )
            med_id = str(match_res.match["id"])
            med_name = str(match_res.match.get("name") or "")
            doses_for_med = [
                d
                for d in (today_data.get("doses") or [])
                if d.get("medicine_id") == med_id
            ]
            return ToolResult(
                message=format_medicine_status(med_name, doses_for_med, language=language)
            )

        if args.next_only:
            return ToolResult(
                message=format_next_pending_dose(today_data, language=language, now=now_dt)
            )
        return ToolResult(message=format_today_doses(today_data, language=language))

    @registry.tool(
        name="list_medicines",
        description="List the patient's active medicines (or all medicines when active_only is false).",
        args_model=ListMedicinesArgs,
        kind="read",
        allowed_roles=("patient",),
    )
    async def list_medicines_tool(
        *,
        user_id: str | None = None,
        args: ListMedicinesArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            return ToolResult(message="")
        meds = await get_medicine_service().list_medicines(
            user_id=user_id, active_only=args.active_only
        )
        return ToolResult(
            message=format_active_medicines(
                meds, language=language, active_only=args.active_only
            )
        )

    @registry.tool(
        name="add_medicine",
        description="Propose adding a new medicine schedule for the patient. Never invent a dose strength or times; omit dose_text if not stated.",
        args_model=AddMedicineArgs,
        kind="write",
        allowed_roles=("patient",),
        summariser=_summarise_add_medicine,
        preparer=_prepare_add_medicine,
    )
    async def add_medicine_tool(
        *,
        user_id: str | None = None,
        args: AddMedicineArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            raise ValidationError(message="User ID required", error_code="VALIDATION_ERROR")
        times = list(args.times or [])
        payload = MedicineCreate(
            name=args.name,
            dose=args.dose_text or "",
            frequency=_derive_frequency(times),
            times=times,
            instructions=args.instructions,
            start_date=args.start_date,
            end_date=args.end_date,
        )
        created = await get_medicine_service().create_medicine(
            user_id=user_id,
            data=payload,
            now=now,
        )
        times_disp = format_times_display(created.get("times") or times, None, language)
        dose_disp = (created.get("dose") or "").strip()
        en = is_english(language)
        if en:
            dose_part = f" ({dose_disp})" if dose_disp else ""
            msg = f"{created['name']}{dose_part} added at {times_disp}."
        else:
            dose_part = f" ({dose_disp})" if dose_disp else ""
            msg = f"{created['name']}{dose_part} যোগ করা হয়েছে ({times_disp})।"
        return ToolResult(
            message=msg,
            items=[{"medicine_id": created["id"], "name": created["name"]}],
        )

    @registry.tool(
        name="update_medicine",
        description="Propose updating an existing active medicine's name, dose_text, times, instructions, or dates.",
        args_model=UpdateMedicineArgs,
        kind="write",
        allowed_roles=("patient",),
        summariser=_summarise_update_medicine,
        preparer=_prepare_update_medicine,
    )
    async def update_medicine_tool(
        *,
        user_id: str | None = None,
        args: UpdateMedicineArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id or not args.resolved_medicine_id:
            raise ValidationError(message="Medicine could not be resolved", error_code="VALIDATION_ERROR")
        ch = args.changes
        update_kwargs: dict[str, Any] = {}
        if ch.name is not None:
            update_kwargs["name"] = ch.name
        if ch.dose_text is not None:
            update_kwargs["dose"] = ch.dose_text
        if ch.times is not None:
            update_kwargs["times"] = ch.times
            update_kwargs["frequency"] = _derive_frequency(ch.times)
        if ch.instructions is not None:
            update_kwargs["instructions"] = ch.instructions
        if ch.start_date is not None:
            update_kwargs["start_date"] = ch.start_date
        if ch.end_date is not None:
            update_kwargs["end_date"] = ch.end_date

        updated = await get_medicine_service().update_medicine(
            user_id=user_id,
            medicine_id=args.resolved_medicine_id,
            data=MedicineUpdate(**update_kwargs),
            now=now,
        )
        med_name = str(updated.get("name") or args.resolved_medicine_name or args.medicine_ref)
        en = is_english(language)
        msg = (
            f"Updated {med_name}."
            if en
            else f"{med_name}-এর তথ্য হালনাগাদ করা হয়েছে।"
        )
        return ToolResult(
            message=msg,
            items=[{"medicine_id": updated["id"], "name": med_name}],
        )

    @registry.tool(
        name="deactivate_medicine",
        description="Propose stopping/deactivating an active medicine schedule for the patient.",
        args_model=DeactivateMedicineArgs,
        kind="write",
        allowed_roles=("patient",),
        summariser=_summarise_deactivate_medicine,
        preparer=_prepare_deactivate_medicine,
    )
    async def deactivate_medicine_tool(
        *,
        user_id: str | None = None,
        args: DeactivateMedicineArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id or not args.resolved_medicine_id:
            raise ValidationError(message="Medicine could not be resolved", error_code="VALIDATION_ERROR")
        deactivated = await get_medicine_service().delete_medicine(
            user_id=user_id,
            medicine_id=args.resolved_medicine_id,
            now=now,
        )
        med_name = str(deactivated.get("name") or args.resolved_medicine_name or args.medicine_ref)
        en = is_english(language)
        msg = (
            f"Stopped {med_name}."
            if en
            else f"{med_name} বন্ধ করা হয়েছে।"
        )
        return ToolResult(
            message=msg,
            items=[{"medicine_id": deactivated["id"], "name": med_name, "is_active": False}],
        )

    @registry.tool(
        name="mark_dose_taken",
        description="Propose marking one of today's doses for an active medicine as taken.",
        args_model=MarkDoseTakenArgs,
        kind="write",
        allowed_roles=("patient",),
        summariser=_summarise_mark_dose_taken,
        preparer=_prepare_mark_dose_taken,
    )
    async def mark_dose_taken_tool(
        *,
        user_id: str | None = None,
        args: MarkDoseTakenArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id or not args.resolved_dose_log_id:
            raise ValidationError(message="Dose log could not be resolved", error_code="VALIDATION_ERROR")
        med_name = args.resolved_medicine_name or args.medicine_ref
        sched_disp = format_time_12h(args.resolved_scheduled_time or "", language)
        try:
            recorded = await get_medicine_service().record_dose(
                user_id=user_id,
                dose_log_id=args.resolved_dose_log_id,
                taken_at=args.resolved_taken_at,
                now=now,
            )
        except (ValidationError, NotFoundError) as exc:
            return ToolResult(
                message=_friendly_dose_error_message(exc, language),
                items=[],
                metadata={"error_code": exc.error_code},
            )

        en = is_english(language)
        if recorded.get("is_late"):
            msg = (
                f"Marked {med_name} ({sched_disp}) as taken (recorded late)."
                if en
                else f"{med_name} ({sched_disp})-এর ডোজ নেওয়া হয়েছে (দেরিতে)।"
            )
        else:
            msg = (
                f"Marked {med_name} ({sched_disp}) as taken."
                if en
                else f"{med_name} ({sched_disp})-এর ডোজ নেওয়া হয়েছে বলে সংরক্ষণ করা হয়েছে।"
            )
        return ToolResult(
            message=msg,
            items=[
                {
                    "dose_log_id": recorded["id"],
                    "status": recorded["status"],
                    "is_late": recorded.get("is_late", False),
                }
            ],
        )

    @registry.tool(
        name="undo_dose",
        description="Propose undoing a taken dose from today back to pending.",
        args_model=UndoDoseArgs,
        kind="write",
        allowed_roles=("patient",),
        summariser=_summarise_undo_dose,
        preparer=_prepare_undo_dose,
    )
    async def undo_dose_tool(
        *,
        user_id: str | None = None,
        args: UndoDoseArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id or not args.resolved_dose_log_id:
            raise ValidationError(message="Dose log could not be resolved", error_code="VALIDATION_ERROR")
        med_name = args.resolved_medicine_name or args.medicine_ref
        sched_disp = format_time_12h(args.resolved_scheduled_time or "", language)
        try:
            undone = await get_medicine_service().undo_dose(
                user_id=user_id,
                dose_log_id=args.resolved_dose_log_id,
                now=now,
            )
        except (ValidationError, NotFoundError) as exc:
            return ToolResult(
                message=_friendly_dose_error_message(exc, language),
                items=[],
                metadata={"error_code": exc.error_code},
            )

        en = is_english(language)
        msg = (
            f"Undid {med_name} ({sched_disp}) back to pending."
            if en
            else f"{med_name} ({sched_disp})-এর ডোজটি পূর্বাবস্থায় (বাকি) ফেরানো হয়েছে।"
        )
        return ToolResult(
            message=msg,
            items=[
                {
                    "dose_log_id": undone["id"],
                    "status": undone["status"],
                    "undo_count": undone.get("undo_count", 0),
                }
            ],
        )
