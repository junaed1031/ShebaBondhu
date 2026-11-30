from datetime import datetime, timedelta
import logging
import time
from typing import Any
import uuid

from fastapi import Depends

from app.agents.base import AgentInput
from app.agents.guardian_alert import GuardianAlertAgent, get_guardian_alert_agent
from app.agents.orchestrator import AgentOrchestrator, get_orchestrator
from app.core.config import get_settings
from app.core.datetime_utils import DHAKA_TZ, now_dhaka, parse_datetime_dhaka, to_iso_dhaka
from app.core.errors import LLMError, LLMNotConfiguredError, NotFoundError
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


class ChatService:
    """Business logic for patient AI chat sessions, rate limiting, and persistence."""

    def __init__(
        self,
        chat_repo: ChatRepository | None = None,
        orchestrator: AgentOrchestrator | None = None,
        medicine_repo: MedicineRepository | None = None,
        guardian_alert_agent: GuardianAlertAgent | None = None,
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
            if guardian_alert_agent is None or hasattr(guardian_alert_agent, "dependency")
            else guardian_alert_agent
        )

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

        # Fail fast before charging daily quota if LLM is needed and not configured.
        self.orchestrator.ensure_configured_if_needed(agent_input)

        await self.chat_repo.increment_daily_usage(
            user_id=user.uid,
            date_str=date_str,
            daily_limit=settings.LLM_DAILY_LIMIT_PER_USER,
            now_iso=now_iso,
            retry_after_seconds=retry_after_seconds,
        )

        start = time.perf_counter()

        try:
            agent_output = await self.orchestrator.handle(agent_input)
        except LLMNotConfiguredError:
            await self._safe_refund(user.uid, date_str, now_iso)
            raise
        except Exception as exc:
            duration_ms = (time.perf_counter() - start) * 1000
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
        user_msg_id = f"msg-{uuid.uuid4().hex[:12]}"
        assistant_msg_id = f"msg-{uuid.uuid4().hex[:12]}"

        final_severity = agent_output.severity or "green"
        meta = dict(agent_output.metadata or {})
        reason_code = str(meta.get("reason_code") or "general_guidance")
        show_emergency_actions = bool(
            meta.get("show_emergency_actions", final_severity == "red")
        )
        suggest_doctor = bool(
            meta.get("suggest_doctor", final_severity == "yellow")
        )
        rule_ids = list(meta.get("rule_ids") or [])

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
        await self.chat_repo.save_turn(
            user_id=user.uid,
            session_id=session_id,
            is_new_session=is_new_session,
            title=title,
            user_msg_doc=user_msg_doc,
            assistant_msg_doc=assistant_msg_doc,
            now_iso=now_iso,
        )

        notify_guardian = bool(meta.get("notify_guardian", False))
        is_self_harm = reason_code == "self_harm" or "self_harm" in rule_ids
        location_dict = (
            {"lat": data.location.lat, "lng": data.location.lng}
            if data.location is not None
            else None
        )
        guardian_notified = False
        has_guardians = False

        try:
            if final_severity == "red" and (is_self_harm or not notify_guardian):
                logger.info(
                    "Guardian alert suppressed: rule_ids=%s",
                    rule_ids or [reason_code],
                )
                has_guardians = await self.guardian_alert_agent.has_active_guardians(
                    user.uid
                )
                guardian_notified = False
            elif final_severity == "red" and notify_guardian:
                alert_res = await self.guardian_alert_agent.send_emergency_alert(
                    patient_id=user.uid,
                    source="chat",
                    location=location_dict,
                    now=now_dt,
                )
                guardian_notified = bool(alert_res.get("guardian_notified", False))
                has_guardians = bool(alert_res.get("has_guardians", False))
            elif final_severity == "yellow":
                alert_res = await self.guardian_alert_agent.send_yellow_triage_alert(
                    patient_id=user.uid,
                    source="chat",
                    now=now_dt,
                )
                guardian_notified = bool(alert_res.get("guardian_notified", False))
                has_guardians = bool(alert_res.get("has_guardians", False))
            else:
                has_guardians = await self.guardian_alert_agent.has_active_guardians(
                    user.uid
                )
                guardian_notified = False
        except Exception as exc:
            logger.warning(
                "Guardian alert handling failed for session_id=%s: %s",
                session_id,
                type(exc).__name__,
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
            "show_emergency_actions": show_emergency_actions,
            "suggest_doctor": suggest_doctor,
            "guardian_notified": guardian_notified,
            "has_guardians": has_guardians,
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
