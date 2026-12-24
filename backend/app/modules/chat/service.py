import asyncio
from datetime import datetime, timedelta
import logging
import time
from typing import Any
import uuid

from fastapi import Depends

from app.agents.base import AgentInput, AgentOutput
from app.agents.confirmation import match_confirmation
from app.agents.doctor_match import (
    YELLOW_CHAT_SUGGESTION_LIMIT,
    get_doctor_match_service,
    to_chat_doctor_card,
)
from app.agents.guardian_alert import GuardianAlertAgent, get_guardian_alert_agent
from app.agents.orchestrator import AgentOrchestrator, get_orchestrator
from app.agents.registry import ToolRegistry, ToolResult, get_tool_registry
from app.agents.runtime import (
    DOCTOR_TOOL_NAMES,
    MEDICINE_TOOL_NAMES,
    PENDING_ACTION_TTL_MINUTES,
    PendingActionProposal,
    strip_forbidden_args,
    use_execution_identity,
)
from app.agents.safety_rules import max_severity
from app.core.config import get_settings
from app.core.datetime_utils import (
    DHAKA_TZ,
    now_dhaka,
    parse_datetime_dhaka,
    to_iso_dhaka,
)
from app.core.errors import (
    AuthorizationError,
    ConflictError,
    LLMError,
    LLMNotConfiguredError,
    NotFoundError,
)
from app.core.security import User
from app.modules.chat.repository import ChatRepository, get_chat_repository
from app.modules.chat.schemas import SendMessageRequest
from app.modules.medicine.repository import MedicineRepository, get_medicine_repository

logger = logging.getLogger(__name__)

SESSION_TITLE_MAX_LEN = 40
HISTORY_MESSAGE_LIMIT = 10


def _normalize_now(now: datetime | None) -> datetime:
    if now is None:
        return now_dhaka()
    if now.tzinfo is None:
        return now.replace(tzinfo=DHAKA_TZ)
    return now.astimezone(DHAKA_TZ)


def _seconds_until_dhaka_midnight(now_dt: datetime) -> int:
    next_day = now_dt.date() + timedelta(days=1)
    next_midnight = datetime(
        next_day.year, next_day.month, next_day.day, 0, 0, 0, tzinfo=DHAKA_TZ
    )
    return max(1, int((next_midnight - now_dt).total_seconds()))


def _pick_newer_reading(
    first: dict[str, Any] | None,
    second: dict[str, Any] | None,
) -> dict[str, Any] | None:
    """Select the reading dict with the newer measured_at timestamp."""
    if not isinstance(first, dict):
        return second if isinstance(second, dict) else None
    if not isinstance(second, dict):
        return first
    dt_first = parse_datetime_dhaka(first.get("measured_at"))
    dt_second = parse_datetime_dhaka(second.get("measured_at"))
    if dt_first is None:
        return second
    if dt_second is None:
        return first
    return second if dt_second > dt_first else first


def _cancel_message_text(language: str) -> str:
    if isinstance(language, str) and language.strip().lower() == "en":
        return "Okay, I cancelled that change."
    return "ঠিক আছে, আমি এই পরিবর্তনটি বাতিল করেছি।"


def _default_confirm_result_text(language: str) -> str:
    if isinstance(language, str) and language.strip().lower() == "en":
        return "Done, your change has been saved."
    return "হয়েছে, আপনার পরিবর্তনটি সংরক্ষণ করা হয়েছে।"


