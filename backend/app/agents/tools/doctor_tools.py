from typing import Any

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.agents.medicine_reads import is_english, localize_digits
from app.agents.registry import ToolRegistry, ToolResult
from app.modules.doctor.service import get_doctor_service
from app.modules.doctor.specialties import (
    build_specialty_tool_prompt_lines,
    is_valid_specialty_id,
)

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
