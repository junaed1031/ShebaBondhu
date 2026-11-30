from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Any

from app.agents.llm.base import TokenUsage


@dataclass
class AgentInput:
    """Privacy-safe input passed to agents (no name, email, phone, or uid)."""

    message: str
    language: str
    history: list[dict[str, str]] = field(default_factory=list)
    conversation_id: str = ""
    context: dict[str, Any] = field(default_factory=dict)


@dataclass
class AgentOutput:
    """Standard output returned by agents."""

    response_text: str
    severity: str | None = None
    events: list[Any] = field(default_factory=list)
    metadata: dict[str, Any] = field(default_factory=dict)
    usage: TokenUsage | None = None


class BaseAgent(ABC):
    """Base interface for all ShebaBondhu agents."""

    @abstractmethod
    async def handle(self, input: AgentInput) -> AgentOutput:
        """Process input and return response output."""
