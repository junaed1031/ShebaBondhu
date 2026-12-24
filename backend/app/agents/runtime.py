from contextlib import contextmanager
import contextvars
from dataclasses import dataclass
from datetime import datetime
import logging
import re
import time
from typing import Any, Iterator

from pydantic import ValidationError as PydanticValidationError

from app.agents.base import AgentInput, AgentOutput
from app.agents.llm.base import LLMProvider, TokenUsage
from app.agents.llm.factory import get_llm_provider
from app.agents.prompts.orchestrator_prompt import (
    delimit_user_message,
    get_system_prompt,
)
from app.agents.prompts.triage_prompt import get_triage_system_prompt
from app.agents.registry import (
    FORBIDDEN_LLM_ARG_FIELDS,
    ConfirmationCard,
    ReplyArgs,
    ToolDefinition,
    ToolRegistry,
    ToolResult,
    build_confirmation_card,
    combine_confirmation_cards,
    get_internal_arg_fields,
    get_tool_registry,
)
from app.agents.safety_rules import RuleEvaluation, max_severity
from app.agents.triage_messages import (
    SELF_HARM_MESSAGE_BILINGUAL,
    get_llm_fallback_message,
)
from app.core.config import get_settings
from app.core.errors import LLMNotConfiguredError

logger = logging.getLogger(__name__)

MAX_HISTORY_MESSAGES = 10
MAX_WRITE_ITEMS_PER_ACTION = 5
MAX_READ_TOOL_CALLS = 3
PENDING_ACTION_TTL_MINUTES = 10

MEDICINE_TOOL_NAMES = frozenset(
    {
        "get_today_doses",
        "list_medicines",
        "check_interactions",
        "add_medicine",
        "update_medicine",
        "deactivate_medicine",
        "mark_dose_taken",
        "undo_dose",
    }
)

DOCTOR_TOOL_NAMES = frozenset(
    {
        "search_doctors",
        "suggest_doctors",
        "generate_doctor_summary",
        "request_appointment",
        "list_appointments",
    }
)

_REASON_CODE_SANITIZE_RE = re.compile(r"[^a-z0-9_]+")
_TOOL_NAME_LOG_SANITIZE_RE = re.compile(r"[^a-zA-Z0-9_.-]+")


@dataclass(frozen=True)
class ExecutionIdentity:
    """Server-side authenticated caller identity injected outside AgentInput."""

    user_id: str | None = None
    role: str = "patient"
    now: datetime | None = None
    session_id: str | None = None


_execution_identity_ctx: contextvars.ContextVar[ExecutionIdentity] = (
    contextvars.ContextVar(
        "agent_execution_identity",
        default=ExecutionIdentity(),
    )
)


@contextmanager
def use_execution_identity(
    *,
    user_id: str | None,
    role: str = "patient",
    now: datetime | None = None,
    session_id: str | None = None,
) -> Iterator[None]:
    """Bind authenticated server-side caller identity for the duration of a turn."""
    token = _execution_identity_ctx.set(
        ExecutionIdentity(user_id=user_id, role=role, now=now, session_id=session_id)
    )
    try:
        yield
    finally:
        _execution_identity_ctx.reset(token)


def get_execution_identity() -> ExecutionIdentity:
    return _execution_identity_ctx.get()


@dataclass
class PendingActionProposal:
    """Validated write proposal staged by the runtime for user confirmation."""

    tool: str
    args: dict[str, Any]
    items: list[dict[str, Any]]
    card: dict[str, Any]


def combine_severity(rule_severity: str, llm_severity: str) -> str:
    """Return the highest severity; LLM can raise but never lower a rule result."""
    return max_severity(rule_severity, llm_severity)


def sanitize_reason_code(raw: Any, default: str = "general_guidance") -> str:
    if not isinstance(raw, str):
        return default
    cleaned = _REASON_CODE_SANITIZE_RE.sub("_", raw.strip().lower()).strip("_")
    if not cleaned:
        return default
    return cleaned[:64]


