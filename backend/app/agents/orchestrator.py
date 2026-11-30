from app.agents.base import AgentInput, AgentOutput, BaseAgent
from app.agents.llm.base import LLMProvider
from app.agents.llm.factory import get_llm_provider
from app.agents.triage import TriageAgent, get_triage_agent


class AgentOrchestrator(BaseAgent):
    """
    Slice 4.2 Part 1 Orchestrator:
    Routes every chat message through the TriageAgent (deterministic safety rules
    first, then structured LLM triage classification when no RED rule fires).
    """

    def __init__(
        self,
        llm_provider: LLMProvider | None = None,
        triage_agent: TriageAgent | None = None,
    ) -> None:
        self._llm_provider = llm_provider
        self._triage_agent = triage_agent

    def _resolve_triage_agent(self) -> TriageAgent:
        if self._triage_agent is not None:
            return self._triage_agent
        if self._llm_provider is not None:
            return TriageAgent(llm_provider=self._llm_provider)
        return get_triage_agent()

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
