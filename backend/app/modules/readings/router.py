from datetime import datetime
from typing import Any, Literal

from fastapi import APIRouter, Depends, Query, status

from app.core.security import User, require_role
from app.modules.readings.schemas import (
    ReadingCreate,
    ReadingCreateResponse,
    ReadingListResponse,
)
from app.modules.readings.service import ReadingService, get_reading_service

router = APIRouter(prefix="/readings", tags=["Readings"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


@router.post(
    "",
    response_model=ReadingCreateResponse,
    status_code=status.HTTP_201_CREATED,
)
async def add_reading(
    payload: ReadingCreate,
    current_user: User = Depends(require_role("patient")),
    reading_service: ReadingService = Depends(get_reading_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """Record a sugar or blood pressure reading for the authenticated patient."""
    return await reading_service.create_reading(
        user_id=current_user.uid,
        data=payload,
        now=now,
    )


@router.get("", response_model=ReadingListResponse)
async def get_readings(
    type: Literal["sugar", "bp"] | None = Query(
        default=None, description="Filter by reading type ('sugar' or 'bp')"
    ),
    days: int = Query(
        default=7, ge=1, le=90, description="Lookback window in days (default 7, max 90)"
    ),
    current_user: User = Depends(require_role("patient")),
    reading_service: ReadingService = Depends(get_reading_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """List readings and trend summary for the authenticated patient."""
    return await reading_service.list_readings(
        user_id=current_user.uid,
        reading_type=type,
        days=days,
        now=now,
    )
