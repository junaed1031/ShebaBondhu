import math
import re
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.agents.medicine_reads import (
    format_datetime_12h,
    format_latest_readings,
    is_english,
    localize_digits,
)
from app.agents.registry import (
    CardField,
    ConfirmationCard,
    PrepareWriteResult,
    ToolRegistry,
    ToolResult,
)
from app.agents.safety_rules import convert_bangla_digits
from app.core.datetime_utils import now_dhaka, to_iso_dhaka
from app.core.errors import ValidationError
from app.modules.readings.schemas import ReadingCreate
from app.modules.readings.service import (
    BP_DIASTOLIC_MAX,
    BP_DIASTOLIC_MIN,
    BP_SYSTOLIC_MAX,
    BP_SYSTOLIC_MIN,
    _normalize_now,
    get_reading_service,
)
from app.modules.readings.units import SUGAR_RANGES, SUGAR_UNITS


def _normalize_sugar_unit(raw: Any) -> Any:
    if raw is None:
        return None
    s = str(raw).strip()
    if not s:
        return None
    compact = re.sub(r"[\s/]+", "", s.lower())
    if compact in ("mmoll", "mmol"):
        return "mmol/L"
    if compact in ("mgdl",):
        return "mg/dL"
    if compact in ("mmhg",):
        return "mmHg"
    return s


