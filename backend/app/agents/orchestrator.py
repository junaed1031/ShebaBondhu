from app.agents.base import AgentInput, AgentOutput, BaseAgent
from app.agents.llm.base import LLMProvider
from app.agents.llm.factory import get_llm_provider
from app.agents.prompts.orchestrator_prompt import (
    delimit_user_message,
    get_system_prompt,
)
from app.core.config import get_settings

MAX_HISTORY_MESSAGES = 10


class AgentOrchestrator(BaseAgent):
    """
    Slice 4.1 Basic Orchestrator:
    Routes all chat messages to a single general health-assistant prompt
    with the last 10 session messages as history.
    """

    def __init__(self, llm_provider: LLMProvider | None = None) -> None:
        self._llm_provider = llm_provider

    def _resolve_provider(self) -> LLMProvider:
        if self._llm_provider is not None:
            return self._llm_provider
        return get_llm_provider()

    def ensure_configured(self) -> None:
        """Verify an LLM provider is configured before charging user quota."""
        self._resolve_provider()

    async def handle(self, input: AgentInput) -> AgentOutput:
        provider = self._resolve_provider()
        settings = get_settings()
        system_prompt = get_system_prompt(input.language)

        recent_history = input.history[-MAX_HISTORY_MESSAGES:]
        llm_messages: list[dict[str, str]] = []
        for msg in recent_history:
            role = "assistant" if msg.get("role") == "assistant" else "user"
            raw_content = str(msg.get("content") or "")
            content = (
                delimit_user_message(raw_content) if role == "user" else raw_content
            )
            llm_messages.append({"role": role, "content": content})

        llm_messages.append(
            {
                "role": "user",
                "content": delimit_user_message(input.message),
            }
        )

        llm_response = await provider.generate(
            system_prompt=system_prompt,
            messages=llm_messages,
            max_output_tokens=settings.LLM_MAX_TOKENS_PER_REQUEST,
        )

        return AgentOutput(
            response_text=llm_response.text,
            severity=None,
            events=[],
            metadata={},
            usage=llm_response.usage,
        )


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