def _sanitize_tool_name_for_log(raw: Any) -> str:
    if not isinstance(raw, str):
        return "unknown"
    cleaned = _TOOL_NAME_LOG_SANITIZE_RE.sub("_", raw.strip()).strip("_")
    return (cleaned or "unknown")[:48]


def strip_forbidden_args(
    raw_args: Any,
    extra_forbidden: frozenset[str] | tuple[str, ...] = (),
) -> dict[str, Any]:
    """Never allow user_id / uid or internal resolved fields supplied by the LLM."""
    if not isinstance(raw_args, dict):
        return {}
    blocked = FORBIDDEN_LLM_ARG_FIELDS | frozenset(extra_forbidden)
    return {k: v for k, v in raw_args.items() if k not in blocked}


def merge_usage(u1: TokenUsage | None, u2: TokenUsage | None) -> TokenUsage | None:
    if u1 is None:
        return u2
    if u2 is None:
        return u1

    def _add(a: int | None, b: int | None) -> int | None:
        if a is None and b is None:
            return None
        return (a or 0) + (b or 0)

    return TokenUsage(
        prompt_tokens=_add(u1.prompt_tokens, u2.prompt_tokens),
        completion_tokens=_add(u1.completion_tokens, u2.completion_tokens),
        total_tokens=_add(u1.total_tokens, u2.total_tokens),
    )


def build_llm_messages(input: AgentInput) -> list[dict[str, str]]:
    """Build sanitized, PII-free chronological chat messages for the LLM."""
    recent_history = input.history[-MAX_HISTORY_MESSAGES:]
    llm_messages: list[dict[str, str]] = []
    for msg in recent_history:
        role = "assistant" if msg.get("role") == "assistant" else "user"
        raw_content = str(msg.get("content") or "")
        content = delimit_user_message(raw_content) if role == "user" else raw_content
        llm_messages.append({"role": role, "content": content})

    llm_messages.append(
        {
            "role": "user",
            "content": delimit_user_message(input.message),
        }
    )
    return llm_messages


def _clarifying_question(language: str, reason: str) -> str:
    is_en = isinstance(language, str) and language.strip().lower() == "en"
    if reason == "unknown_tool":
        if is_en:
            return (
                "I cannot complete that action directly right now. "
                "Could you tell me what you would like to ask or record in simple words?"
            )
        return (
            "আমি এই কাজটি এখন সরাসরি করতে পারছি না। "
            "আপনি কী জানতে বা সংরক্ষণ করতে চান, অনুগ্রহ করে আরেকটু সহজভাবে বলবেন?"
        )
    if is_en:
        return (
            "Some details are missing or unclear for this request. "
            "Could you please clarify the exact details?"
        )
    return (
        "এই অনুরোধটির জন্য কিছু তথ্য অস্পষ্ট বা অসম্পূর্ণ আছে। "
        "অনুগ্রহ করে সঠিক তথ্যগুলো আরেকটু স্পষ্ট করে বলবেন?"
    )


def _default_confirm_prompt(language: str) -> str:
    if isinstance(language, str) and language.strip().lower() == "en":
        return "Please review the details below and confirm if you would like me to save this."
    return "অনুগ্রহ করে নিচের তথ্যগুলো দেখে নিশ্চিত করুন, আমি কি এটি সংরক্ষণ করব?"


def _mixed_write_tools_note(language: str) -> str:
    if isinstance(language, str) and language.strip().lower() == "en":
        return "I prepared the first change below. Please send any other changes in a separate message."
    return "আমি নিচে প্রথম পরিবর্তনটি প্রস্তুত করেছি। অন্য পরিবর্তনগুলোর জন্য অনুগ্রহ করে আলাদা একটি বার্তা পাঠান।"


def _write_overflow_note(language: str) -> str:
    if isinstance(language, str) and language.strip().lower() == "en":
        return "Only the first 5 items were included in this confirmation."
    return "এই নিশ্চয়তায় কেবল প্রথম ৫টি আইটেম অন্তর্ভুক্ত করা হয়েছে।"


