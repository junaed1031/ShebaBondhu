import asyncio
import logging
import time
from typing import Any

from google import genai
from google.genai import errors as genai_errors
from google.genai import types

from app.agents.llm.base import (
    LLMProvider,
    LLMResponse,
    LLMToolResponse,
    TokenUsage,
)
from app.core.errors import LLMError, LLMNotConfiguredError

logger = logging.getLogger(__name__)

DEFAULT_TEMPERATURE = 0.3
DEFAULT_TIMEOUT_SECONDS = 20.0
DEFAULT_MAX_OUTPUT_TOKENS = 500


def _build_contents(messages: list[dict[str, str]]) -> list[types.Content]:
    """Convert chat messages into google-genai Content blocks."""
    contents: list[types.Content] = []
    for msg in messages:
        raw_role = (msg.get("role") or "user").strip().lower()
        role = "model" if raw_role in {"assistant", "model"} else "user"
        text = str(msg.get("content") or "")
        contents.append(
            types.Content(
                role=role,
                parts=[types.Part.from_text(text=text)],
            )
        )
    return contents


def _extract_usage(response: Any) -> TokenUsage | None:
    """Extract token usage counts from a google-genai response if available."""
    meta = getattr(response, "usage_metadata", None)
    if meta is None:
        return None
    prompt_tokens = getattr(meta, "prompt_token_count", None)
    completion_tokens = getattr(meta, "candidates_token_count", None)
    total_tokens = getattr(meta, "total_token_count", None)
    if prompt_tokens is None and completion_tokens is None and total_tokens is None:
        return None
    return TokenUsage(
        prompt_tokens=prompt_tokens,
        completion_tokens=completion_tokens,
        total_tokens=total_tokens,
    )


