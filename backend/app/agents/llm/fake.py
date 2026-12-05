from typing import Any

from app.agents.llm.base import (
    LLMProvider,
    LLMResponse,
    LLMToolResponse,
    TokenUsage,
)


class FakeLLMProvider(LLMProvider):
    """
    Scripted fake LLMProvider for unit and integration tests.
    Records all calls to both `generate` and `generate_with_tools`.
    """

    def __init__(
        self,
        tool_responses: list[LLMToolResponse | list[dict[str, Any]] | Exception]
        | None = None,
        text_responses: list[str | LLMResponse | Exception] | None = None,
        usage: TokenUsage | None = None,
    ) -> None:
        self.tool_responses = list(tool_responses or [])
        self.text_responses = list(text_responses or [])
        self.usage = usage or TokenUsage(
            prompt_tokens=30,
            completion_tokens=15,
            total_tokens=45,
        )
        self.calls: list[dict[str, Any]] = []
        self._tool_call_count = 0
        self._text_call_count = 0

    async def generate(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        max_output_tokens: int = 500,
        response_mime_type: str | None = None,
        response_schema: dict[str, Any] | None = None,
    ) -> LLMResponse:
        idx = self._text_call_count
        self._text_call_count += 1
        self.calls.append(
            {
                "method": "generate",
                "system_prompt": system_prompt,
                "messages": [dict(m) for m in messages],
                "max_output_tokens": max_output_tokens,
                "response_mime_type": response_mime_type,
                "response_schema": response_schema,
            }
        )
        if not self.text_responses:
            return LLMResponse(text="OK", usage=self.usage)
        item = (
            self.text_responses[idx]
            if idx < len(self.text_responses)
            else self.text_responses[-1]
        )
        if isinstance(item, Exception):
            raise item
        if isinstance(item, LLMResponse):
            return LLMResponse(
                text=item.text,
                usage=item.usage if item.usage is not None else self.usage,
            )
        return LLMResponse(text=str(item), usage=self.usage)

    async def generate_with_tools(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        tools: list[dict[str, Any]],
        mode: str = "ANY",
        max_output_tokens: int = 500,
    ) -> LLMToolResponse:
        idx = self._tool_call_count
        self._tool_call_count += 1
        self.calls.append(
            {
                "method": "generate_with_tools",
                "system_prompt": system_prompt,
                "messages": [dict(m) for m in messages],
                "tools": list(tools),
                "mode": mode,
                "max_output_tokens": max_output_tokens,
            }
        )
        if not self.tool_responses:
            return LLMToolResponse(text="", tool_calls=[], usage=self.usage)
        item = (
            self.tool_responses[idx]
            if idx < len(self.tool_responses)
            else self.tool_responses[-1]
        )
        if isinstance(item, Exception):
            raise item
        if isinstance(item, LLMToolResponse):
            return LLMToolResponse(
                text=item.text,
                tool_calls=[dict(tc) for tc in item.tool_calls],
                usage=item.usage if item.usage is not None else self.usage,
            )
        return LLMToolResponse(
            text="",
            tool_calls=[dict(tc) for tc in item],
            usage=self.usage,
        )
