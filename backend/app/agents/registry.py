from dataclasses import dataclass, field
from typing import Any, Awaitable, Callable, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.agents.medicine_reads import localize_digits

FORBIDDEN_LLM_ARG_FIELDS = frozenset({"user_id", "uid"})


class CardField(BaseModel):
    """Single label/value row displayed inside a confirmation card."""

    label: str
    value: str

    model_config = ConfigDict(extra="forbid")


class ConfirmationCard(BaseModel):
    """Localized confirmation card rendered in Flutter for staged write tools."""

    title: str
    fields: list[CardField] = Field(default_factory=list)
    warnings: list[str] = Field(default_factory=list)

    model_config = ConfigDict(extra="forbid")


@dataclass
class ToolResult:
    """Result returned by executing a read or write tool."""

    message: str
    items: list[dict[str, Any]] = field(default_factory=list)
    severity: str = "green"
    show_emergency_actions: bool = False
    guardian_notified: bool = False
    has_guardians: bool = False
    metadata: dict[str, Any] = field(default_factory=dict)


@dataclass
class PrepareWriteResult:
    """Result of preparing/resolving a write tool call before staging a confirmation card."""

    args: BaseModel | None = None
    card: ConfirmationCard | None = None
    clarifying_question: str | None = None
    reason_code: str = "clarification_needed"


@dataclass(frozen=True)
class ToolDefinition:
    """Definition of a registered agent tool."""

    name: str
    description: str
    args_model: type[BaseModel]
    kind: Literal["read", "write"]
    allowed_roles: tuple[str, ...]
    executor: Callable[..., Awaitable[ToolResult]]
    summariser: Callable[[BaseModel, str], ConfirmationCard] | None = None
    preparer: Callable[..., Awaitable[PrepareWriteResult]] | None = None


def get_internal_arg_fields(model: type[BaseModel]) -> frozenset[str]:
    """Return arg field names marked json_schema_extra={'internal': True} (hidden from LLM)."""
    internal: set[str] = set()
    for fname, finfo in model.model_fields.items():
        extra = finfo.json_schema_extra
        if isinstance(extra, dict) and extra.get("internal") is True:
            internal.add(fname)
    return frozenset(internal)


def _resolve_schema_refs(
    node: Any, defs: dict[str, Any], seen: frozenset[str] = frozenset()
) -> Any:
    """Recursively inline JSON Schema $ref pointers so Gemini declarations stay self-contained."""
    if isinstance(node, list):
        return [_resolve_schema_refs(item, defs, seen) for item in node]
    if not isinstance(node, dict):
        return node

    if "$ref" in node and isinstance(node["$ref"], str):
        ref = node["$ref"]
        if ref.startswith("#/$defs/"):
            def_name = ref[len("#/$defs/") :]
            if def_name in defs and def_name not in seen:
                resolved = _resolve_schema_refs(
                    dict(defs[def_name]), defs, seen | {def_name}
                )
                for k, v in node.items():
                    if k != "$ref":
                        resolved[k] = _resolve_schema_refs(v, defs, seen)
                return resolved

    out: dict[str, Any] = {}
    for key, val in node.items():
        if key in ("$defs", "title"):
            continue
        out[key] = _resolve_schema_refs(val, defs, seen)
    return out


def pydantic_model_to_json_schema(model: type[BaseModel]) -> dict[str, Any]:
    """Produce a clean, self-contained JSON schema for LLM function declarations."""
    raw = model.model_json_schema()
    defs = raw.get("$defs") or {}
    cleaned = _resolve_schema_refs(raw, defs)
    hidden_fields = FORBIDDEN_LLM_ARG_FIELDS | get_internal_arg_fields(model)
    props = cleaned.get("properties")
    if isinstance(props, dict):
        for hidden in hidden_fields:
            props.pop(hidden, None)
    req = cleaned.get("required")
    if isinstance(req, list):
        cleaned["required"] = [r for r in req if r not in hidden_fields]
    return cleaned


def combine_confirmation_cards(
    cards: list[ConfirmationCard],
    language: str = "en",
) -> ConfirmationCard:
    """Combine 1..5 per-item ConfirmationCards into one card."""
    if not cards:
        raise ValueError("Cannot build confirmation card with empty items")
    if len(cards) == 1:
        return cards[0]

    combined_fields: list[CardField] = []
    combined_warnings: list[str] = []
    seen_warnings: set[str] = set()

    for idx, item_card in enumerate(cards, start=1):
        idx_label = localize_digits(str(idx), language)
        for fld in item_card.fields:
            combined_fields.append(
                CardField(label=f"#{idx_label} {fld.label}", value=fld.value)
            )
        for warning in item_card.warnings:
            if warning and warning not in seen_warnings:
                seen_warnings.add(warning)
                combined_warnings.append(warning)

    count_label = localize_digits(str(len(cards)), language)
    return ConfirmationCard(
        title=f"{cards[0].title} ({count_label})",
        fields=combined_fields,
        warnings=combined_warnings,
    )


def build_confirmation_card(
    tool_def: ToolDefinition,
    validated_items: list[BaseModel],
    language: str,
) -> ConfirmationCard:
    """Build a localized ConfirmationCard from 1..5 validated write tool items."""
    if tool_def.summariser is None:
        raise ValueError(f"Write tool '{tool_def.name}' has no summariser")
    if not validated_items:
        raise ValueError("Cannot build confirmation card with empty items")

    cards = [tool_def.summariser(item, language) for item in validated_items]
    return combine_confirmation_cards(cards, language)