class GeminiProvider(LLMProvider):
    """Google Gemini implementation backed by the official google-genai async client."""

    def __init__(
        self,
        api_key: str,
        model: str,
        timeout_seconds: float = DEFAULT_TIMEOUT_SECONDS,
        temperature: float = DEFAULT_TEMPERATURE,
        client: Any = None,
    ) -> None:
        if not api_key or not model:
            raise LLMNotConfiguredError(
                message="Chat assistant is not configured.",
                error_code="LLM_NOT_CONFIGURED",
            )
        self._model = model
        self._timeout_seconds = timeout_seconds
        self._temperature = temperature
        # HttpOptions.timeout is measured in milliseconds in google-genai.
        self._client = client or genai.Client(
            api_key=api_key,
            http_options=types.HttpOptions(timeout=int(timeout_seconds * 1000)),
        )

    async def generate(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        max_output_tokens: int = DEFAULT_MAX_OUTPUT_TOKENS,
        response_mime_type: str | None = None,
        response_schema: dict[str, Any] | None = None,
    ) -> LLMResponse:
        contents = _build_contents(messages)
        config_kwargs: dict[str, Any] = {
            "system_instruction": system_prompt,
            "max_output_tokens": max_output_tokens,
            "temperature": self._temperature,
        }
        if response_mime_type is not None:
            config_kwargs["response_mime_type"] = response_mime_type
        if response_schema is not None:
            config_kwargs["response_schema"] = response_schema
        config = types.GenerateContentConfig(**config_kwargs)

        start = time.perf_counter()
        try:
            response = await asyncio.wait_for(
                self._client.aio.models.generate_content(
                    model=self._model,
                    contents=contents,
                    config=config,
                ),
                timeout=self._timeout_seconds,
            )
        except LLMNotConfiguredError:
            raise
        except (asyncio.TimeoutError, TimeoutError) as exc:
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Gemini generate timed out: error_type=%s duration_ms=%.2f",
                type(exc).__name__,
                duration_ms,
            )
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            ) from exc
        except genai_errors.APIError as exc:
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Gemini API error: error_type=%s status_code=%s duration_ms=%.2f",
                type(exc).__name__,
                getattr(exc, "code", None),
                duration_ms,
            )
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            ) from exc
        except Exception as exc:
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Gemini generate failed: error_type=%s duration_ms=%.2f",
                type(exc).__name__,
                duration_ms,
            )
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            ) from exc

        text = (getattr(response, "text", None) or "").strip()
        if not text:
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Gemini returned empty response text: duration_ms=%.2f",
                duration_ms,
            )
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            )

        return LLMResponse(text=text, usage=_extract_usage(response))

    async def generate_with_tools(
        self,
        system_prompt: str,
        messages: list[dict[str, str]],
        tools: list[dict[str, Any]],
        mode: str = "ANY",
        max_output_tokens: int = DEFAULT_MAX_OUTPUT_TOKENS,
    ) -> LLMToolResponse:
        contents = _build_contents(messages)
        declarations = [
            types.FunctionDeclaration(
                name=str(t["name"]),
                description=str(t.get("description") or ""),
                parameters_json_schema=t["parameters"],
            )
            for t in tools
        ]
        mode_key = (mode or "ANY").strip().upper()
        fc_mode = getattr(
            types.FunctionCallingConfigMode,
            mode_key,
            types.FunctionCallingConfigMode.ANY,
        )

        config_kwargs: dict[str, Any] = {
            "system_instruction": system_prompt,
            "max_output_tokens": max_output_tokens,
            "temperature": self._temperature,
            "tool_config": types.ToolConfig(
                function_calling_config=types.FunctionCallingConfig(mode=fc_mode)
            ),
            "automatic_function_calling": types.AutomaticFunctionCallingConfig(
                disable=True
            ),
        }
        if declarations:
            config_kwargs["tools"] = [types.Tool(function_declarations=declarations)]

        config = types.GenerateContentConfig(**config_kwargs)

        start = time.perf_counter()
        try:
            response = await asyncio.wait_for(
                self._client.aio.models.generate_content(
                    model=self._model,
                    contents=contents,
                    config=config,
                ),
                timeout=self._timeout_seconds,
            )
        except LLMNotConfiguredError:
            raise
        except (asyncio.TimeoutError, TimeoutError) as exc:
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Gemini generate_with_tools timed out: error_type=%s duration_ms=%.2f",
                type(exc).__name__,
                duration_ms,
            )
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            ) from exc
        except genai_errors.APIError as exc:
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Gemini API error in generate_with_tools: error_type=%s status_code=%s duration_ms=%.2f",
                type(exc).__name__,
                getattr(exc, "code", None),
                duration_ms,
            )
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            ) from exc
        except Exception as exc:
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Gemini generate_with_tools failed: error_type=%s duration_ms=%.2f",
                type(exc).__name__,
                duration_ms,
            )
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            ) from exc

        tool_calls: list[dict[str, Any]] = []
        raw_calls = getattr(response, "function_calls", None) or []
        for fc in raw_calls:
            fc_name = getattr(fc, "name", None)
            if isinstance(fc_name, str) and fc_name.strip():
                raw_args = getattr(fc, "args", None)
                args_dict = dict(raw_args) if isinstance(raw_args, dict) else {}
                tool_calls.append({"name": fc_name.strip(), "args": args_dict})

        text = _extract_text_safely(response)
        return LLMToolResponse(
            text=text,
            tool_calls=tool_calls,
            usage=_extract_usage(response),
        )


def _extract_text_safely(response: Any) -> str:
    """Extract text parts without triggering non-text-part warnings on function_call responses."""
    candidates = getattr(response, "candidates", None)
    if candidates and isinstance(candidates, list) and len(candidates) > 0:
        content = getattr(candidates[0], "content", None)
        parts = getattr(content, "parts", None) if content is not None else None
        if parts:
            chunks = [
                part.text
                for part in parts
                if isinstance(getattr(part, "text", None), str)
                and not getattr(part, "thought", False)
            ]
            return "".join(chunks).strip()
        return ""
    raw_text = getattr(response, "text", None)
    return raw_text.strip() if isinstance(raw_text, str) else ""
