from abc import ABC, abstractmethod
from dataclasses import dataclass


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


class LLMProvider(ABC):
    """Provider-agnostic async interface for language model generation."""

    @abstractmethod
    async def generate(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        max_output_tokens: int = 500,
    ) -> LLMResponse:
        """
        Generate a plain-text reply given a system prompt and chronological messages
        (`[{"role": "user"|"assistant", "content": "..."}]`).
        """