def _read_overflow_note(language: str) -> str:
    if isinstance(language, str) and language.strip().lower() == "en":
        return "Only the first 3 queries were processed."
    return "কেবল প্রথম ৩টি তথ্য অনুসন্ধান সম্পন্ন করা হয়েছে।"


class AgentRuntime:
    """
    Single-call tool-calling runtime (Slice 4.4):
    - Uses LLMProvider.generate_with_tools(mode="ANY", automatic_function_calling disabled).
    - Reply tool replaces old JSON-schema call.
    - Read tools execute immediately via service-backed executors (max 3 calls).
    - Write tools never execute directly; validates up to 5 calls of the same tool and
      stages ONE PendingActionProposal with a localized ConfirmationCard.
    - Unknown tools or invalid args turn into a friendly clarifying question.
    - Missing/invalid reply falls back to ONE plain-text retry, then safe fallback message.
    """

    def __init__(
        self,
        llm_provider: LLMProvider | None = None,
        registry: ToolRegistry | None = None,
    ) -> None:
        self._llm_provider = llm_provider
        self._registry = registry

    def _resolve_provider(self) -> LLMProvider:
        if self._llm_provider is not None:
            return self._llm_provider
        return get_llm_provider()

    def _resolve_registry(self) -> ToolRegistry:
        if self._registry is not None:
            return self._registry
        return get_tool_registry()

    def ensure_configured(self) -> None:
        self._resolve_provider()

    def _resolve_agent_for_reply(
        self, severity: str, rule_eval: RuleEvaluation
    ) -> str:
        if severity in ("yellow", "red") or bool(rule_eval.rule_ids) or rule_eval.matched_symptoms:
            return "triage"
        return "general"

    def _build_output(
        self,
        *,
        response_text: str,
        severity: str,
        reason_code: str,
        notify_guardian: bool,
        rule_eval: RuleEvaluation,
        usage: TokenUsage | None = None,
        extra_metadata: dict[str, Any] | None = None,
        agent: str | None = None,
        suggested_action: str | None = None,
    ) -> AgentOutput:
        resolved_agent = agent or self._resolve_agent_for_reply(severity, rule_eval)
        meta: dict[str, Any] = {
            "reason_code": reason_code,
            "agent": resolved_agent,
            "suggested_action": suggested_action,
            "show_emergency_actions": severity == "red",
            "suggest_doctor": severity == "yellow",
            "notify_guardian": notify_guardian,
            "rule_ids": list(rule_eval.rule_ids),
        }
        if extra_metadata:
            meta.update(extra_metadata)
        return AgentOutput(
            response_text=response_text,
            severity=severity,
            events=[],
            metadata=meta,
            usage=usage,
        )

    async def _plain_text_retry(
        self,
        *,
        provider: LLMProvider,
        input: AgentInput,
        llm_messages: list[dict[str, str]],
        rule_eval: RuleEvaluation,
        initial_usage: TokenUsage | None,
        total_start: float,
        llm_start: float,
    ) -> AgentOutput:
        settings = get_settings()
        plain_prompt = get_system_prompt(input.language)
        try:
            retry_response = await provider.generate(
                system_prompt=plain_prompt,
                messages=llm_messages,
                max_output_tokens=settings.LLM_MAX_TOKENS_PER_REQUEST,
            )
            combined_usage = merge_usage(initial_usage, retry_response.usage)
            reason_code = (
                rule_eval.reason_code
                if rule_eval.rule_ids
                else "rule_fallback_invalid_tool_call"
            )
            llm_duration_ms = (time.perf_counter() - llm_start) * 1000
            total_duration_ms = (time.perf_counter() - total_start) * 1000
            logger.info(
                "Triage completed: rule_ids=%s severity=%s tool_names=%s "
                "rule_duration_ms=%.2f llm_duration_ms=%.2f total_duration_ms=%.2f",
                rule_eval.rule_ids,
                rule_eval.severity,
                ["plain_text_retry"],
                rule_eval.duration_ms,
                llm_duration_ms,
                total_duration_ms,
            )
            return self._build_output(
                response_text=retry_response.text,
                severity=rule_eval.severity,
                reason_code=reason_code,
                notify_guardian=rule_eval.notify_guardian,
                rule_eval=rule_eval,
                usage=combined_usage,
            )
        except LLMNotConfiguredError:
            raise
        except Exception as exc:
            llm_duration_ms = (time.perf_counter() - llm_start) * 1000
            total_duration_ms = (time.perf_counter() - total_start) * 1000
            logger.warning(
                "Triage plain-text retry failed: rule_ids=%s severity=%s error_type=%s "
                "rule_duration_ms=%.2f llm_duration_ms=%.2f total_duration_ms=%.2f",
                rule_eval.rule_ids,
                rule_eval.severity,
                type(exc).__name__,
                rule_eval.duration_ms,
                llm_duration_ms,
                total_duration_ms,
            )
            reason_code = (
                rule_eval.reason_code if rule_eval.rule_ids else "llm_unavailable"
            )
            return self._build_output(
                response_text=get_llm_fallback_message(input.language),
                severity=rule_eval.severity,
                reason_code=reason_code,
                notify_guardian=rule_eval.notify_guardian,
                rule_eval=rule_eval,
                usage=initial_usage,
            )

    def _resolve_reply_fields(
        self,
        *,
        reply_args: ReplyArgs,
        rule_eval: RuleEvaluation,
    ) -> tuple[str, str, str, bool]:
        """Apply rule floor and self_harm override on top of a validated ReplyArgs."""
        final_sev = combine_severity(rule_eval.severity, reply_args.severity)
        llm_reason = sanitize_reason_code(reply_args.reason_code)

        if llm_reason == "self_harm":
            return (
                "red",
                SELF_HARM_MESSAGE_BILINGUAL,
                "self_harm",
                False,
            )

        if (
            rule_eval.rule_ids
            and final_sev == rule_eval.severity
            and rule_eval.severity != reply_args.severity
        ):
            final_reason = rule_eval.reason_code
        else:
            final_reason = llm_reason

        notify_guardian = (
            rule_eval.notify_guardian
            if rule_eval.rule_ids
            else (final_sev == "red")
        )
        return final_sev, reply_args.text, final_reason, notify_guardian

    async def run_llm_turn(
        self,
        input: AgentInput,
        rule_eval: RuleEvaluation,
        *,
        role: str | None = None,
        user_id: str | None = None,
        now: datetime | None = None,
        total_start: float | None = None,
    ) -> AgentOutput:
        t_start = total_start if total_start is not None else time.perf_counter()
        identity = get_execution_identity()
        eff_role = role or identity.role or "patient"
        eff_user_id = user_id if user_id is not None else identity.user_id
        eff_now = now if now is not None else identity.now
        eff_session_id = identity.session_id or input.conversation_id

        provider = self._resolve_provider()
        registry = self._resolve_registry()
        settings = get_settings()

        declarations = registry.get_declarations(eff_role)
        llm_messages = build_llm_messages(input)
        triage_prompt = get_triage_system_prompt(input.language, now=eff_now)

        llm_start = time.perf_counter()
        try:
            llm_response = await provider.generate_with_tools(
                system_prompt=triage_prompt,
                messages=llm_messages,
                tools=declarations,
                mode="ANY",
                max_output_tokens=settings.LLM_MAX_TOKENS_PER_REQUEST,
            )
        except LLMNotConfiguredError:
            raise
        except Exception as exc:
            llm_duration_ms = (time.perf_counter() - llm_start) * 1000
            total_duration_ms = (time.perf_counter() - t_start) * 1000
            logger.warning(
                "Triage LLM unavailable: rule_ids=%s severity=%s error_type=%s "
                "rule_duration_ms=%.2f llm_duration_ms=%.2f total_duration_ms=%.2f",
                rule_eval.rule_ids,
                rule_eval.severity,
                type(exc).__name__,
                rule_eval.duration_ms,
                llm_duration_ms,
                total_duration_ms,
            )
            reason_code = (
                rule_eval.reason_code if rule_eval.rule_ids else "llm_unavailable"
            )
            return self._build_output(
                response_text=get_llm_fallback_message(input.language),
                severity=rule_eval.severity,
                reason_code=reason_code,
                notify_guardian=rule_eval.notify_guardian,
                rule_eval=rule_eval,
                usage=None,
            )

        raw_calls = list(llm_response.tool_calls or [])
        if not raw_calls:
            logger.warning(
                "LLM returned no tool calls; retrying once in plain text: "
                "rule_ids=%s rule_severity=%s",
                rule_eval.rule_ids,
                rule_eval.severity,
            )
            return await self._plain_text_retry(
                provider=provider,
                input=input,
                llm_messages=llm_messages,
                rule_eval=rule_eval,
                initial_usage=llm_response.usage,
                total_start=t_start,
                llm_start=llm_start,
            )

        # Reject any unknown or disallowed tool call immediately without executing anything.
        resolved_calls: list[tuple[ToolDefinition, dict[str, Any]]] = []
        for call in raw_calls:
            raw_name = call.get("name") if isinstance(call, dict) else None
            tool_def = registry.get(raw_name) if isinstance(raw_name, str) else None
            if tool_def is None or eff_role not in tool_def.allowed_roles:
                safe_name = _sanitize_tool_name_for_log(raw_name)
                llm_duration_ms = (time.perf_counter() - llm_start) * 1000
                total_duration_ms = (time.perf_counter() - t_start) * 1000
                logger.warning(
                    "Rejected unknown or unauthorized tool call: tool_name=%s role=%s "
                    "rule_ids=%s severity=%s llm_duration_ms=%.2f total_duration_ms=%.2f",
                    safe_name,
                    eff_role,
                    rule_eval.rule_ids,
                    rule_eval.severity,
                    llm_duration_ms,
                    total_duration_ms,
                )
                return self._build_output(
                    response_text=_clarifying_question(input.language, "unknown_tool"),
                    severity=rule_eval.severity,
                    reason_code="unknown_tool_rejected",
                    notify_guardian=rule_eval.notify_guardian,
                    rule_eval=rule_eval,
                    usage=llm_response.usage,
                )
            cleaned_args = strip_forbidden_args(call.get("args"))
            resolved_calls.append((tool_def, cleaned_args))

        reply_calls = [item for item in resolved_calls if item[0].name == "reply"]
        read_calls = [
            item
            for item in resolved_calls
            if item[0].name != "reply" and item[0].kind == "read"
        ]
        write_calls = [
            item for item in resolved_calls if item[0].kind == "write"
        ]

        # 1. Write calls: stage ONE pending action (up to 5 calls of the first write tool).
        if write_calls:
            primary_tool, _ = write_calls[0]
            has_mixed = any(td.name != primary_tool.name for td, _ in write_calls)
            same_tool_calls = [
                (td, args) for td, args in write_calls if td.name == primary_tool.name
            ]
            has_overflow = len(same_tool_calls) > MAX_WRITE_ITEMS_PER_ACTION
            kept_calls = same_tool_calls[:MAX_WRITE_ITEMS_PER_ACTION]

            internal_fields = get_internal_arg_fields(primary_tool.args_model)
            validated_items = []
            prepared_cards: list[ConfirmationCard] = []
            for _, raw_cleaned_args in kept_calls:
                cleaned_args = strip_forbidden_args(
                    raw_cleaned_args, extra_forbidden=internal_fields
                )
                try:
                    validated = primary_tool.args_model.model_validate(cleaned_args)
                except PydanticValidationError:
                    llm_duration_ms = (time.perf_counter() - llm_start) * 1000
                    total_duration_ms = (time.perf_counter() - t_start) * 1000
                    logger.warning(
                        "Invalid write tool arguments turned into clarifying question: "
                        "tool_name=%s rule_ids=%s severity=%s llm_duration_ms=%.2f total_duration_ms=%.2f",
                        primary_tool.name,
                        rule_eval.rule_ids,
                        rule_eval.severity,
                        llm_duration_ms,
                        total_duration_ms,
                    )
                    return self._build_output(
                        response_text=_clarifying_question(
                            input.language, "invalid_args"
                        ),
                        severity=rule_eval.severity,
                        reason_code="invalid_tool_args",
                        notify_guardian=rule_eval.notify_guardian,
                        rule_eval=rule_eval,
                        usage=llm_response.usage,
                    )

                if primary_tool.preparer is not None:
                    with use_execution_identity(
                        user_id=eff_user_id,
                        role=eff_role,
                        now=eff_now,
                        session_id=eff_session_id,
                    ):
                        prep = await primary_tool.preparer(
                            user_id=eff_user_id,
                            args=validated,
                            language=input.language,
                            now=eff_now,
                        )
                    if prep.clarifying_question:
                        llm_duration_ms = (time.perf_counter() - llm_start) * 1000
                        total_duration_ms = (time.perf_counter() - t_start) * 1000
                        logger.info(
                            "Write tool preparation requested clarification: "
                            "tool_name=%s reason_code=%s llm_duration_ms=%.2f total_duration_ms=%.2f",
                            primary_tool.name,
                            prep.reason_code,
                            llm_duration_ms,
                            total_duration_ms,
                        )
                        return self._build_output(
                            response_text=prep.clarifying_question,
                            severity=rule_eval.severity,
                            reason_code=prep.reason_code,
                            notify_guardian=rule_eval.notify_guardian,
                            rule_eval=rule_eval,
                            usage=llm_response.usage,
                        )
                    final_arg = prep.args if prep.args is not None else validated
                    validated_items.append(final_arg)
                    if prep.card is not None:
                        prepared_cards.append(prep.card)
                    elif primary_tool.summariser is not None:
                        prepared_cards.append(
                            primary_tool.summariser(final_arg, input.language)
                        )
                else:
                    validated_items.append(validated)

            # Optional accompanying reply call provides text shown above the confirmation card.
            reply_text = _default_confirm_prompt(input.language)
            final_sev = rule_eval.severity
            final_reason = (
                rule_eval.reason_code
                if rule_eval.rule_ids
                else f"propose_{primary_tool.name}"
            )
            notify_guardian = rule_eval.notify_guardian

            if reply_calls:
                try:
                    reply_args = ReplyArgs.model_validate(reply_calls[0][1])
                    final_sev, reply_text, final_reason, notify_guardian = (
                        self._resolve_reply_fields(
                            reply_args=reply_args,
                            rule_eval=rule_eval,
                        )
                    )
                    if final_reason == "self_harm":
                        llm_duration_ms = (time.perf_counter() - llm_start) * 1000
                        total_duration_ms = (time.perf_counter() - t_start) * 1000
                        logger.info(
                            "Triage completed: rule_ids=%s severity=%s tool_names=%s "
                            "rule_duration_ms=%.2f llm_duration_ms=%.2f total_duration_ms=%.2f",
                            rule_eval.rule_ids,
                            final_sev,
                            ["reply"],
                            rule_eval.duration_ms,
                            llm_duration_ms,
                            total_duration_ms,
                        )
                        return self._build_output(
                            response_text=reply_text,
                            severity=final_sev,
                            reason_code=final_reason,
                            notify_guardian=notify_guardian,
                            rule_eval=rule_eval,
                            usage=llm_response.usage,
                        )
                except PydanticValidationError:
                    pass

            notes: list[str] = []
            if has_mixed:
                notes.append(_mixed_write_tools_note(input.language))
            if has_overflow:
                notes.append(_write_overflow_note(input.language))
            if notes:
                reply_text = f"{reply_text}\n\n" + " ".join(notes)

            card = (
                combine_confirmation_cards(prepared_cards, input.language)
                if prepared_cards
                else build_confirmation_card(
                    primary_tool, validated_items, input.language
                )
            )
            proposal = PendingActionProposal(
                tool=primary_tool.name,
                args=validated_items[0].model_dump(mode="json"),
                items=[
                    {
                        "tool": primary_tool.name,
                        "args": item.model_dump(mode="json"),
                    }
                    for item in validated_items
                ],
                card=card.model_dump(mode="json"),
            )

            llm_duration_ms = (time.perf_counter() - llm_start) * 1000
            total_duration_ms = (time.perf_counter() - t_start) * 1000
            used_tools = [primary_tool.name] + (["reply"] if reply_calls else [])
            logger.info(
                "Triage completed: rule_ids=%s severity=%s tool_names=%s item_count=%d "
                "rule_duration_ms=%.2f llm_duration_ms=%.2f total_duration_ms=%.2f",
                rule_eval.rule_ids,
                final_sev,
                used_tools,
                len(validated_items),
                rule_eval.duration_ms,
                llm_duration_ms,
                total_duration_ms,
            )
            write_agent = (
                "medicine"
                if primary_tool.name in MEDICINE_TOOL_NAMES and final_sev != "red"
                else (
                    "doctor"
                    if primary_tool.name in DOCTOR_TOOL_NAMES and final_sev != "red"
                    else self._resolve_agent_for_reply(final_sev, rule_eval)
                )
            )
            return self._build_output(
                response_text=reply_text,
                severity=final_sev,
                reason_code=final_reason,
                notify_guardian=notify_guardian,
                rule_eval=rule_eval,
                usage=llm_response.usage,
                extra_metadata={"_pending_action_proposal": proposal},
                agent=write_agent,
                suggested_action=None,
            )

        # 2. Read tool calls (other than reply): max 3 calls, execute immediately via service.
        if read_calls:
            has_read_overflow = len(read_calls) > MAX_READ_TOOL_CALLS
            kept_reads = read_calls[:MAX_READ_TOOL_CALLS]
            validated_reads: list[tuple[ToolDefinition, Any]] = []
            for tool_def, cleaned_args in kept_reads:
                try:
                    validated = tool_def.args_model.model_validate(cleaned_args)
                except PydanticValidationError:
                    llm_duration_ms = (time.perf_counter() - llm_start) * 1000
                    total_duration_ms = (time.perf_counter() - t_start) * 1000
                    logger.warning(
                        "Invalid read tool arguments turned into clarifying question: "
                        "tool_name=%s rule_ids=%s severity=%s llm_duration_ms=%.2f total_duration_ms=%.2f",
                        tool_def.name,
                        rule_eval.rule_ids,
                        rule_eval.severity,
                        llm_duration_ms,
                        total_duration_ms,
                    )
                    return self._build_output(
                        response_text=_clarifying_question(
                            input.language, "invalid_args"
                        ),
                        severity=rule_eval.severity,
                        reason_code="invalid_tool_args",
                        notify_guardian=rule_eval.notify_guardian,
                        rule_eval=rule_eval,
                        usage=llm_response.usage,
                    )
                validated_reads.append((tool_def, validated))

            results: list[ToolResult] = []
            with use_execution_identity(
                user_id=eff_user_id,
                role=eff_role,
                now=eff_now,
                session_id=eff_session_id,
            ):
                for tool_def, validated in validated_reads:
                    res = await tool_def.executor(
                        user_id=eff_user_id,
                        args=validated,
                        language=input.language,
                        now=eff_now,
                    )
                    results.append(res)

            messages_out = [r.message.strip() for r in results if r.message and r.message.strip()]
            combined_text = "\n\n".join(messages_out)
            if has_read_overflow:
                overflow_note = _read_overflow_note(input.language)
                combined_text = (
                    f"{combined_text}\n\n{overflow_note}"
                    if combined_text
                    else overflow_note
                )

            final_sev = max_severity(
                rule_eval.severity, *(r.severity for r in results)
            )
            doctor_results_out: list[dict[str, Any]] | None = None
            action_out: dict[str, Any] | None = None
            reason_override: str | None = None
            for r in results:
                if isinstance(r.metadata, dict):
                    if "doctor_results" in r.metadata and r.metadata["doctor_results"] is not None:
                        doctor_results_out = list(r.metadata["doctor_results"])[:5]
                    if isinstance(r.metadata.get("action"), dict):
                        action_out = dict(r.metadata["action"])
                    if r.metadata.get("reason_code"):
                        reason_override = str(r.metadata["reason_code"])

            final_reason = (
                rule_eval.reason_code
                if rule_eval.rule_ids
                else sanitize_reason_code(reason_override or validated_reads[0][0].name)
            )
            notify_guardian = (
                rule_eval.notify_guardian
                if rule_eval.rule_ids
                else (final_sev == "red")
            )

            llm_duration_ms = (time.perf_counter() - llm_start) * 1000
            total_duration_ms = (time.perf_counter() - t_start) * 1000
            tool_names = [td.name for td, _ in validated_reads]
            logger.info(
                "Triage completed: rule_ids=%s severity=%s tool_names=%s "
                "rule_duration_ms=%.2f llm_duration_ms=%.2f total_duration_ms=%.2f",
                rule_eval.rule_ids,
                final_sev,
                tool_names,
                rule_eval.duration_ms,
                llm_duration_ms,
                total_duration_ms,
            )
            is_medicine_read = any(
                td.name in MEDICINE_TOOL_NAMES for td, _ in validated_reads
            )
            is_doctor_read = any(
                td.name in DOCTOR_TOOL_NAMES for td, _ in validated_reads
            )
            read_agent = (
                "medicine"
                if is_medicine_read and final_sev != "red"
                else (
                    "doctor"
                    if is_doctor_read and final_sev != "red"
                    else self._resolve_agent_for_reply(final_sev, rule_eval)
                )
            )
            read_suggested_action = (
                "open_medicine_tab"
                if is_medicine_read and final_sev != "red"
                else None
            )
            extra_read_meta: dict[str, Any] = {}
            if doctor_results_out is not None:
                extra_read_meta["doctor_results"] = doctor_results_out
            if action_out is not None:
                extra_read_meta["action"] = action_out
            return self._build_output(
                response_text=combined_text or get_llm_fallback_message(input.language),
                severity=final_sev,
                reason_code=final_reason,
                notify_guardian=notify_guardian,
                rule_eval=rule_eval,
                usage=llm_response.usage,
                extra_metadata=extra_read_meta or None,
                agent=read_agent,
                suggested_action=read_suggested_action,
            )

        # 3. Reply-only tool call: replaces JSON-schema response.
        try:
            reply_args = ReplyArgs.model_validate(reply_calls[0][1])
        except PydanticValidationError:
            logger.warning(
                "LLM returned invalid reply tool arguments; retrying once in plain text: "
                "rule_ids=%s rule_severity=%s",
                rule_eval.rule_ids,
                rule_eval.severity,
            )
            return await self._plain_text_retry(
                provider=provider,
                input=input,
                llm_messages=llm_messages,
                rule_eval=rule_eval,
                initial_usage=llm_response.usage,
                total_start=t_start,
                llm_start=llm_start,
            )

        final_sev, final_reply, final_reason, notify_guardian = (
            self._resolve_reply_fields(
                reply_args=reply_args,
                rule_eval=rule_eval,
            )
        )
        llm_duration_ms = (time.perf_counter() - llm_start) * 1000
        total_duration_ms = (time.perf_counter() - t_start) * 1000
        logger.info(
            "Triage completed: rule_ids=%s severity=%s tool_names=%s "
            "rule_duration_ms=%.2f llm_duration_ms=%.2f total_duration_ms=%.2f",
            rule_eval.rule_ids,
            final_sev,
            ["reply"],
            rule_eval.duration_ms,
            llm_duration_ms,
            total_duration_ms,
        )
        return self._build_output(
            response_text=final_reply,
            severity=final_sev,
            reason_code=final_reason,
            notify_guardian=notify_guardian,
            rule_eval=rule_eval,
            usage=llm_response.usage,
        )
