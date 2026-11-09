from typing import Any

from fastapi import APIRouter, Depends, Query, status

from app.core.security import User, require_role
from app.modules.medicine.schemas import (
    MedicineCreate,
    MedicineListResponse,
    MedicineResponse,
    MedicineUpdate,
    TodayDosesResponse,
)
from app.modules.medicine.service import MedicineService, get_medicine_service

router = APIRouter(prefix="/medicines", tags=["Medicine"])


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
) -> Any:
    """
    Get today's doses with adherence summary for the authenticated patient.
    Lazily creates today's dose logs if they do not yet exist.
    """
    return await medicine_service.get_today_doses(user_id=current_user.uid)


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