class ToolRegistry:
    """Central registry for agent tools with role filtering and LLM declaration export."""

    def __init__(self) -> None:
        self._tools: dict[str, ToolDefinition] = {}

    def register(self, tool_def: ToolDefinition) -> ToolDefinition:
        if not tool_def.name or not tool_def.name.strip():
            raise ValueError("Tool name must be non-empty")
        forbidden_found = [
            f for f in tool_def.args_model.model_fields if f in FORBIDDEN_LLM_ARG_FIELDS
        ]
        if forbidden_found:
            raise ValueError(
                f"Tool '{tool_def.name}' args_model must not declare user identity fields: {forbidden_found}"
            )
        if tool_def.kind == "write" and tool_def.summariser is None:
            raise ValueError(f"Write tool '{tool_def.name}' must provide a summariser")
        self._tools[tool_def.name] = tool_def
        return tool_def

    def tool(
        self,
        *,
        name: str,
        description: str,
        args_model: type[BaseModel],
        kind: Literal["read", "write"],
        allowed_roles: tuple[str, ...],
        summariser: Callable[[BaseModel, str], ConfirmationCard] | None = None,
        preparer: Callable[..., Awaitable[PrepareWriteResult]] | None = None,
    ) -> Callable[
        [Callable[..., Awaitable[ToolResult]]], Callable[..., Awaitable[ToolResult]]
    ]:
        """Decorator that registers an async executor function as a ToolDefinition."""

        def decorator(
            fn: Callable[..., Awaitable[ToolResult]],
        ) -> Callable[..., Awaitable[ToolResult]]:
            self.register(
                ToolDefinition(
                    name=name,
                    description=description,
                    args_model=args_model,
                    kind=kind,
                    allowed_roles=allowed_roles,
                    executor=fn,
                    summariser=summariser,
                    preparer=preparer,
                )
            )
            return fn

        return decorator

    def get(self, name: str) -> ToolDefinition | None:
        return self._tools.get(name)

    def list_for_role(self, role: str) -> list[ToolDefinition]:
        return [t for t in self._tools.values() if role in t.allowed_roles]

    def get_declarations(self, role: str) -> list[dict[str, Any]]:
        return [
            {
                "name": tool_def.name,
                "description": tool_def.description,
                "parameters": pydantic_model_to_json_schema(tool_def.args_model),
            }
            for tool_def in self.list_for_role(role)
        ]

    def clone(self) -> "ToolRegistry":
        cloned = ToolRegistry()
        for tool_def in self._tools.values():
            cloned.register(tool_def)
        return cloned


class ReplyArgs(BaseModel):
    """Arguments for the reply tool that replaces JSON-schema triage responses."""

    severity: Literal["green", "yellow", "red"] = Field(
        ...,
        description="Clinical triage severity: green (routine/mild), yellow (see a doctor soon), or red (emergency/self-harm).",
    )
    reason_code: str = Field(
        ...,
        description="Short lowercase snake_case code describing the clinical or conversational reason (e.g. mild_headache, persistent_fever, general_guidance, self_harm).",
    )
    text: str = Field(
        ...,
        description="Plain-text, warm, concise reply in the patient's language (no markdown).",
    )

    model_config = ConfigDict(extra="ignore")

    @field_validator("severity", mode="before")
    @classmethod
    def _normalize_severity(cls, v: Any) -> Any:
        if isinstance(v, str):
            return v.strip().lower()
        return v

    @field_validator("reason_code", "text")
    @classmethod
    def _require_non_blank(cls, v: str) -> str:
        cleaned = v.strip()
        if not cleaned:
            raise ValueError("Field cannot be blank")
        return cleaned


def _register_reply_tool(registry: ToolRegistry) -> None:
    @registry.tool(
        name="reply",
        description=(
            "Send a plain-text reply to the user with a triage severity classification "
            "('green', 'yellow', or 'red') and a short snake_case reason_code."
        ),
        args_model=ReplyArgs,
        kind="read",
        allowed_roles=("patient", "guardian", "doctor", "admin"),
    )
    async def reply_executor(
        *,
        user_id: str | None = None,
        args: ReplyArgs,
        language: str = "bn",
        now: Any = None,
    ) -> ToolResult:
        return ToolResult(
            message=args.text,
            severity=args.severity,
            show_emergency_actions=args.severity == "red",
            metadata={"reason_code": args.reason_code},
        )


def create_default_registry() -> ToolRegistry:
    """Create the default ToolRegistry with reply and domain tools (Medicine & Readings)."""
    registry = ToolRegistry()
    _register_reply_tool(registry)

    from app.agents.tools import register_all_tools

    register_all_tools(registry)
    return registry


_default_registry: ToolRegistry | None = None


def get_tool_registry() -> ToolRegistry:
    """Return the active ToolRegistry singleton."""
    global _default_registry
    if _default_registry is None:
        _default_registry = create_default_registry()
    return _default_registry


def set_tool_registry(registry: ToolRegistry | None) -> None:
    """Override the active ToolRegistry (e.g. for isolated unit/integration tests)."""
    global _default_registry
    _default_registry = registry


def register_tool(
    *,
    name: str,
    description: str,
    args_model: type[BaseModel],
    kind: Literal["read", "write"],
    allowed_roles: tuple[str, ...],
    summariser: Callable[[BaseModel, str], ConfirmationCard] | None = None,
    preparer: Callable[..., Awaitable[PrepareWriteResult]] | None = None,
) -> Callable[
    [Callable[..., Awaitable[ToolResult]]], Callable[..., Awaitable[ToolResult]]
]:
    """Module-level decorator registering a tool on the active ToolRegistry."""
    return get_tool_registry().tool(
        name=name,
        description=description,
        args_model=args_model,
        kind=kind,
        allowed_roles=allowed_roles,
        summariser=summariser,
        preparer=preparer,
    )
