from abc import ABC, abstractmethod
from dataclasses import dataclass, field
from typing import Any


@dataclass
class TokenUsage:
    """Token counts returned by an LLM provider when available."""

    prompt_tokens: int | None = None
    completion_tokens: int | None = None
    total_tokens: int | None = None


@dataclass
class LLMResponse:
    """Standardized response returned by all LLMProvider implementations."""

    text: str
    usage: TokenUsage | None = None


@dataclass
class LLMToolResponse:
    """Standardized tool-calling response returned by LLMProvider.generate_with_tools."""

    text: str = ""
    tool_calls: list[dict[str, Any]] = field(default_factory=list)
    usage: TokenUsage | None = None


class LLMProvider(ABC):
    """Provider-agnostic async interface for language model generation."""

    @abstractmethod
    async def generate(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        max_output_tokens: int = 500,
        response_mime_type: str | None = None,
        response_schema: dict[str, Any] | None = None,
    ) -> LLMResponse:
        """
        Generate a reply given a system prompt and chronological messages
        (`[{"role": "user"|"assistant", "content": "..."}]`).
        When response_mime_type='application/json' and response_schema are given,
        providers enforce structured JSON output matching the schema.
        """

    @abstractmethod
    async def generate_with_tools(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        tools: list[dict[str, Any]],
        mode: str = "ANY",
        max_output_tokens: int = 500,
    ) -> LLMToolResponse:
        """
        Generate function/tool calls using declared tool schemas with automatic
        function execution disabled.
        Returns text (if any) and a list of tool_calls: [{"name": str, "args": dict}].
        """
