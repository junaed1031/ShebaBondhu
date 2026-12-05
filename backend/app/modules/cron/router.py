from datetime import datetime
import secrets
from typing import Any

from fastapi import APIRouter, Depends, Header

from app.core.config import Settings, get_settings
from app.core.errors import AuthenticationError
from app.modules.cron.schemas import (
    CronGenerateDosesResponse,
    CronMissedDosesResponse,
)
from app.modules.cron.service import CronService, get_cron_service
from app.modules.medicine.service import MedicineService, get_medicine_service

router = APIRouter(prefix="/internal/cron", tags=["Cron"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


def verify_cron_secret(
    x_cron_secret: str | None = Header(default=None, alias="X-Cron-Secret"),
    settings: Settings = Depends(get_settings),
) -> None:
    """
    Verify X-Cron-Secret header using constant-time comparison against CRON_SECRET.
    Returns 401 on mismatch or if secret is not set/missing.
    """
    if not x_cron_secret or not settings.CRON_SECRET:
        raise AuthenticationError(
            message="Invalid or missing cron secret",
            error_code="AUTH_ERROR",
            status_code=401,
        )
    if not secrets.compare_digest(x_cron_secret, settings.CRON_SECRET):
        raise AuthenticationError(
            message="Invalid or missing cron secret",
            error_code="AUTH_ERROR",
            status_code=401,
        )


@router.post(
    "/generate-doses",
    response_model=CronGenerateDosesResponse,
    dependencies=[Depends(verify_cron_secret)],
)
async def generate_doses(
    medicine_service: MedicineService = Depends(get_medicine_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """
    Daily cron endpoint to generate dose_logs for today for all active medicines
    of all patients. Idempotent: re-running does not duplicate doses or overwrite
    existing doses that were taken.
    """
    return await medicine_service.generate_doses_for_all_patients(now=now)


@router.post(
    "/missed-doses",
    response_model=CronMissedDosesResponse,
    dependencies=[Depends(verify_cron_secret)],
)
async def process_missed_doses(
    cron_service: CronService = Depends(get_cron_service),
    now: datetime | None = Depends(get_now),
) -> Any:
    """
    Missed-dose cron endpoint:
    Detects pending doses overdue by more than MISSED_GRACE_MINUTES via collection-group query.
    Marks them as missed in a transaction, updates daily summaries, and sends one guardian alert per patient.
    """
    return await cron_service.process_missed_doses(now=now)
