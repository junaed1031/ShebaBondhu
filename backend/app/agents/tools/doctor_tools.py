from typing import Any

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.agents.doctor_match import (
    DEFAULT_SUGGESTION_LIMIT,
    get_doctor_match_service,
    to_chat_doctor_card,
)
from app.agents.medicine_reads import is_english, localize_digits
from app.agents.registry import ToolRegistry, ToolResult
from app.modules.doctor.service import get_doctor_service
from app.modules.doctor.specialties import (
    build_specialty_tool_prompt_lines,
    is_valid_specialty_id,
)
from app.modules.pdf.schemas import ALLOWED_DAYS, DEFAULT_DAYS, MAX_NOTE_LENGTH

MAX_CHAT_DOCTOR_RESULTS = 5


def _build_search_doctors_description() -> str:
    specialty_lines = build_specialty_tool_prompt_lines()
    return (
        "Search verified, active doctors by optional specialty id, city, area, and/or name prefix. "
        "Returns up to 5 matching approved doctors immediately (read-only).\n"
        "IMPORTANT RULES:\n"
        "1. Map the user's words to an exact specialty `id` from the list below. "
        "Pass ONLY that exact `id` in `specialty`.\n"
        "2. Do NOT guess or invent a specialty if the user's request does not clearly match one below; "
        "instead call `reply` to ask which specialty they want.\n"
        "3. Omit any filter (`specialty`, `city`, `area`, `name`) that the user did not specify.\n"
        "Allowed specialties (id, English / Bangla, and aliases):\n"
        f"{specialty_lines}"
    )


