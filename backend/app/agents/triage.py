import json
import logging
import re
import time
from typing import Any

from app.agents.base import AgentInput, AgentOutput, BaseAgent
from app.agents.llm.base import LLMProvider, TokenUsage
from app.agents.llm.factory import get_llm_provider
from app.agents.prompts.orchestrator_prompt import (
    delimit_user_message,
    get_system_prompt,
)
from app.agents.prompts.triage_prompt import (
    TRIAGE_RESPONSE_SCHEMA,
    get_triage_system_prompt,
)
from app.agents.safety_rules import (
    RuleEvaluation,
    TriageRuleEngine,
    get_rule_engine,
    max_severity,
)
from app.agents.triage_messages import (
    EMERGENCY_MESSAGE_BILINGUAL,
    SELF_HARM_MESSAGE_BILINGUAL,
    get_llm_fallback_message,
)
from app.core.config import get_settings
from app.core.errors import LLMNotConfiguredError

logger = logging.getLogger(__name__)

MAX_HISTORY_MESSAGES = 10
VALID_SEVERITIES = ("green", "yellow", "red")
_REASON_CODE_SANITIZE_RE = re.compile(r"[^a-z0-9_]+")


def combine_severity(rule_severity: str, llm_severity: str) -> str:
    """Return the highest severity; LLM can raise but never lower a rule result."""
    return max_severity(rule_severity, llm_severity)


def _sanitize_reason_code(raw: Any, default: str = "general_guidance") -> str:
    if not isinstance(raw, str):
        return default
    cleaned = _REASON_CODE_SANITIZE_RE.sub("_", raw.strip().lower()).strip("_")
    if not cleaned:
        return default
    return cleaned[:64]


def _parse_triage_json(raw_text: str) -> tuple[str, str, str] | None:
    """
    Strictly parse and validate structured JSON output from the LLM:
    {severity: green|yellow|red, reply: non-empty plain text, reason_code: string}.
    Returns (severity, reply, reason_code) or None if invalid/unparsable.
    """
    if not isinstance(raw_text, str) or not raw_text.strip():
        return None
    try:
        parsed = json.loads(raw_text)
    except (json.JSONDecodeError, TypeError, ValueError):
        return None

    if not isinstance(parsed, dict):
        return None

    raw_sev = parsed.get("severity")
    if not isinstance(raw_sev, str):
        return None
    severity = raw_sev.strip().lower()
    if severity not in VALID_SEVERITIES:
        return None

    raw_reply = parsed.get("reply")
    if not isinstance(raw_reply, str) or not raw_reply.strip():
        return None

    raw_reason = parsed.get("reason_code")
    if not isinstance(raw_reason, str) or not raw_reason.strip():
        return None

    return severity, raw_reply.strip(), _sanitize_reason_code(raw_reason)


def _merge_usage(u1: TokenUsage | None, u2: TokenUsage | None) -> TokenUsage | None:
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


def _build_llm_messages(input: AgentInput) -> list[dict[str, str]]:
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


