import logging

from app.agents.llm.base import LLMProvider
from app.agents.llm.gemini import (
    DEFAULT_TEMPERATURE,
    DEFAULT_TIMEOUT_SECONDS,
    GeminiProvider,
)
from app.core.config import get_settings
from app.core.errors import LLMNotConfiguredError

logger = logging.getLogger(__name__)

_llm_provider_override: LLMProvider | None = None
_cached_provider: tuple[tuple[str, str, str], LLMProvider] | None = None


def get_llm_provider() -> LLMProvider:
    """
    Resolve the configured LLMProvider from Settings.
    Raises 503 LLM_NOT_CONFIGURED (with a clear log line) if required settings are missing.
    """
    global _cached_provider

    if _llm_provider_override is not None:
        return _llm_provider_override

    settings = get_settings()
    provider_name = (settings.LLM_PROVIDER or "").strip()
    api_key = (settings.LLM_API_KEY or "").strip()
    model = (settings.LLM_MODEL or "").strip()

    missing: list[str] = []
    if not provider_name:
        missing.append("LLM_PROVIDER")
    if not api_key:
        missing.append("LLM_API_KEY")
    if not model:
        missing.append("LLM_MODEL")

    if missing:
        logger.error(
            "LLM is not configured: missing required setting(s): %s",
            ", ".join(missing),
        )
        raise LLMNotConfiguredError(
            message="AI assistant is not configured.",
            error_code="LLM_NOT_CONFIGURED",
        )

    provider_key = provider_name.lower()
    if provider_key != "gemini":
        logger.error(
            "LLM is not configured: unsupported LLM_PROVIDER '%s'",
            provider_name,
        )
        raise LLMNotConfiguredError(
            message="AI assistant is not configured.",
            error_code="LLM_NOT_CONFIGURED",
        )

    cache_key = (provider_key, api_key, model)
    if _cached_provider is not None and _cached_provider[0] == cache_key:
        return _cached_provider[1]

    instance = GeminiProvider(
        api_key=api_key,
        model=model,
        timeout_seconds=DEFAULT_TIMEOUT_SECONDS,
        temperature=DEFAULT_TEMPERATURE,
    )
    _cached_provider = (cache_key, instance)
    return instance


def set_llm_provider(provider: LLMProvider | None) -> None:
    """Override the LLMProvider (e.g. for testing with FakeLLMProvider)."""
    global _llm_provider_override, _cached_provider
    _llm_provider_override = provider
    _cached_provider = None
