import logging
import time

from app.agents.base import AgentInput, AgentOutput, BaseAgent
from app.agents.llm.base import LLMProvider, TokenUsage
from app.agents.llm.factory import get_llm_provider
from app.agents.registry import ToolRegistry
from app.agents.runtime import AgentRuntime, combine_severity
from app.agents.safety_rules import RuleEvaluation, TriageRuleEngine, get_rule_engine
from app.agents.triage_messages import (
    EMERGENCY_MESSAGE_BILINGUAL,
    SELF_HARM_MESSAGE_BILINGUAL,
)

logger = logging.getLogger(__name__)

__all__ = [
    "TriageAgent",
    "combine_severity",
    "get_triage_agent",
    "set_triage_agent",
]


class TriageAgent(BaseAgent):
    """
    Deterministic rule engine + single-call tool-calling runtime.
    - RED rules short-circuit immediately with a fixed bilingual message (no LLM call).
    - Non-RED messages run once through AgentRuntime (reply + action tools).
    - Final severity is max(rule_severity, llm_severity).
    """

    def __init__(
        self,
        rule_engine: TriageRuleEngine | None = None,
        llm_provider: LLMProvider | None = None,
        registry: ToolRegistry | None = None,
    ) -> None:
        self.rule_engine = rule_engine or get_rule_engine()
        self._llm_provider = llm_provider
        self._registry = registry

    def _resolve_provider(self) -> LLMProvider:
        if self._llm_provider is not None:
            return self._llm_provider
        return get_llm_provider()

    def _build_runtime(self) -> AgentRuntime:
        return AgentRuntime(
            llm_provider=self._llm_provider,
            registry=self._registry,
        )

    def ensure_configured(self) -> None:
        """Verify an LLM provider is configured."""
        self._resolve_provider()

    def evaluate_rules(self, input: AgentInput) -> RuleEvaluation:
        """Run only the deterministic rule engine without touching any LLM."""
        return self.rule_engine.evaluate(input.message, context=input.context)

    def build_red_output(self, rule_eval: RuleEvaluation) -> AgentOutput:
        """Build the deterministic RED emergency/self-harm output without calling any LLM."""
        response_text = (
            SELF_HARM_MESSAGE_BILINGUAL
            if rule_eval.is_self_harm
            else EMERGENCY_MESSAGE_BILINGUAL
        )
        return AgentOutput(
            response_text=response_text,
            severity="red",
            events=[],
            metadata={
                "reason_code": rule_eval.reason_code,
                "agent": "triage",
                "suggested_action": None,
                "show_emergency_actions": True,
                "suggest_doctor": False,
                "notify_guardian": rule_eval.notify_guardian,
                "rule_ids": list(rule_eval.rule_ids),
            },
            usage=None,
        )

    async def handle(self, input: AgentInput) -> AgentOutput:
        total_start = time.perf_counter()

        # (a) Deterministic rules run BEFORE any LLM call.
        rule_eval = self.evaluate_rules(input)
        if rule_eval.severity == "red":
            total_duration_ms = (time.perf_counter() - total_start) * 1000
            logger.info(
                "Triage completed: rule_ids=%s severity=%s rule_duration_ms=%.2f "
                "llm_duration_ms=0.00 total_duration_ms=%.2f",
                rule_eval.rule_ids,
                rule_eval.severity,
                rule_eval.duration_ms,
                total_duration_ms,
            )
            return self.build_red_output(rule_eval)

        # (b) Single LLM tool-calling turn via AgentRuntime.
        runtime = self._build_runtime()
        return await runtime.run_llm_turn(
            input=input,
            rule_eval=rule_eval,
            total_start=total_start,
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
