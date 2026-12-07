from typing import Any, Awaitable, Callable

from app.agents.base import AgentInput, AgentOutput, BaseAgent
from app.agents.llm.base import LLMProvider
from app.agents.llm.factory import get_llm_provider
from app.agents.medicine import medicine_read_fast_path
from app.agents.registry import ToolRegistry
from app.agents.safety_rules import RuleEvaluation
from app.agents.triage import TriageAgent, get_triage_agent

ReadFastPathHook = Callable[[AgentInput], Awaitable[AgentOutput | None]]
_UNSET = object()


class AgentOrchestrator(BaseAgent):
    """
    Slice 4.4 Orchestrator + Slice 4.3 Deterministic Read Fast Path:
    Pipeline order:
    1. Triage RED safety rules (handled before yes/no confirmation check in ChatService)
    2. Deterministic yes/no confirmation check (in ChatService when a pending action exists)
    3. Deterministic read fast-path hook (Slice 4.3, defaults to medicine_read_fast_path)
    4. Single LLM tool-calling turn via AgentRuntime (reply + action tools)
    """

    def __init__(
        self,
        llm_provider: LLMProvider | None = None,
        triage_agent: TriageAgent | None = None,
        registry: ToolRegistry | None = None,
        read_fast_path: ReadFastPathHook | None | Any = _UNSET,
    ) -> None:
        self._llm_provider = llm_provider
        self._triage_agent = triage_agent
        self._registry = registry
        self._read_fast_path: ReadFastPathHook | None = (
            medicine_read_fast_path if read_fast_path is _UNSET else read_fast_path
        )

    def _resolve_triage_agent(self) -> TriageAgent:
        if self._triage_agent is not None:
            return self._triage_agent
        if self._llm_provider is not None or self._registry is not None:
            return TriageAgent(
                llm_provider=self._llm_provider,
                registry=self._registry,
            )
        return get_triage_agent()

    def set_read_fast_path(self, hook: ReadFastPathHook | None) -> None:
        """Configure or clear the deterministic read fast-path hook (Slice 4.3)."""
        self._read_fast_path = hook

    def evaluate_rules(self, input: AgentInput) -> RuleEvaluation:
        """Run deterministic triage safety rules without calling any LLM."""
        return self._resolve_triage_agent().evaluate_rules(input)

    def build_red_output(self, rule_eval: RuleEvaluation) -> AgentOutput:
        """Construct the deterministic RED output without calling any LLM."""
        return self._resolve_triage_agent().build_red_output(rule_eval)

    async def try_read_fast_path(self, input: AgentInput) -> AgentOutput | None:
        """Run the pluggable deterministic read fast-path hook (no-op by default)."""
        if self._read_fast_path is None:
            return None
        return await self._read_fast_path(input)

    def ensure_configured(self) -> None:
        """Verify an LLM provider is configured."""
        if self._llm_provider is not None:
            return
        if self._triage_agent is not None:
            self._triage_agent.ensure_configured()
            return
        get_llm_provider()

    def ensure_configured_if_needed(self, input: AgentInput) -> None:
        """
        Verify LLM configuration before charging quota, unless a deterministic RED
        rule already handles the message without calling any LLM.
        """
        triage = self._resolve_triage_agent()
        rule_eval = triage.evaluate_rules(input)
        if rule_eval.severity == "red":
            return
        triage.ensure_configured()

    async def handle(self, input: AgentInput) -> AgentOutput:
        triage = self._resolve_triage_agent()
        rule_eval = triage.evaluate_rules(input)
        if rule_eval.severity == "red":
            return await triage.handle(input)

        fast_output = await self.try_read_fast_path(input)
        if fast_output is not None:
            return fast_output

        return await triage.handle(input)


_orchestrator: AgentOrchestrator | None = None


def get_orchestrator() -> AgentOrchestrator:
    """Dependency provider for AgentOrchestrator."""
    global _orchestrator
    if _orchestrator is None:
        _orchestrator = AgentOrchestrator()
    return _orchestrator


def set_orchestrator(orchestrator: AgentOrchestrator | None) -> None:
    """Override AgentOrchestrator (e.g. for testing)."""
    global _orchestrator
    _orchestrator = orchestrator
