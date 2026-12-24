import contextvars
import logging
import sys
import time
import uuid

from fastapi import FastAPI, Request, Response
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint

from app.core.errors import register_error_handlers
from app.modules.appointment.router import router as appointment_router
from app.modules.auth.router import router as auth_router
from app.modules.chat.router import router as chat_router
from app.modules.cron.router import router as cron_router
from app.modules.doctor.router import router as doctor_router
from app.modules.guardian.router import router as guardian_router
from app.modules.health.router import router as health_router
from app.modules.medicine.router import router as medicine_router
from app.modules.notification.router import router as notification_router
from app.modules.pdf.router import router as pdf_router
from app.modules.prescription.router import router as prescription_router
from app.modules.profile.router import router as profile_router
from app.modules.readings.router import router as readings_router

request_id_ctx: contextvars.ContextVar[str] = contextvars.ContextVar(
    "request_id", default=""
)


class RequestIdFilter(logging.Filter):
    """Logging filter that injects the current request_id into every log record."""

    def filter(self, record: logging.LogRecord) -> bool:
        record.request_id = request_id_ctx.get() or "system"
        return True


def setup_logging() -> None:
    """Configure root logging to display request_id on all log lines."""
    handler = logging.StreamHandler(sys.stdout)
    formatter = logging.Formatter(
        "[%(asctime)s] [%(levelname)s] [req_id=%(request_id)s] %(name)s: %(message)s"
    )
    handler.setFormatter(formatter)
    handler.addFilter(RequestIdFilter())

    root_logger = logging.getLogger()
    root_logger.setLevel(logging.INFO)
    root_logger.handlers = [handler]

    for noisy_logger in ("httpx", "httpx2", "httpcore", "httpcore2", "google_genai"):
        logging.getLogger(noisy_logger).setLevel(logging.WARNING)


setup_logging()
logger = logging.getLogger("shebabondhu")


class RequestLoggingMiddleware(BaseHTTPMiddleware):
    """
    Middleware that generates/extracts a request_id for every request,
    stores it in request.state and contextvars, and logs request lifecycle.
    """

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        incoming_request_id = request.headers.get("X-Request-ID")
        request_id = incoming_request_id.strip() if incoming_request_id else str(uuid.uuid4())
        request.state.request_id = request_id
        token = request_id_ctx.set(request_id)

        start_time = time.perf_counter()
        logger.info("Request started: %s %s", request.method, request.url.path)
        try:
            response = await call_next(request)
            process_time = (time.perf_counter() - start_time) * 1000
            logger.info(
                "Request finished: %s %s status=%d duration=%.2fms",
                request.method,
                request.url.path,
                response.status_code,
                process_time,
            )
            response.headers["X-Request-ID"] = request_id
            return response
        except Exception as exc:
            process_time = (time.perf_counter() - start_time) * 1000
            logger.exception(
                "Request failed: %s %s duration=%.2fms error=%s",
                request.method,
                request.url.path,
                process_time,
                exc,
            )
            raise
        finally:
            request_id_ctx.reset(token)


from contextlib import asynccontextmanager
from app.core.firebase import initialize_firebase


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan context for startup and shutdown events."""
    initialize_firebase()
    yield


def create_app() -> FastAPI:
    """FastAPI application factory."""
    application = FastAPI(
        title="ShebaBondhu API",
        version="1.0.0",
        docs_url="/docs",
        redoc_url="/redoc",
        lifespan=lifespan,
    )

    # Middleware
    application.add_middleware(RequestLoggingMiddleware)

    # Global Exception Handlers
    register_error_handlers(application)

    # Routers
    application.include_router(health_router)
    application.include_router(auth_router)
    application.include_router(profile_router)
    application.include_router(notification_router)
    application.include_router(guardian_router)
    application.include_router(medicine_router)
    application.include_router(readings_router)
    application.include_router(chat_router)
    application.include_router(doctor_router)
    application.include_router(appointment_router)
    application.include_router(pdf_router)
    application.include_router(prescription_router)
    application.include_router(cron_router)

    return application


app = create_app()
