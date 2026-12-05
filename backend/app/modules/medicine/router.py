from datetime import datetime
from typing import Any

from fastapi import APIRouter, Depends, Query, status

from app.core.security import User, require_role
from app.modules.medicine.schemas import (
    MedicineCreate,
    MedicineListResponse,
    MedicineResponse,
    MedicineUpdate,
    RecordDoseRequest,
    RecordDoseResponse,
    TodayDosesResponse,
    UndoDoseResponse,
    WeeklyAdherenceResponse,
)
from app.modules.medicine.service import MedicineService, get_medicine_service

router = APIRouter(prefix="/medicines", tags=["Medicine"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


@router.get("", response_model=MedicineListResponse)
async def list_medicines(
    active_only: bool = Query(default=True, description="Filter for active medicines only"),
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
) -> Any:
    """List medicines for the authenticated patient."""
    meds = await medicine_service.list_medicines(
        user_id=current_user.uid,
        active_only=active_only,
    )
    return {"medicines": meds}


@router.post("", response_model=MedicineResponse, status_code=status.HTTP_201_CREATED)
async def create_medicine(
    payload: MedicineCreate,
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
) -> Any:
    """Add a new medicine schedule for the authenticated patient."""
    return await medicine_service.create_medicine(
        user_id=current_user.uid,
        data=payload,
    )


@router.get("/doses/today", response_model=TodayDosesResponse)
async def get_today_doses(
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """
    Get today's doses with adherence summary for the authenticated patient.
    Lazily creates today's dose logs if they do not yet exist.
    """
    return await medicine_service.get_today_doses(user_id=current_user.uid, now=now)


@router.post("/doses", response_model=RecordDoseResponse, status_code=status.HTTP_200_OK)
async def record_dose(
    payload: RecordDoseRequest,
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """
    Mark a dose as taken.
    Allowed transitions: pending -> taken, and missed -> taken.
    Idempotent for already taken doses.
    """
    return await medicine_service.record_dose(
        user_id=current_user.uid,
        dose_log_id=payload.dose_log_id,
        taken_at=payload.taken_at,
        now=now,
    )


@router.post(
    "/doses/{dose_log_id}/undo",
    response_model=UndoDoseResponse,
    status_code=status.HTTP_200_OK,
)
async def undo_dose(
    dose_log_id: str,
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """
    Undo a taken dose scheduled for today (Asia/Dhaka).
    Reverts status to pending, updates daily summary, and increments undo_count (max 3).
    """
    return await medicine_service.undo_dose(
        user_id=current_user.uid,
        dose_log_id=dose_log_id,
        now=now,
    )


@router.get("/adherence", response_model=WeeklyAdherenceResponse)
async def get_adherence(
    days: int = Query(default=7, ge=1, le=30, description="Number of days for adherence summary"),
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """
    Get adherence summary for the authenticated patient over the specified number of days.
    """
    return await medicine_service.get_adherence(
        user_id=current_user.uid,
        days=days,
        now=now,
    )


@router.patch("/{medicine_id}", response_model=MedicineResponse)
async def update_medicine(
    medicine_id: str,
    payload: MedicineUpdate,
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
) -> Any:
    """
    Update a medicine schedule.
    Updates future pending doses and recalculates daily summary.
    """
    return await medicine_service.update_medicine(
        user_id=current_user.uid,
        medicine_id=medicine_id,
        data=payload,
    )


@router.delete("/{medicine_id}", response_model=MedicineResponse)
async def delete_medicine(
    medicine_id: str,
    current_user: User = Depends(require_role("patient")),
    medicine_service: MedicineService = Depends(get_medicine_service),
) -> Any:
    """
    Soft-delete (deactivate) a medicine by setting is_active = false.
    Deletes future pending dose logs (never taken or missed ones).
    """
    return await medicine_service.delete_medicine(
        user_id=current_user.uid,
        medicine_id=medicine_id,
    )