class TriageAgent(BaseAgent):
    """
    Deterministic rule engine + structured LLM triage classifier.
    - RED rules short-circuit immediately with a fixed bilingual message (no LLM call).
    - Non-RED messages call the LLM once with structured JSON output.
    - Final severity is max(rule_severity, llm_severity).
    - Invalid JSON triggers one plain-text retry and uses rule_severity only.
    - LLM runtime failure uses docs/architecture.md 9.4 fallback message and rule_severity only.
    """

    def __init__(
        self,
        rule_engine: TriageRuleEngine | None = None,
        llm_provider: LLMProvider | None = None,
    ) -> None:
        self.rule_engine = rule_engine or get_rule_engine()
        self._llm_provider = llm_provider

    def _resolve_provider(self) -> LLMProvider:
        if self._llm_provider is not None:
            return self._llm_provider
        return get_llm_provider()

    def ensure_configured(self) -> None:
        """Verify an LLM provider is configured."""
        self._resolve_provider()

    def evaluate_rules(self, input: AgentInput) -> RuleEvaluation:
        """Run only the deterministic rule engine without touching any LLM."""
        return self.rule_engine.evaluate(input.message, context=input.context)

    def _build_output(
        self,
        *,
        response_text: str,
        severity: str,
        reason_code: str,
        notify_guardian: bool,
        rule_eval: RuleEvaluation,
        usage: TokenUsage | None = None,
    ) -> AgentOutput:
        return AgentOutput(
            response_text=response_text,
            severity=severity,
            events=[],
            metadata={
                "reason_code": reason_code,
                "show_emergency_actions": severity == "red",
                "suggest_doctor": severity == "yellow",
                "notify_guardian": notify_guardian,
                "rule_ids": list(rule_eval.rule_ids),
            },
            usage=usage,
        )

    async def handle(self, input: AgentInput) -> AgentOutput:
        total_start = time.perf_counter()

        # (a) Deterministic rules run BEFORE any LLM call.
        rule_eval = self.evaluate_rules(input)
        if rule_eval.severity == "red":
            response_text = (
                SELF_HARM_MESSAGE_BILINGUAL
                if rule_eval.is_self_harm
                else EMERGENCY_MESSAGE_BILINGUAL
            )
            total_duration_ms = (time.perf_counter() - total_start) * 1000
            logger.info(
                "Triage completed: rule_ids=%s severity=%s rule_duration_ms=%.2f "
                "llm_duration_ms=0.00 total_duration_ms=%.2f",
                rule_eval.rule_ids,
                rule_eval.severity,
                rule_eval.duration_ms,
                total_duration_ms,
            )
            return self._build_output(
                response_text=response_text,
                severity="red",
                reason_code=rule_eval.reason_code,
                notify_guardian=rule_eval.notify_guardian,
                rule_eval=rule_eval,
                usage=None,
            )

        # (b) Call LLM ONCE with structured JSON output.
        provider = self._resolve_provider()
        settings = get_settings()
        llm_messages = _build_llm_messages(input)
        triage_prompt = get_triage_system_prompt(input.language)

        llm_start = time.perf_counter()
        try:
            llm_response = await provider.generate(
                system_prompt=triage_prompt,
                messages=llm_messages,
                max_output_tokens=settings.LLM_MAX_TOKENS_PER_REQUEST,
                response_mime_type="application/json",
                response_schema=TRIAGE_RESPONSE_SCHEMA,
            )
        except LLMNotConfiguredError:
            raise
        except Exception as exc:
            # (e) LLM unavailable -> fallback message + rule severity only.
            llm_duration_ms = (time.perf_counter() - llm_start) * 1000
            total_duration_ms = (time.perf_counter() - total_start) * 1000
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

        parsed = _parse_triage_json(llm_response.text)
        if parsed is not None:
            # (c) Highest of rule severity and LLM severity.
            llm_sev, llm_reply, llm_reason = parsed
            final_sev = combine_severity(rule_eval.severity, llm_sev)

            if llm_reason == "self_harm":
                final_sev = "red"
                notify_guardian = False
                final_reply = SELF_HARM_MESSAGE_BILINGUAL
                final_reason = "self_harm"
            else:
                if (
                    rule_eval.rule_ids
                    and combine_severity(rule_eval.severity, llm_sev)
                    == rule_eval.severity
                    and rule_eval.severity != llm_sev
                ):
                    final_reason = rule_eval.reason_code
                else:
                    final_reason = llm_reason
                notify_guardian = (
                    rule_eval.notify_guardian
                    if rule_eval.rule_ids
                    else (final_sev == "red")
                )
                final_reply = llm_reply

            llm_duration_ms = (time.perf_counter() - llm_start) * 1000
            total_duration_ms = (time.perf_counter() - total_start) * 1000
            logger.info(
                "Triage completed: rule_ids=%s severity=%s rule_duration_ms=%.2f "
                "llm_duration_ms=%.2f total_duration_ms=%.2f",
                rule_eval.rule_ids,
                final_sev,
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

        # (d) Invalid or unparsable JSON -> retry ONCE as plain-text reply, rule severity only.
        logger.warning(
            "Triage LLM returned invalid JSON; retrying once in plain text: "
            "rule_ids=%s rule_severity=%s",
            rule_eval.rule_ids,
            rule_eval.severity,
        )
        plain_prompt = get_system_prompt(input.language)
        try:
            retry_response = await provider.generate(
                system_prompt=plain_prompt,
                messages=llm_messages,
                max_output_tokens=settings.LLM_MAX_TOKENS_PER_REQUEST,
            )
            final_reply = retry_response.text
            combined_usage = _merge_usage(llm_response.usage, retry_response.usage)
            reason_code = (
                rule_eval.reason_code
                if rule_eval.rule_ids
                else "rule_fallback_invalid_json"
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
                usage=llm_response.usage,
            )

        llm_duration_ms = (time.perf_counter() - llm_start) * 1000
        total_duration_ms = (time.perf_counter() - total_start) * 1000
        logger.info(
            "Triage completed: rule_ids=%s severity=%s rule_duration_ms=%.2f "
            "llm_duration_ms=%.2f total_duration_ms=%.2f",
            rule_eval.rule_ids,
            rule_eval.severity,
            rule_eval.duration_ms,
            llm_duration_ms,
            total_duration_ms,
        )
        return self._build_output(
            response_text=final_reply,
            severity=rule_eval.severity,
            reason_code=reason_code,
            notify_guardian=rule_eval.notify_guardian,
            rule_eval=rule_eval,
            usage=combined_usage,
        )


_triage_agent: TriageAgent | None = None


def get_triage_agent() -> TriageAgent:
    """Dependency provider for TriageAgent."""
    global _triage_agent
    if _triage_agent is None:
        _triage_agent = TriageAgent()
    return _triage_agent


def set_triage_agent(agent: TriageAgent | None) -> None:
    """Override TriageAgent (e.g. for testing)."""
    global _triage_agent
    _triage_agent = agent
