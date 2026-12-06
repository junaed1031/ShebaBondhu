from datetime import datetime
from typing import Any

from fastapi import APIRouter, Depends, Query, status

from app.core.security import User, require_role
from app.modules.chat.schemas import (
    CancelActionResponse,
    ChatMessageListResponse,
    ChatSessionListResponse,
    ConfirmActionResponse,
    SendMessageRequest,
    SendMessageResponse,
)
from app.modules.chat.service import ChatService, get_chat_service

router = APIRouter(prefix="/chat", tags=["Chat"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


@router.post(
    "/messages",
    response_model=SendMessageResponse,
    status_code=status.HTTP_200_OK,
    summary="Send a message to Sheba AI (patient only)",
)
async def send_message(
    payload: SendMessageRequest,
    current_user: User = Depends(require_role("patient")),
    chat_service: ChatService = Depends(get_chat_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """Send a chat message, invoke the basic orchestrator, and persist the turn."""
    return await chat_service.send_message(
        user=current_user,
        data=payload,
        now=now,
    )


@router.get(
    "/sessions",
    response_model=ChatSessionListResponse,
    status_code=status.HTTP_200_OK,
    summary="List chat sessions for the authenticated patient",
)
async def list_sessions(
    limit: int = Query(default=10, ge=1, le=50, description="Max sessions per page"),
    cursor: str | None = Query(default=None, description="Pagination cursor (last session ID)"),
    current_user: User = Depends(require_role("patient")),
    chat_service: ChatService = Depends(get_chat_service),
) -> Any:
    """Return the patient's own chat sessions, newest updated first."""
    return await chat_service.list_sessions(
        user_id=current_user.uid,
        limit=limit,
        cursor=cursor,
    )


@router.get(
    "/sessions/{session_id}/messages",
    response_model=ChatMessageListResponse,
    status_code=status.HTTP_200_OK,
    summary="List messages in a chat session (patient only)",
)
async def list_session_messages(
    session_id: str,
    limit: int = Query(default=50, ge=1, le=100, description="Max messages per page"),
    cursor: str | None = Query(default=None, description="Pagination cursor (last message ID)"),
    current_user: User = Depends(require_role("patient")),
    chat_service: ChatService = Depends(get_chat_service),
) -> Any:
    """Return messages for a session owned by the authenticated patient."""
    return await chat_service.list_session_messages(
        user_id=current_user.uid,
        session_id=session_id,
        limit=limit,
        cursor=cursor,
    )


@router.post(
    "/actions/{action_id}/confirm",
    response_model=ConfirmActionResponse,
    status_code=status.HTTP_200_OK,
    summary="Confirm and execute a pending chat action (patient only)",
)
async def confirm_action(
    action_id: str,
    current_user: User = Depends(require_role("patient")),
    chat_service: ChatService = Depends(get_chat_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """Execute a staged pending action once (idempotent) and store the result in the session."""
    return await chat_service.confirm_action(
        user=current_user,
        action_id=action_id,
        now=now,
    )


@router.post(
    "/actions/{action_id}/cancel",
    response_model=CancelActionResponse,
    status_code=status.HTTP_200_OK,
    summary="Cancel a pending chat action (patient only)",
)
async def cancel_action(
    action_id: str,
    current_user: User = Depends(require_role("patient")),
    chat_service: ChatService = Depends(get_chat_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """Cancel a staged pending action (idempotent) without modifying domain data."""
    return await chat_service.cancel_action(
        user=current_user,
        action_id=action_id,
        now=now,
    )
