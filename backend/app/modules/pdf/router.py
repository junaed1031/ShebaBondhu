from datetime import datetime

from fastapi import APIRouter, Body, Depends, Query, Response

from app.core.security import User, require_role
from app.modules.pdf.schemas import PatientSummaryRequest
from app.modules.pdf.service import PdfService, get_pdf_service

router = APIRouter(tags=["PDF"])


def get_now() -> datetime | None:
    """Optional clock injection dependency for deterministic testing."""
    return None


def _pdf_response(pdf_bytes: bytes, filename: str) -> Response:
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"',
            "Cache-Control": "no-store",
        },
    )


@router.post(
    "/pdf/doctor-summary",
    response_class=Response,
    responses={
        200: {
            "content": {"application/pdf": {}},
            "description": "On-demand doctor summary PDF (never stored).",
        }
    },
    summary="Generate own doctor summary PDF (patient only)",
)
async def create_patient_doctor_summary_pdf(
    payload: PatientSummaryRequest = Body(default_factory=PatientSummaryRequest),
    current_user: User = Depends(require_role("patient")),
    pdf_service: PdfService = Depends(get_pdf_service),
    now: datetime | None = Depends(get_now),
) -> Response:
    pdf_bytes, filename = await pdf_service.generate_for_patient(
        patient=current_user,
        payload=payload,
        now=now,
    )
    return _pdf_response(pdf_bytes, filename)


@router.get(
    "/appointments/{appointment_id}/summary.pdf",
    response_class=Response,
    responses={
        200: {
            "content": {"application/pdf": {}},
            "description": "On-demand patient summary PDF for a confirmed appointment with allow_summary=true.",
        }
    },
    summary="View patient summary PDF for a confirmed appointment (approved doctor only)",
)
async def get_appointment_summary_pdf(
    appointment_id: str,
    language: str | None = Query(
        default=None,
        description="PDF language ('bn' or 'en'); defaults to doctor's profile language",
    ),
    days: int = Query(
        default=14,
        description="Lookback window in days (7, 14, or 30)",
    ),
    current_user: User = Depends(require_role("doctor")),
    pdf_service: PdfService = Depends(get_pdf_service),
    now: datetime | None = Depends(get_now),
) -> Response:
    pdf_bytes, filename = await pdf_service.generate_for_doctor(
        doctor=current_user,
        appointment_id=appointment_id,
        language=language,
        days=days,
        now=now,
    )
    return _pdf_response(pdf_bytes, filename)
