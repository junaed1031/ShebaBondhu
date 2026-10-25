import logging
import os
from typing import Any

import firebase_admin
from firebase_admin import credentials, firestore

from app.core.config import get_settings

logger = logging.getLogger(__name__)

_firestore_client: Any = None


def initialize_firebase() -> firebase_admin.App:
    """Initialize Firebase Admin SDK once."""
    if firebase_admin._apps:
        return firebase_admin.get_app()

    settings = get_settings()
    cred_path = settings.GOOGLE_APPLICATION_CREDENTIALS

    # Locate credentials file robustly
    resolved_cred_path: str | None = None
    if cred_path:
        if os.path.isabs(cred_path) and os.path.exists(cred_path):
            resolved_cred_path = cred_path
        else:
            backend_dir = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
            candidates = [
                os.path.abspath(cred_path),
                os.path.join(backend_dir, cred_path.lstrip("./").lstrip(".\\")),
                os.path.join(backend_dir, os.path.basename(cred_path)),
                os.path.join(os.path.dirname(backend_dir), os.path.basename(cred_path)),
            ]
            for candidate in candidates:
                if os.path.exists(candidate):
                    resolved_cred_path = candidate
                    break

    options: dict[str, Any] = {}
    if settings.FIREBASE_PROJECT_ID:
        options["projectId"] = settings.FIREBASE_PROJECT_ID

    if resolved_cred_path and os.path.exists(resolved_cred_path):
        cred = credentials.Certificate(resolved_cred_path)
        # If projectId not explicitly set in options, credentials may specify it
        if "projectId" not in options and hasattr(cred, "project_id") and cred.project_id:
            options["projectId"] = cred.project_id
        app = firebase_admin.initialize_app(cred, options=options or None)
        logger.info("Firebase Admin SDK initialized with service account certificate from %s.", resolved_cred_path)
    else:
        app = firebase_admin.initialize_app(options=options or None)
        logger.warning(
            "Firebase Admin SDK initialized WITHOUT service account certificate. "
            "Token verification may fail if Application Default Credentials are not present."
        )

    return app


def get_firestore_client() -> Any:
    """Expose the Firestore client singleton."""
    global _firestore_client
    if _firestore_client is None:
        initialize_firebase()
        _firestore_client = firestore.client()
    return _firestore_client


def set_firestore_client(client: Any) -> None:
    """Allow overriding the Firestore client (e.g. for testing)."""
    global _firestore_client
    _firestore_client = client