class ChatService:
    """Business logic for patient AI chat sessions, rate limiting, pending actions, and persistence."""

    def __init__(
        self,
        chat_repo: ChatRepository | None = None,
        orchestrator: AgentOrchestrator | None = None,
        medicine_repo: MedicineRepository | None = None,
        guardian_alert_agent: GuardianAlertAgent | None = None,
        registry: ToolRegistry | None = None,
    ) -> None:
        self.chat_repo = (
            get_chat_repository()
            if chat_repo is None or hasattr(chat_repo, "dependency")
            else chat_repo
        )
        self.orchestrator = (
            get_orchestrator()
            if orchestrator is None or hasattr(orchestrator, "dependency")
            else orchestrator
        )
        self.medicine_repo = (
            get_medicine_repository()
            if medicine_repo is None or hasattr(medicine_repo, "dependency")
            else medicine_repo
        )
        self.guardian_alert_agent = (
            get_guardian_alert_agent()
            if guardian_alert_agent is None
            or hasattr(guardian_alert_agent, "dependency")
            else guardian_alert_agent
        )
        self._registry = (
            None
            if registry is None or hasattr(registry, "dependency")
            else registry
        )

    def _resolve_registry(self) -> ToolRegistry:
        if self._registry is not None:
            return self._registry
        return get_tool_registry()

    async def _load_triage_context(
        self, user_id: str, now_dt: datetime, now_iso: str
    ) -> dict[str, Any]:
        """
        Load anonymized latest_sugar and latest_bp from daily_summaries
        (today, plus yesterday if within the first 6 hours after midnight).
        Never includes PII.
        """
        today_str = now_dt.strftime("%Y-%m-%d")
        latest_sugar: dict[str, Any] | None = None
        latest_bp: dict[str, Any] | None = None

        try:
            today_summary = await self.medicine_repo.get_daily_summary(
                user_id, today_str
            )
            if isinstance(today_summary, dict):
                if isinstance(today_summary.get("latest_sugar"), dict):
                    latest_sugar = today_summary["latest_sugar"]
                if isinstance(today_summary.get("latest_bp"), dict):
                    latest_bp = today_summary["latest_bp"]

            if now_dt.hour < 6:
                yesterday_str = (now_dt - timedelta(days=1)).strftime("%Y-%m-%d")
                yest_summary = await self.medicine_repo.get_daily_summary(
                    user_id, yesterday_str
                )
                if isinstance(yest_summary, dict):
                    latest_sugar = _pick_newer_reading(
                        latest_sugar, yest_summary.get("latest_sugar")
                    )
                    latest_bp = _pick_newer_reading(
                        latest_bp, yest_summary.get("latest_bp")
                    )
        except Exception as exc:
            logger.warning(
                "Failed to load daily_summary context for triage: error_type=%s",
                type(exc).__name__,
            )

        return {
            "latest_sugar": latest_sugar,
            "latest_bp": latest_bp,
            "now": now_iso,
        }

    async def _handle_guardian_alerts(
        self,
        *,
        user_id: str,
        session_id: str,
        final_severity: str,
        reason_code: str,
        rule_ids: list[str],
        notify_guardian: bool,
        location_dict: dict[str, float] | None,
        now_dt: datetime,
    ) -> tuple[bool, bool]:
        is_self_harm = reason_code == "self_harm" or "self_harm" in rule_ids
        guardian_notified = False
        has_guardians = False
        try:
            if final_severity == "red" and (is_self_harm or not notify_guardian):
                logger.info(
                    "Guardian alert suppressed: rule_ids=%s",
                    rule_ids or [reason_code],
                )
                has_guardians = await self.guardian_alert_agent.has_active_guardians(
                    user_id
                )
                guardian_notified = False
            elif final_severity == "red" and notify_guardian:
                alert_res = await self.guardian_alert_agent.send_emergency_alert(
                    patient_id=user_id,
                    source="chat",
                    location=location_dict,
                    now=now_dt,
                )
                guardian_notified = bool(alert_res.get("guardian_notified", False))
                has_guardians = bool(alert_res.get("has_guardians", False))
            elif final_severity == "yellow":
                alert_res = await self.guardian_alert_agent.send_yellow_triage_alert(
                    patient_id=user_id,
                    source="chat",
                    now=now_dt,
                )
                guardian_notified = bool(alert_res.get("guardian_notified", False))
                has_guardians = bool(alert_res.get("has_guardians", False))
            else:
                has_guardians = await self.guardian_alert_agent.has_active_guardians(
                    user_id
                )
                guardian_notified = False
        except Exception as exc:
            logger.warning(
                "Guardian alert handling failed for session_id=%s: %s",
                session_id,
                type(exc).__name__,
            )
        return guardian_notified, has_guardians

    async def _persist_and_respond(
        self,
        *,
        user: User,
        session_id: str,
        is_new_session: bool,
        message_text: str,
        language: str,
        agent_output: AgentOutput,
        location_dict: dict[str, float] | None,
        now_dt: datetime,
        now_iso: str,
        duration_ms: float,
    ) -> dict[str, Any]:
        user_msg_id = f"msg-{uuid.uuid4().hex[:12]}"
        assistant_msg_id = f"msg-{uuid.uuid4().hex[:12]}"

        final_severity = agent_output.severity or "green"
        meta = dict(agent_output.metadata or {})
        proposal = meta.pop("_pending_action_proposal", None)
        reason_code = str(meta.get("reason_code") or "general_guidance")
        show_emergency_actions = bool(
            meta.get("show_emergency_actions", final_severity == "red")
        )
        suggest_doctor = bool(
            meta.get("suggest_doctor", final_severity == "yellow")
        )
        rule_ids = list(meta.get("rule_ids") or [])
        raw_agent = meta.get("agent")
        if raw_agent in ("medicine", "doctor", "general", "triage"):
            agent_name = str(raw_agent)
        else:
            agent_name = "triage" if final_severity in ("yellow", "red") else "general"
        meta["agent"] = agent_name

        raw_doctor_results = meta.get("doctor_results")
        doctor_results_out = (
            list(raw_doctor_results)[:5]
            if isinstance(raw_doctor_results, list)
            else None
        )

        raw_action = meta.get("action")
        action_out = dict(raw_action) if isinstance(raw_action, dict) else None

        doctor_suggestions_out: list[dict[str, Any]] | None = None
        if final_severity == "yellow" and suggest_doctor:
            try:
                suggestion_res = await asyncio.wait_for(
                    get_doctor_match_service().suggest_for_patient(
                        user_id=user.uid,
                        user_doc=user.__dict__,
                        triage_reason_code=reason_code,
                        limit=YELLOW_CHAT_SUGGESTION_LIMIT,
                        language=language,
                    ),
                    timeout=2.0,
                )
                raw_suggestions = suggestion_res.get("suggestions") or []
                doctor_suggestions_out = [
                    to_chat_doctor_card(doc)
                    for doc in raw_suggestions[:YELLOW_CHAT_SUGGESTION_LIMIT]
                ]
                meta["doctor_suggestions"] = doctor_suggestions_out
            except Exception as exc:
                logger.warning(
                    "Doctor suggestions lookup failed for session_id=%s: error_type=%s",
                    session_id,
                    type(exc).__name__,
                )
                doctor_suggestions_out = None

        raw_suggested = meta.get("suggested_action")
        suggested_action = (
            "open_medicine_tab" if raw_suggested == "open_medicine_tab" else None
        )
        meta["suggested_action"] = suggested_action

        pending_action_out: dict[str, Any] | None = None
        if isinstance(proposal, PendingActionProposal):
            action_id = f"act-{uuid.uuid4().hex[:12]}"
            expires_iso = to_iso_dhaka(
                now_dt + timedelta(minutes=PENDING_ACTION_TTL_MINUTES)
            )
            action_doc: dict[str, Any] = {
                "id": action_id,
                "tool": proposal.tool,
                "args": proposal.args,
                "items": proposal.items,
                "card": proposal.card,
                "status": "pending",
                "session_id": session_id,
                "created_at": now_iso,
                "expires_at": expires_iso,
                "result": None,
                "confirmed_at": None,
            }
            await self.chat_repo.create_pending_action(
                user_id=user.uid,
                session_id=session_id,
                action_doc=action_doc,
                now_iso=now_iso,
            )
            meta["pending_action_id"] = action_id
            meta["pending_tool"] = proposal.tool
            pending_action_out = {
                "id": action_id,
                "title": proposal.card.get("title", ""),
                "fields": proposal.card.get("fields", []),
                "warnings": proposal.card.get("warnings", []),
                "expires_at": expires_iso,
            }
            logger.info(
                "Pending action created: action_id=%s session_id=%s tool=%s item_count=%d",
                action_id,
                session_id,
                proposal.tool,
                len(proposal.items),
            )

        user_msg_doc: dict[str, Any] = {
            "id": user_msg_id,
            "role": "user",
            "content": message_text,
            "language": language,
            "severity": None,
            "metadata": {},
            "created_at": now_iso,
        }
        assistant_msg_doc: dict[str, Any] = {
            "id": assistant_msg_id,
            "role": "assistant",
            "content": agent_output.response_text,
            "language": language,
            "severity": final_severity,
            "metadata": meta,
            "created_at": now_iso,
        }

        title = message_text[:SESSION_TITLE_MAX_LEN] if is_new_session else None
        last_docs_for_session = (
            doctor_results_out
            if doctor_results_out is not None
            else (doctor_suggestions_out if doctor_suggestions_out else None)
        )
        await self.chat_repo.save_turn(
            user_id=user.uid,
            session_id=session_id,
            is_new_session=is_new_session,
            title=title,
            user_msg_doc=user_msg_doc,
            assistant_msg_doc=assistant_msg_doc,
            now_iso=now_iso,
            last_doctor_results=last_docs_for_session,
        )

        notify_guardian = bool(meta.get("notify_guardian", False))
        guardian_notified, has_guardians = await self._handle_guardian_alerts(
            user_id=user.uid,
            session_id=session_id,
            final_severity=final_severity,
            reason_code=reason_code,
            rule_ids=rule_ids,
            notify_guardian=notify_guardian,
            location_dict=location_dict,
            now_dt=now_dt,
        )

        usage = agent_output.usage
        logger.info(
            "Chat message processed: session_id=%s user_msg_id=%s assistant_msg_id=%s "
            "severity=%s rule_ids=%s duration_ms=%.2f prompt_tokens=%s completion_tokens=%s total_tokens=%s",
            session_id,
            user_msg_id,
            assistant_msg_id,
            final_severity,
            rule_ids,
            duration_ms,
            usage.prompt_tokens if usage else None,
            usage.completion_tokens if usage else None,
            usage.total_tokens if usage else None,
        )

        return {
            "session_id": session_id,
            "user_message": {
                "id": user_msg_doc["id"],
                "role": "user",
                "content": user_msg_doc["content"],
                "created_at": user_msg_doc["created_at"],
            },
            "assistant_message": {
                "id": assistant_msg_doc["id"],
                "role": "assistant",
                "content": assistant_msg_doc["content"],
                "severity": assistant_msg_doc["severity"],
                "metadata": assistant_msg_doc["metadata"],
                "created_at": assistant_msg_doc["created_at"],
            },
            "severity": final_severity,
            "reason_code": reason_code,
            "agent": agent_name,
            "suggested_action": suggested_action,
            "show_emergency_actions": show_emergency_actions,
            "suggest_doctor": suggest_doctor,
            "guardian_notified": guardian_notified,
            "has_guardians": has_guardians,
            "pending_action": pending_action_out,
            "doctor_results": doctor_results_out,
            "doctor_suggestions": doctor_suggestions_out,
            "action": action_out,
        }

    async def send_message(
        self,
        user: User,
        data: SendMessageRequest,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        now_iso = to_iso_dhaka(now_dt)
        date_str = now_dt.strftime("%Y-%m-%d")
        retry_after_seconds = _seconds_until_dhaka_midnight(now_dt)
        settings = get_settings()

        message_text = data.message or ""
        is_new_session = data.session_id is None

        if is_new_session:
            session_id = f"session-{uuid.uuid4().hex[:12]}"
            history: list[dict[str, str]] = []
        else:
            session_id = data.session_id or ""
            existing = await self.chat_repo.get_session(user.uid, session_id)
            if not existing:
                raise NotFoundError(
                    message="Chat session not found",
                    error_code="NOT_FOUND",
                )
            recent_docs = await self.chat_repo.get_recent_messages(
                user_id=user.uid,
                session_id=session_id,
                limit=HISTORY_MESSAGE_LIMIT,
            )
            history = [
                {
                    "role": str(m.get("role") or "user"),
                    "content": str(m.get("content") or ""),
                }
                for m in recent_docs
            ]

        language = "en" if getattr(user, "language", None) == "en" else "bn"
        location_dict = (
            {"lat": data.location.lat, "lng": data.location.lng}
            if data.location is not None
            else None
        )
        triage_context = await self._load_triage_context(
            user_id=user.uid,
            now_dt=now_dt,
            now_iso=now_iso,
        )
        agent_input = AgentInput(
            message=message_text,
            language=language,
            history=history,
            conversation_id=session_id,
            context=triage_context,
        )

        start = time.perf_counter()

        # Step 1: Deterministic RED safety rules FIRST (never wait for pending confirmation).
        rule_eval = self.orchestrator.evaluate_rules(agent_input)
        if rule_eval.severity == "red":
            red_output = self.orchestrator.build_red_output(rule_eval)
            duration_ms = (time.perf_counter() - start) * 1000
            logger.info(
                "Triage completed: rule_ids=%s severity=%s rule_duration_ms=%.2f "
                "llm_duration_ms=0.00 total_duration_ms=%.2f",
                rule_eval.rule_ids,
                rule_eval.severity,
                rule_eval.duration_ms,
                duration_ms,
            )
            return await self._persist_and_respond(
                user=user,
                session_id=session_id,
                is_new_session=is_new_session,
                message_text=message_text,
                language=language,
                agent_output=red_output,
                location_dict=location_dict,
                now_dt=now_dt,
                now_iso=now_iso,
                duration_ms=duration_ms,
            )

        # Step 2: Deterministic yes/no confirmation check when an active pending action exists.
        if not is_new_session:
            active_action = await self.chat_repo.get_active_pending_action(
                user_id=user.uid,
                session_id=session_id,
                now_dt=now_dt,
            )
            if active_action is not None:
                decision = match_confirmation(message_text)
                if decision == "yes":
                    user_msg_doc = {
                        "id": f"msg-{uuid.uuid4().hex[:12]}",
                        "role": "user",
                        "content": message_text,
                        "language": language,
                        "severity": None,
                        "metadata": {},
                        "created_at": now_iso,
                    }
                    confirmed = await self._execute_confirm(
                        user=user,
                        action_id=active_action["id"],
                        now_dt=now_dt,
                        now_iso=now_iso,
                        user_msg_doc=user_msg_doc,
                    )
                    has_guardians = await self._safe_has_guardians(user.uid)
                    confirm_sev = confirmed["severity"]
                    confirm_tool = str(active_action.get("tool") or "")
                    confirm_agent = (
                        "medicine"
                        if confirm_tool in MEDICINE_TOOL_NAMES and confirm_sev != "red"
                        else (
                            "doctor"
                            if confirm_tool in DOCTOR_TOOL_NAMES and confirm_sev != "red"
                            else ("triage" if confirm_sev in ("yellow", "red") else "general")
                        )
                    )
                    confirm_suggested = (
                        "open_medicine_tab" if confirm_agent == "medicine" else None
                    )
                    return {
                        "session_id": session_id,
                        "user_message": {
                            "id": user_msg_doc["id"],
                            "role": "user",
                            "content": user_msg_doc["content"],
                            "created_at": user_msg_doc["created_at"],
                        },
                        "assistant_message": confirmed["assistant_message"],
                        "severity": confirm_sev,
                        "reason_code": "action_confirmed",
                        "agent": confirm_agent,
                        "suggested_action": confirm_suggested,
                        "show_emergency_actions": confirmed["show_emergency_actions"],
                        "suggest_doctor": confirm_sev == "yellow",
                        "guardian_notified": confirmed["guardian_notified"],
                        "has_guardians": has_guardians,
                        "pending_action": None,
                        "doctor_suggestions": None,
                        "action": None,
                    }
                if decision == "no":
                    user_msg_doc = {
                        "id": f"msg-{uuid.uuid4().hex[:12]}",
                        "role": "user",
                        "content": message_text,
                        "language": language,
                        "severity": None,
                        "metadata": {},
                        "created_at": now_iso,
                    }
                    cancelled = await self._execute_cancel(
                        user=user,
                        action_id=active_action["id"],
                        now_dt=now_dt,
                        now_iso=now_iso,
                        user_msg_doc=user_msg_doc,
                    )
                    has_guardians = await self._safe_has_guardians(user.uid)
                    cancel_tool = str(active_action.get("tool") or "")
                    cancel_agent = (
                        "medicine"
                        if cancel_tool in MEDICINE_TOOL_NAMES
                        else ("doctor" if cancel_tool in DOCTOR_TOOL_NAMES else "general")
                    )
                    return {
                        "session_id": session_id,
                        "user_message": {
                            "id": user_msg_doc["id"],
                            "role": "user",
                            "content": user_msg_doc["content"],
                            "created_at": user_msg_doc["created_at"],
                        },
                        "assistant_message": cancelled["assistant_message"],
                        "severity": "green",
                        "reason_code": "action_cancelled",
                        "agent": cancel_agent,
                        "suggested_action": None,
                        "show_emergency_actions": False,
                        "suggest_doctor": False,
                        "guardian_notified": False,
                        "has_guardians": has_guardians,
                        "pending_action": None,
                        "doctor_suggestions": None,
                        "action": None,
                    }

        # Step 3: Deterministic medicine read fast-path (Slice 4.3; zero LLM call, no quota charge).
        with use_execution_identity(
            user_id=user.uid,
            role=getattr(user, "role", "patient"),
            now=now_dt,
            session_id=session_id,
        ):
            fast_output = await self.orchestrator.try_read_fast_path(agent_input)
        if fast_output is not None:
            duration_ms = (time.perf_counter() - start) * 1000
            return await self._persist_and_respond(
                user=user,
                session_id=session_id,
                is_new_session=is_new_session,
                message_text=message_text,
                language=language,
                agent_output=fast_output,
                location_dict=location_dict,
                now_dt=now_dt,
                now_iso=now_iso,
                duration_ms=duration_ms,
            )

        # Step 4: Single LLM tool-calling call (daily quota counts LLM calls only).
        self.orchestrator.ensure_configured_if_needed(agent_input)

        await self.chat_repo.increment_daily_usage(
            user_id=user.uid,
            date_str=date_str,
            daily_limit=settings.LLM_DAILY_LIMIT_PER_USER,
            now_iso=now_iso,
            retry_after_seconds=retry_after_seconds,
        )

        llm_start = time.perf_counter()
        try:
            with use_execution_identity(
                user_id=user.uid,
                role=getattr(user, "role", "patient"),
                now=now_dt,
                session_id=session_id,
            ):
                agent_output = await self.orchestrator.handle(agent_input)
        except LLMNotConfiguredError:
            await self._safe_refund(user.uid, date_str, now_iso)
            raise
        except Exception as exc:
            duration_ms = (time.perf_counter() - llm_start) * 1000
            await self._safe_refund(user.uid, date_str, now_iso)
            logger.warning(
                "Chat LLM call failed: session_id=%s error_type=%s duration_ms=%.2f",
                session_id,
                type(exc).__name__,
                duration_ms,
            )
            if isinstance(exc, LLMError):
                raise
            raise LLMError(
                message="AI assistant is temporarily unavailable. Please try again later.",
                error_code="LLM_UNAVAILABLE",
            ) from exc

        duration_ms = (time.perf_counter() - start) * 1000
        return await self._persist_and_respond(
            user=user,
            session_id=session_id,
            is_new_session=is_new_session,
            message_text=message_text,
            language=language,
            agent_output=agent_output,
            location_dict=location_dict,
            now_dt=now_dt,
            now_iso=now_iso,
            duration_ms=duration_ms,
        )

    async def _safe_has_guardians(self, user_id: str) -> bool:
        try:
            return await self.guardian_alert_agent.has_active_guardians(user_id)
        except Exception:
            return False

    async def confirm_action(
        self,
        user: User,
        action_id: str,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        now_iso = to_iso_dhaka(now_dt)
        return await self._execute_confirm(
            user=user,
            action_id=action_id,
            now_dt=now_dt,
            now_iso=now_iso,
            user_msg_doc=None,
        )

    async def _execute_confirm(
        self,
        *,
        user: User,
        action_id: str,
        now_dt: datetime,
        now_iso: str,
        user_msg_doc: dict[str, Any] | None,
    ) -> dict[str, Any]:
        start = time.perf_counter()
        claim_state, action_doc = await self.chat_repo.claim_pending_action_for_confirm(
            user_id=user.uid,
            action_id=action_id,
            now_dt=now_dt,
            now_iso=now_iso,
        )
        if claim_state == "expired":
            raise ConflictError(
                message="Action has expired",
                error_code="ACTION_EXPIRED",
            )

        session_id = str(action_doc.get("session_id") or "")
        tool_name = str(action_doc.get("tool") or "")

        if claim_state == "already_confirmed":
            stored_msg = action_doc.get("assistant_message") or {
                "id": f"msg-{uuid.uuid4().hex[:12]}",
                "role": "assistant",
                "content": (action_doc.get("result") or {}).get("message", ""),
                "severity": action_doc.get("severity", "green"),
                "metadata": {
                    "action_id": action_id,
                    "action_status": "confirmed",
                    "tool": tool_name,
                },
                "created_at": action_doc.get("confirmed_at") or now_iso,
            }
            duration_ms = (time.perf_counter() - start) * 1000
            logger.info(
                "Pending action confirm replayed: action_id=%s tool=%s status=confirmed duration_ms=%.2f",
                action_id,
                tool_name,
                duration_ms,
            )
            return {
                "action_id": action_id,
                "status": "confirmed",
                "session_id": session_id,
                "result": action_doc.get("result") or {"message": "", "items": []},
                "assistant_message": {
                    "id": stored_msg["id"],
                    "role": "assistant",
                    "content": stored_msg["content"],
                    "severity": stored_msg.get("severity", "green"),
                    "metadata": stored_msg.get("metadata", {}),
                    "created_at": stored_msg["created_at"],
                },
                "severity": action_doc.get("severity", "green"),
                "show_emergency_actions": bool(
                    action_doc.get("show_emergency_actions", False)
                ),
                "guardian_notified": bool(
                    action_doc.get("guardian_notified", False)
                ),
                "has_guardians": bool(
                    action_doc.get("has_guardians", False)
                ),
            }

        # Execute tool(s) server-side using authenticated user.uid.
        registry = self._resolve_registry()
        role = getattr(user, "role", "patient")
        language = "en" if getattr(user, "language", None) == "en" else "bn"
        tool_def = registry.get(tool_name)
        if tool_def is None:
            await self.chat_repo.fail_pending_action(user.uid, action_id, now_iso)
            raise NotFoundError(
                message="Tool for pending action is not registered",
                error_code="NOT_FOUND",
            )
        if role not in tool_def.allowed_roles:
            await self.chat_repo.fail_pending_action(user.uid, action_id, now_iso)
            raise AuthorizationError(
                message="You are not allowed to execute this action",
                error_code="FORBIDDEN",
            )

        raw_items = action_doc.get("items") or [
            {"tool": tool_name, "args": action_doc.get("args") or {}}
        ]
        results: list[ToolResult] = []
        try:
            for entry in raw_items:
                item_tool_name = str(entry.get("tool") or tool_name)
                item_tool = registry.get(item_tool_name)
                if item_tool is None or role not in item_tool.allowed_roles:
                    raise AuthorizationError(
                        message="Tool is not allowed for this user",
                        error_code="FORBIDDEN",
                    )
                cleaned_args = strip_forbidden_args(entry.get("args"))
                validated_args = item_tool.args_model.model_validate(cleaned_args)
                res = await item_tool.executor(
                    user_id=user.uid,
                    args=validated_args,
                    language=language,
                    now=now_dt,
                )
                results.append(res)
        except Exception:
            await self.chat_repo.fail_pending_action(user.uid, action_id, now_iso)
            duration_ms = (time.perf_counter() - start) * 1000
            logger.warning(
                "Pending action execution failed: action_id=%s tool=%s status=failed duration_ms=%.2f",
                action_id,
                tool_name,
                duration_ms,
            )
            raise

        messages = [r.message.strip() for r in results if r.message and r.message.strip()]
        combined_message = (
            " ".join(messages) if messages else _default_confirm_result_text(language)
        )
        combined_items: list[dict[str, Any]] = []
        for r in results:
            if r.items:
                combined_items.extend(r.items)

        final_severity = max_severity(*(r.severity for r in results))
        show_emergency_actions = (
            any(r.show_emergency_actions for r in results) or final_severity == "red"
        )
        guardian_notified = any(r.guardian_notified for r in results)
        has_guardians = any(r.has_guardians for r in results)

        result_doc = {
            "message": combined_message,
            "items": combined_items,
        }
        assistant_msg_id = f"msg-{uuid.uuid4().hex[:12]}"
        msg_metadata: dict[str, Any] = {
            "action_id": action_id,
            "action_status": "confirmed",
            "tool": tool_name,
        }
        if final_severity == "red":
            msg_metadata["show_emergency_actions"] = True
            msg_metadata["guardian_notified"] = guardian_notified
            msg_metadata["has_guardians"] = has_guardians
        assistant_msg_doc = {
            "id": assistant_msg_id,
            "role": "assistant",
            "content": combined_message,
            "language": language,
            "severity": final_severity,
            "metadata": msg_metadata,
            "created_at": now_iso,
        }
        confirmed_meta = {
            "severity": final_severity,
            "show_emergency_actions": show_emergency_actions,
            "guardian_notified": guardian_notified,
            "has_guardians": has_guardians,
        }

        await self.chat_repo.complete_pending_action_confirm(
            user_id=user.uid,
            action_id=action_id,
            session_id=session_id,
            result_doc=result_doc,
            assistant_msg_doc=assistant_msg_doc,
            confirmed_meta=confirmed_meta,
            now_iso=now_iso,
            user_msg_doc=user_msg_doc,
        )

        duration_ms = (time.perf_counter() - start) * 1000
        logger.info(
            "Pending action confirmed: action_id=%s tool=%s item_count=%d status=confirmed duration_ms=%.2f",
            action_id,
            tool_name,
            len(results),
            duration_ms,
        )

        return {
            "action_id": action_id,
            "status": "confirmed",
            "session_id": session_id,
            "result": result_doc,
            "assistant_message": {
                "id": assistant_msg_doc["id"],
                "role": "assistant",
                "content": assistant_msg_doc["content"],
                "severity": assistant_msg_doc["severity"],
                "metadata": assistant_msg_doc["metadata"],
                "created_at": assistant_msg_doc["created_at"],
            },
            "severity": final_severity,
            "show_emergency_actions": show_emergency_actions,
            "guardian_notified": guardian_notified,
            "has_guardians": has_guardians,
        }

    async def cancel_action(
        self,
        user: User,
        action_id: str,
        now: datetime | None = None,
    ) -> dict[str, Any]:
        now_dt = _normalize_now(now)
        now_iso = to_iso_dhaka(now_dt)
        return await self._execute_cancel(
            user=user,
            action_id=action_id,
            now_dt=now_dt,
            now_iso=now_iso,
            user_msg_doc=None,
        )

    async def _execute_cancel(
        self,
        *,
        user: User,
        action_id: str,
        now_dt: datetime,
        now_iso: str,
        user_msg_doc: dict[str, Any] | None,
    ) -> dict[str, Any]:
        start = time.perf_counter()
        language = "en" if getattr(user, "language", None) == "en" else "bn"
        existing = await self.chat_repo.get_pending_action(user.uid, action_id)
        if existing is None:
            raise NotFoundError(
                message="Pending action not found",
                error_code="NOT_FOUND",
            )
        tool_name = str(existing.get("tool") or "")
        assistant_msg_doc = {
            "id": f"msg-{uuid.uuid4().hex[:12]}",
            "role": "assistant",
            "content": _cancel_message_text(language),
            "language": language,
            "severity": "green",
            "metadata": {
                "action_id": action_id,
                "action_status": "cancelled",
                "tool": tool_name,
            },
            "created_at": now_iso,
        }

        cancel_state, updated_doc = await self.chat_repo.cancel_pending_action(
            user_id=user.uid,
            action_id=action_id,
            now_dt=now_dt,
            now_iso=now_iso,
            assistant_msg_doc=assistant_msg_doc,
            user_msg_doc=user_msg_doc,
        )
        if cancel_state == "expired":
            raise ConflictError(
                message="Action has expired",
                error_code="ACTION_EXPIRED",
            )

        stored_msg = updated_doc.get("assistant_message") or assistant_msg_doc
        duration_ms = (time.perf_counter() - start) * 1000
        logger.info(
            "Pending action cancelled: action_id=%s tool=%s status=cancelled duration_ms=%.2f",
            action_id,
            tool_name,
            duration_ms,
        )
        return {
            "action_id": action_id,
            "status": "cancelled",
            "session_id": str(updated_doc.get("session_id") or ""),
            "assistant_message": {
                "id": stored_msg["id"],
                "role": "assistant",
                "content": stored_msg["content"],
                "severity": stored_msg.get("severity", "green"),
                "metadata": stored_msg.get("metadata", {}),
                "created_at": stored_msg["created_at"],
            },
        }

    async def _safe_refund(self, user_id: str, date_str: str, now_iso: str) -> None:
        try:
            await self.chat_repo.refund_daily_usage(user_id, date_str, now_iso)
        except Exception as exc:
            logger.error(
                "Failed to refund daily chat usage counter: error_type=%s",
                type(exc).__name__,
            )

    async def list_sessions(
        self,
        user_id: str,
        limit: int = 10,
        cursor: str | None = None,
    ) -> dict[str, Any]:
        sessions, next_cursor = await self.chat_repo.list_sessions(
            user_id=user_id,
            limit=limit,
            cursor=cursor,
        )
        return {
            "sessions": sessions,
            "next_cursor": next_cursor,
        }

    async def list_session_messages(
        self,
        user_id: str,
        session_id: str,
        limit: int = 50,
        cursor: str | None = None,
    ) -> dict[str, Any]:
        session = await self.chat_repo.get_session(user_id, session_id)
        if not session:
            raise NotFoundError(
                message="Chat session not found",
                error_code="NOT_FOUND",
            )
        messages, next_cursor = await self.chat_repo.list_messages(
            user_id=user_id,
            session_id=session_id,
            limit=limit,
            cursor=cursor,
        )
        return {
            "session_id": session_id,
            "messages": messages,
            "next_cursor": next_cursor,
        }

    async def get_session_last_doctor_results(
        self,
        user_id: str | None,
        session_id: str | None,
    ) -> list[dict[str, Any]]:
        """
        Return the ordered list of doctor cards from the last search_doctors call
        in this chat session (used by request_appointment to resolve doctors).
        """
        if not user_id or not session_id:
            return []
        session = await self.chat_repo.get_session(user_id, session_id)
        if not isinstance(session, dict):
            return []

        raw_ids = session.get("last_doctor_ids")
        allowed_ids = (
            [str(x) for x in raw_ids if str(x).strip()]
            if isinstance(raw_ids, list)
            else []
        )
        raw_results = session.get("last_doctor_results")
        if isinstance(raw_results, list) and raw_results:
            by_id = {
                str(d.get("id") or ""): dict(d)
                for d in raw_results
                if isinstance(d, dict) and d.get("id")
            }
            if allowed_ids:
                return [by_id[doc_id] for doc_id in allowed_ids if doc_id in by_id]
            return list(by_id.values())

        if allowed_ids:
            from app.modules.doctor.service import get_doctor_service

            doctor_service = get_doctor_service()
            resolved: list[dict[str, Any]] = []
            for doc_id in allowed_ids:
                try:
                    profile = await doctor_service.get_doctor_profile(doc_id)
                    resolved.append(
                        {
                            "id": str(profile.get("id") or doc_id),
                            "name": str(profile.get("name") or ""),
                            "specialty": profile.get("specialty_name")
                            or profile.get("specialty"),
                            "specialty_id": profile.get("specialty"),
                            "area": profile.get("area"),
                            "city": profile.get("city"),
                            "fee": profile.get("consultation_fee"),
                        }
                    )
                except Exception:
                    continue
            return resolved

        return []


_chat_service: ChatService | None = None


def get_chat_service(
    repo: ChatRepository = Depends(get_chat_repository),
    orchestrator: AgentOrchestrator = Depends(get_orchestrator),
    medicine_repo: MedicineRepository = Depends(get_medicine_repository),
    guardian_alert_agent: GuardianAlertAgent = Depends(get_guardian_alert_agent),
) -> ChatService:
    """Dependency provider for ChatService."""
    global _chat_service
    if _chat_service is None:
        _chat_service = ChatService(
            chat_repo=repo,
            orchestrator=orchestrator,
            medicine_repo=medicine_repo,
            guardian_alert_agent=guardian_alert_agent,
        )
    return _chat_service


def set_chat_service(svc: ChatService | None) -> None:
    """Override ChatService (e.g. for testing)."""
    global _chat_service
    _chat_service = svc