class SearchDoctorsArgs(BaseModel):
    """Arguments for the read-only search_doctors agent tool."""

    specialty: str | None = Field(
        default=None,
        description=(
            "Optional canonical specialty id from the allowed list in the tool description. "
            "Never invent an unknown specialty."
        ),
    )
    city: str | None = Field(
        default=None,
        description="Optional city name (e.g. Dhaka, Chattogram).",
    )
    area: str | None = Field(
        default=None,
        description="Optional area or locality (e.g. Dhanmondi, Uttara, Mirpur).",
    )
    name: str | None = Field(
        default=None,
        description="Optional doctor name prefix.",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("specialty", "city", "area", "name", mode="before")
    @classmethod
    def _clean_optional_str(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        return cleaned or None


def _unknown_specialty_message(language: str | None) -> str:
    if is_english(language):
        return (
            "I could not match that to a medical specialty. Which specialty doctor are you looking for "
            "(for example: Medicine, Diabetes & Endocrinology, Cardiology, Pediatrics, or General Physician)?"
        )
    return (
        "আপনি ঠিক কোন বিষয়ের ডাক্তার খুঁজছেন তা বুঝতে পারিনি। অনুগ্রহ করে জানাবেন আপনি কোন বিশেষজ্ঞ ডাক্তার চাচ্ছেন "
        "(যেমন: মেডিসিন, ডায়াবেটিস ও এন্ডোক্রাইনোলজি, হৃদরোগ, শিশুরোগ বা সাধারণ চিকিৎসক)?"
    )


def _no_match_message(language: str | None) -> str:
    if is_english(language):
        return (
            "No verified doctors matched those filters. Would you like me to widen the search "
            "(for example, by removing the area or city filter, or trying another specialty)?"
        )
    return (
        "আপনার দেওয়া তথ্য অনুযায়ী কোনো যাচাইকৃত ডাক্তার পাওয়া যায়নি। "
        "আমি কি এলাকা বা শহরের শর্ত সরিয়ে অথবা অন্য কোনো বিশেষজ্ঞ দিয়ে খুঁজে দেখব?"
    )


def _match_summary_message(count: int, language: str | None) -> str:
    if is_english(language):
        noun = "doctor" if count == 1 else "doctors"
        return f"I found {count} verified {noun}. Please tap a card below to view details."
    count_bn = localize_digits(str(count), "bn")
    return f"আপনার জন্য {count_bn} জন যাচাইকৃত ডাক্তার পাওয়া গেছে। বিস্তারিত দেখতে নিচের কার্ডে ট্যাপ করুন।"


class SuggestDoctorsArgs(BaseModel):
    """Arguments for the read-only suggest_doctors agent tool."""

    city: str | None = Field(
        default=None,
        description="Optional city preference to prioritize nearby doctors (e.g. Dhaka, Chattogram).",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("city", mode="before")
    @classmethod
    def _clean_city(cls, v: Any) -> str | None:
        if v is None:
            return None
        cleaned = str(v).strip()
        return cleaned or None


class GenerateDoctorSummaryArgs(BaseModel):
    """Arguments for the read-only generate_doctor_summary agent tool."""

    days: int = Field(
        default=DEFAULT_DAYS,
        description="Optional summary period in days: 7, 14, or 30 (default 14).",
    )
    note: str | None = Field(
        default=None,
        description="Optional short note for the doctor (max 500 characters).",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("days", mode="before")
    @classmethod
    def _validate_days(cls, v: Any) -> int:
        if v is None or v == "":
            return DEFAULT_DAYS
        if isinstance(v, bool):
            raise ValueError("days must be 7, 14, or 30")
        if isinstance(v, float) and not v.is_integer():
            raise ValueError("days must be 7, 14, or 30")
        try:
            int_val = int(v)
        except (TypeError, ValueError) as exc:
            raise ValueError("days must be 7, 14, or 30") from exc
        if int_val not in ALLOWED_DAYS:
            raise ValueError("days must be 7, 14, or 30")
        return int_val

    @field_validator("note", mode="before")
    @classmethod
    def _validate_note(cls, v: Any) -> str | None:
        if v is None:
            return None
        if not isinstance(v, str):
            raise ValueError("note must be a string")
        cleaned = v.strip()
        if not cleaned:
            return None
        if len(cleaned) > MAX_NOTE_LENGTH:
            raise ValueError(f"note must be at most {MAX_NOTE_LENGTH} characters")
        return cleaned


def _suggest_summary_message(count: int, language: str | None) -> str:
    if is_english(language):
        if count == 0:
            return (
                "I could not find any verified doctors matching right now. "
                "Please try the doctor search tab to browse all doctors."
            )
        noun = "doctor" if count == 1 else "doctors"
        return (
            f"Here are {count} verified {noun} you may consider. "
            "Each card shows a short plain reason."
        )
    if count == 0:
        return (
            "এই মুহূর্তে মিল পাওয়া যায় এমন কোনো যাচাইকৃত ডাক্তার পাওয়া যায়নি। "
            "অনুগ্রহ করে ডাক্তার খোঁজার ট্যাব থেকে সব ডাক্তার দেখুন।"
        )
    count_bn = localize_digits(str(count), "bn")
    return (
        f"আপনার জন্য {count_bn} জন যাচাইকৃত ডাক্তারের তালিকা নিচে দেওয়া হলো। "
        "প্রতিটি কার্ডে সংক্ষিপ্ত কারণ দেখানো আছে।"
    )


def _doctor_summary_action_message(days: int, language: str | None) -> str:
    if is_english(language):
        return (
            f"Your health summary PDF for the last {days} days is ready to open. "
            "Tap the button below to download it."
        )
    days_bn = localize_digits(str(days), "bn")
    return (
        f"গত {days_bn} দিনের আপনার স্বাস্থ্য সারাংশ পিডিএফ খুলতে প্রস্তুত। "
        "ডাউনলোড করতে নিচের বাটনে ট্যাপ করুন।"
    )


def register_doctor_tools(registry: ToolRegistry) -> None:
    """Register read-only doctor search tools onto the shared ToolRegistry."""

    @registry.tool(
        name="search_doctors",
        description=_build_search_doctors_description(),
        args_model=SearchDoctorsArgs,
        kind="read",
        allowed_roles=("patient",),
    )
    async def search_doctors_tool(
        *,
        user_id: str | None = None,
        args: SearchDoctorsArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if args.specialty is not None and not is_valid_specialty_id(args.specialty):
            return ToolResult(
                message=_unknown_specialty_message(language),
                items=[],
                metadata={
                    "doctor_results": [],
                    "reason_code": "unknown_specialty",
                    "agent": "doctor",
                },
            )

        res = await get_doctor_service().search_doctors(
            specialty=args.specialty,
            city=args.city,
            area=args.area,
            name=args.name,
            limit=MAX_CHAT_DOCTOR_RESULTS,
            language=language,
        )
        doctors = list(res.get("doctors") or [])[:MAX_CHAT_DOCTOR_RESULTS]

        doctor_cards: list[dict[str, Any]] = [
            {
                "id": str(doc.get("id") or ""),
                "name": str(doc.get("name") or ""),
                "specialty": doc.get("specialty_name") or doc.get("specialty"),
                "specialty_id": doc.get("specialty"),
                "area": doc.get("area"),
                "city": doc.get("city"),
                "fee": doc.get("consultation_fee"),
            }
            for doc in doctors
        ]

        if not doctor_cards:
            return ToolResult(
                message=_no_match_message(language),
                items=[],
                metadata={
                    "doctor_results": [],
                    "reason_code": "no_doctors_found",
                    "agent": "doctor",
                },
            )

        return ToolResult(
            message=_match_summary_message(len(doctor_cards), language),
            items=doctor_cards,
            metadata={
                "doctor_results": doctor_cards,
                "reason_code": "search_doctors",
                "agent": "doctor",
            },
        )

    @registry.tool(
        name="suggest_doctors",
        description=(
            "Suggest up to 5 verified, active doctors based deterministically on the patient's "
            "latest triage reason code, recorded profile conditions, and city (read-only, no confirmation needed). "
            "Use this when the patient says 'I need a doctor' or 'which doctor should I see' without naming a specific specialty."
        ),
        args_model=SuggestDoctorsArgs,
        kind="read",
        allowed_roles=("patient",),
    )
    async def suggest_doctors_tool(
        *,
        user_id: str | None = None,
        args: SuggestDoctorsArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        if not user_id:
            raise ValueError("user_id is required")
        res = await get_doctor_match_service().suggest_for_patient(
            user_id=user_id,
            city_override=args.city,
            limit=DEFAULT_SUGGESTION_LIMIT,
            language=language,
        )
        raw_suggestions = list(res.get("suggestions") or [])[:DEFAULT_SUGGESTION_LIMIT]
        doctor_cards = [to_chat_doctor_card(doc) for doc in raw_suggestions]

        return ToolResult(
            message=_suggest_summary_message(len(doctor_cards), language),
            items=doctor_cards,
            metadata={
                "doctor_results": doctor_cards,
                "reason_code": "suggest_doctors",
                "agent": "doctor",
            },
        )

    @registry.tool(
        name="generate_doctor_summary",
        description=(
            "Prepare an action for the app to open and download the patient's doctor summary PDF "
            "(read-only; changes no data and requires no confirmation). "
            "Use this when the patient asks to make a summary for their doctor."
        ),
        args_model=GenerateDoctorSummaryArgs,
        kind="read",
        allowed_roles=("patient",),
    )
    async def generate_doctor_summary_tool(
        *,
        user_id: str | None = None,
        args: GenerateDoctorSummaryArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        action: dict[str, Any] = {
            "type": "open_summary_pdf",
            "days": args.days,
            "note": args.note,
        }
        return ToolResult(
            message=_doctor_summary_action_message(args.days, language),
            items=[action],
            metadata={
                "action": action,
                "reason_code": "generate_doctor_summary",
                "agent": "doctor",
            },
        )