class RecordReadingArgs(BaseModel):
    """Arguments for staging a sugar or blood pressure reading."""

    type: Literal["sugar", "bp"] = Field(
        ...,
        description="Reading type: 'sugar' or 'bp'.",
    )
    value: float | None = Field(
        default=None,
        description="Blood sugar numeric value (required for sugar).",
    )
    unit: str | None = Field(
        default=None,
        description="Sugar unit: 'mg/dL' or 'mmol/L' (required for sugar; omit if user didn't state unit).",
    )
    systolic: int | None = Field(
        default=None,
        description="Systolic blood pressure in mmHg (required for bp).",
    )
    diastolic: int | None = Field(
        default=None,
        description="Diastolic blood pressure in mmHg (required for bp).",
    )
    context: Literal["fasting", "after_meal", "random"] | None = Field(
        default=None,
        description="Optional sugar context: 'fasting', 'after_meal', or 'random'.",
    )
    measured_at: str | None = Field(
        default=None,
        description="Optional ISO 8601 timestamp when measured.",
    )
    notes: str | None = Field(
        default=None,
        description="Optional note stated by the user.",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("type", mode="before")
    @classmethod
    def _norm_type(cls, v: Any) -> Any:
        if isinstance(v, str):
            norm = v.strip().lower()
            if norm in ("blood_pressure", "blood pressure"):
                return "bp"
            if norm in ("blood_sugar", "blood sugar", "glucose"):
                return "sugar"
            return norm
        return v

    @field_validator("unit", mode="before")
    @classmethod
    def _norm_unit(cls, v: Any) -> Any:
        return _normalize_sugar_unit(v)

    @field_validator("value", mode="before")
    @classmethod
    def _norm_value(cls, v: Any) -> Any:
        if v is None:
            return None
        if isinstance(v, bool):
            raise ValueError("value must be a number")
        if isinstance(v, str):
            v = convert_bangla_digits(v).strip()
            if not v:
                return None
            v = float(v)
        if isinstance(v, (int, float)) and not math.isfinite(float(v)):
            raise ValueError("value must be finite")
        return v

    @field_validator("systolic", "diastolic", mode="before")
    @classmethod
    def _norm_bp_int(cls, v: Any) -> Any:
        if v is None:
            return None
        if isinstance(v, bool):
            raise ValueError("BP value must be an integer")
        if isinstance(v, str):
            v = convert_bangla_digits(v).strip()
            if not v:
                return None
            v = float(v)
        if isinstance(v, float):
            if not math.isfinite(v) or not v.is_integer():
                raise ValueError("BP value must be a whole number")
            return int(v)
        return v

    @field_validator("context", mode="before")
    @classmethod
    def _norm_context(cls, v: Any) -> Any:
        if v is None:
            return None
        if isinstance(v, str):
            s = v.strip().lower().replace(" ", "_")
            return s or None
        return v

    @field_validator("measured_at", "notes", mode="before")
    @classmethod
    def _clean_opt_str(cls, v: Any) -> str | None:
        if v is None:
            return None
        s = str(v).strip()
        return s or None


def _context_label(context: str, language: str | None) -> str:
    if is_english(language):
        return {
            "fasting": "Fasting",
            "after_meal": "After meal",
            "random": "Random",
        }.get(context, context)
    return {
        "fasting": "খালি পেটে",
        "after_meal": "খাওয়ার পরে",
        "random": "যেকোনো সময়",
    }.get(context, context)


def _summarise_record_reading(args: RecordReadingArgs, language: str) -> ConfirmationCard:
    en = is_english(language)
    if args.type == "sugar":
        val_str = localize_digits(str(args.value), language)
        fields = [
            CardField(
                label="Type" if en else "ধরন",
                value="Blood Sugar" if en else "ব্লাড সুগার",
            ),
            CardField(
                label="Value" if en else "মান",
                value=f"{val_str} {args.unit or ''}".strip(),
            ),
        ]
        if args.context:
            fields.append(
                CardField(
                    label="Context" if en else "অবস্থা",
                    value=_context_label(args.context, language),
                )
            )
    else:
        sys_str = localize_digits(str(args.systolic), language)
        dia_str = localize_digits(str(args.diastolic), language)
        fields = [
            CardField(
                label="Type" if en else "ধরন",
                value="Blood Pressure" if en else "রক্তচাপ (BP)",
            ),
            CardField(
                label="Reading" if en else "মান",
                value=f"{sys_str}/{dia_str} mmHg",
            ),
        ]

    if args.measured_at:
        fields.append(
            CardField(
                label="Measured at" if en else "পরিমাপের সময়",
                value=format_datetime_12h(args.measured_at, language=language),
            )
        )
    if args.notes:
        fields.append(
            CardField(label="Notes" if en else "নোট", value=args.notes)
        )

    return ConfirmationCard(
        title="Record Health Reading" if en else "স্বাস্থ্য রিডিং সংরক্ষণ",
        fields=fields,
        warnings=[],
    )


def _clarification_for_reading_error(
    args: RecordReadingArgs, exc: ValidationError, language: str | None
) -> str:
    en = is_english(language)
    field = (exc.details or {}).get("field")
    if args.type == "sugar" and field == "unit":
        return (
            "Was your blood sugar measured in mmol/L or mg/dL?"
            if en
            else "আপনার সুগারের মানটি কি mmol/L নাকি mg/dL এককে মাপা হয়েছে?"
        )
    if args.type == "sugar" and field == "value":
        if args.unit in SUGAR_UNITS:
            min_v, max_v = SUGAR_RANGES[args.unit]
            return (
                f"Please check the sugar value ({min_v}-{max_v} {args.unit}). What was the exact reading?"
                if en
                else f"সুগারের মানটি ({localize_digits(str(min_v), 'bn')}–{localize_digits(str(max_v), 'bn')} {args.unit}) যাচাই করুন। সঠিক মানটি কত ছিল?"
            )
    if args.type == "bp" and field in ("systolic", "diastolic"):
        return (
            f"Please check the blood pressure reading (systolic {BP_SYSTOLIC_MIN}-{BP_SYSTOLIC_MAX}, "
            f"diastolic {BP_DIASTOLIC_MIN}-{BP_DIASTOLIC_MAX}, systolic greater than diastolic)."
            if en
            else "অনুগ্রহ করে রক্তচাপের সঠিক মানটি বলুন (উপরের ও নিচের সংখ্যা দুটোই)।"
        )
    if field == "measured_at":
        return (
            "Please check the measurement time (it must be within the last 30 days and not in the future)."
            if en
            else "পরিমাপের সময়টি সঠিক নয় (গত ৩০ দিনের মধ্যে হতে হবে এবং ভবিষ্যতের হতে পারবে না)। সঠিক সময়টি বলুন।"
        )
    return (
        "Some reading details are missing or invalid. Could you please repeat the exact reading?"
        if en
        else "রিডিংয়ের কিছু তথ্য অসম্পূর্ণ বা সঠিক নয়। অনুগ্রহ করে সঠিক মানটি আবার বলবেন?"
    )


async def _prepare_record_reading(
    *,
    user_id: str | None,
    args: RecordReadingArgs,
    language: str = "bn",
    now: Any = None,
) -> PrepareWriteResult:
    now_dt = _normalize_now(now)
    now_iso = to_iso_dhaka(now_dt)
    svc = get_reading_service()
    payload = ReadingCreate(
        type=args.type,
        value=args.value,
        unit=args.unit,
        systolic=args.systolic,
        diastolic=args.diastolic,
        context=args.context,
        measured_at=args.measured_at,
        notes=args.notes,
    )
    try:
        measured_dt = svc._parse_and_validate_measured_at(payload.measured_at, now_dt)
        measured_iso = to_iso_dhaka(measured_dt)
        if args.type == "sugar":
            svc._build_sugar_doc(
                data=payload,
                measured_at_iso=measured_iso,
                now_iso=now_iso,
                notes=args.notes,
            )
        else:
            svc._build_bp_doc(
                data=payload,
                measured_at_iso=measured_iso,
                now_iso=now_iso,
                notes=args.notes,
            )
    except ValidationError as exc:
        return PrepareWriteResult(
            clarifying_question=_clarification_for_reading_error(args, exc, language),
            reason_code="invalid_reading_args",
        )

    return PrepareWriteResult(
        args=args,
        card=_summarise_record_reading(args, language),
    )


class GetLatestReadingsArgs(BaseModel):
    """Arguments for fetching the patient's recent sugar or BP readings."""

    type: Literal["sugar", "bp"] | None = Field(
        default=None,
        description="Optional filter: 'sugar' or 'bp'. Omit for both.",
    )
    days: int = Field(
        default=7,
        ge=1,
        le=90,
        description="Number of days to look back (1-90, default 7).",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("type", mode="before")
    @classmethod
    def _norm_type(cls, v: Any) -> Any:
        if v is None:
            return None
        if isinstance(v, str):
            norm = v.strip().lower()
            if not norm:
                return None
            if norm in ("blood_pressure", "blood pressure"):
                return "bp"
            if norm in ("blood_sugar", "blood sugar", "glucose"):
                return "sugar"
            return norm
        return v


def register_reading_tools(registry: ToolRegistry) -> None:
    """Register health reading tools (record_reading, get_latest_readings)."""

    @registry.tool(
        name="get_latest_readings",
        description="Get the patient's recent blood sugar and/or blood pressure readings.",
        args_model=GetLatestReadingsArgs,
        kind="read",
        allowed_roles=("patient",),
    )
    async def get_latest_readings_tool(
        *,
        user_id: str | None = None,
        args: GetLatestReadingsArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            return ToolResult(message="")
        now_dt = _normalize_now(now)
        res = await get_reading_service().list_readings(
            user_id=user_id,
            reading_type=args.type,
            days=args.days,
            now=now_dt,
        )
        return ToolResult(
            message=format_latest_readings(
                res, reading_type=args.type, language=language
            )
        )

    @registry.tool(
        name="record_reading",
        description="Propose recording a blood sugar or blood pressure reading. For sugar, include unit ('mg/dL' or 'mmol/L') only if stated.",
        args_model=RecordReadingArgs,
        kind="write",
        allowed_roles=("patient",),
        summariser=_summarise_record_reading,
        preparer=_prepare_record_reading,
    )
    async def record_reading_tool(
        *,
        user_id: str | None = None,
        args: RecordReadingArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            raise ValidationError(message="User ID required", error_code="VALIDATION_ERROR")
        now_dt = _normalize_now(now) if now is not None else now_dhaka()
        payload = ReadingCreate(
            type=args.type,
            value=args.value,
            unit=args.unit,
            systolic=args.systolic,
            diastolic=args.diastolic,
            context=args.context,
            measured_at=args.measured_at,
            notes=args.notes,
        )
        created = await get_reading_service().create_reading(
            user_id=user_id,
            data=payload,
            now=now_dt,
        )

        en = is_english(language)
        if created.get("type") == "sugar":
            val_disp = localize_digits(str(created.get("value")), language)
            unit = str(created.get("unit") or "")
            msg = (
                f"Recorded blood sugar: {val_disp} {unit}."
                if en
                else f"ব্লাড সুগার ({val_disp} {unit}) সংরক্ষণ করা হয়েছে।"
            )
        else:
            sys_disp = localize_digits(str(created.get("systolic")), language)
            dia_disp = localize_digits(str(created.get("diastolic")), language)
            msg = (
                f"Recorded blood pressure: {sys_disp}/{dia_disp} mmHg."
                if en
                else f"রক্তচাপ ({sys_disp}/{dia_disp} mmHg) সংরক্ষণ করা হয়েছে।"
            )

        severity = str(created.get("severity") or "green")
        if severity == "red":
            emergency_note = (
                " This reading is critically abnormal. Please call 999 or go to the nearest hospital immediately."
                if en
                else " এই রিডিংটি জরুরি মাত্রায় আছে। অনুগ্রহ করে অবিলম্বে 999-এ কল করুন অথবা নিকটস্থ হাসপাতালে যান।"
            )
            msg = f"{msg}{emergency_note}"

        return ToolResult(
            message=msg,
            items=[
                {
                    "reading_id": created["id"],
                    "type": created["type"],
                    "severity": severity,
                }
            ],
            severity=severity,
            show_emergency_actions=bool(created.get("show_emergency_actions", False)),
            guardian_notified=bool(created.get("guardian_notified", False)),
            has_guardians=bool(created.get("has_guardians", False)),
        )
