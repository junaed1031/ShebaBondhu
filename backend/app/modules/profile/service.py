from datetime import datetime, timezone
from typing import Any

from app.core.errors import AuthorizationError, NotRegisteredError, ValidationError
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.profile.schemas import (
    FORBIDDEN_FIELDS,
    ROLE_ALLOWED_FIELDS,
    VALID_BLOOD_GROUPS,
)


def to_iso_utc(dt: datetime) -> str:
    """Format datetime as ISO 8601 UTC string (e.g. 2026-10-22T10:00:00Z)."""
    return dt.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


class ProfileService:
    def __init__(self, user_repo: UserRepository | None = None) -> None:
        self.user_repo = user_repo or get_user_repository()

    async def get_profile(self, uid: str) -> dict[str, Any]:
        user_doc = await self.user_repo.get_by_uid(uid)
        if not user_doc:
            raise NotRegisteredError(
                message="User is not registered",
                error_code="NOT_REGISTERED",
            )
        return user_doc

    async def record_consent(
        self, uid: str, consent_given: bool
    ) -> dict[str, Any]:
        user_doc = await self.user_repo.get_by_uid(uid)
        if not user_doc:
            raise NotRegisteredError(
                message="User is not registered",
                error_code="NOT_REGISTERED",
            )

        now = datetime.now(timezone.utc)
        consent_given_at = to_iso_utc(now) if consent_given else None
        update_data = {
            "consent_given": consent_given,
            "consent_given_at": consent_given_at,
            "updated_at": to_iso_utc(now),
        }
        await self.user_repo.update(uid, update_data)
        return {
            "consent_given": consent_given,
            "consent_given_at": consent_given_at,
        }

    async def update_profile(
        self, uid: str, role: str, payload: dict[str, Any]
    ) -> dict[str, Any]:
        if not payload or not isinstance(payload, dict):
            raise ValidationError(
                message="Request body cannot be empty",
                details={"field": "body"},
            )

        if role not in ROLE_ALLOWED_FIELDS:
            raise AuthorizationError(
                message=f"Forbidden: role '{role}' cannot update profile via this endpoint",
                error_code="FORBIDDEN",
            )

        # Check for explicitly forbidden fields
        for forbidden in sorted(FORBIDDEN_FIELDS):
            if forbidden in payload:
                raise ValidationError(
                    message=f"Field '{forbidden}' cannot be modified",
                    details={"field": forbidden},
                )

        # Check for fields outside caller's role list
        allowed_fields = ROLE_ALLOWED_FIELDS[role]
        disallowed = [f for f in payload if f not in allowed_fields]
        if disallowed:
            disallowed.sort()
            raise ValidationError(
                message=f"Field '{disallowed[0]}' is not allowed for role '{role}'",
                details={"disallowed_fields": disallowed, "field": disallowed[0]},
            )

        # Field validation
        clean_update: dict[str, Any] = {}
        for key, val in payload.items():
            if key == "name":
                if not isinstance(val, str) or not val.strip():
                    raise ValidationError(
                        message="Name must be a non-empty string",
                        details={"field": "name"},
                    )
                clean_update["name"] = val.strip()

            elif key == "language":
                if not isinstance(val, str) or val not in {"bn", "en"}:
                    raise ValidationError(
                        message="Language must be either 'bn' or 'en'",
                        details={"field": "language"},
                    )
                clean_update["language"] = val

            elif key == "phone":
                if val is not None and not isinstance(val, str):
                    raise ValidationError(
                        message="Phone must be a string",
                        details={"field": "phone"},
                    )
                clean_update["phone"] = val.strip() if isinstance(val, str) else None

            elif key == "conditions":
                if not isinstance(val, list) or not all(
                    isinstance(item, str) and item.strip() for item in val
                ):
                    raise ValidationError(
                        message="Conditions must be a list of non-empty strings",
                        details={"field": "conditions"},
                    )
                clean_update["conditions"] = [item.strip() for item in val]

            elif key == "allergies":
                if not isinstance(val, list) or not all(
                    isinstance(item, str) and item.strip() for item in val
                ):
                    raise ValidationError(
                        message="Allergies must be a list of non-empty strings",
                        details={"field": "allergies"},
                    )
                clean_update["allergies"] = [item.strip() for item in val]

            elif key == "blood_group":
                if val is not None:
                    if not isinstance(val, str) or val.strip().upper() not in VALID_BLOOD_GROUPS:
                        raise ValidationError(
                            message=f"Blood group must be one of {', '.join(sorted(VALID_BLOOD_GROUPS))}",
                            details={"field": "blood_group"},
                        )
                    clean_update["blood_group"] = val.strip().upper()
                else:
                    clean_update["blood_group"] = None

            elif key == "height_cm":
                if val is not None:
                    if (
                        isinstance(val, bool)
                        or not isinstance(val, (int, float))
                        or val <= 0
                        or val > 300
                    ):
                        raise ValidationError(
                            message="Height must be a positive number in cm (up to 300)",
                            details={"field": "height_cm"},
                        )
                    clean_update["height_cm"] = float(val)
                else:
                    clean_update["height_cm"] = None

            elif key == "weight_kg":
                if val is not None:
                    if (
                        isinstance(val, bool)
                        or not isinstance(val, (int, float))
                        or val <= 0
                        or val > 500
                    ):
                        raise ValidationError(
                            message="Weight must be a positive number in kg (up to 500)",
                            details={"field": "weight_kg"},
                        )
                    clean_update["weight_kg"] = float(val)
                else:
                    clean_update["weight_kg"] = None

            elif key in {
                "emergency_contact",
                "whatsapp_number",
                "city",
                "area",
                "chamber_address",
                "consultation_fee",
            }:
                if val is not None and not isinstance(val, str):
                    raise ValidationError(
                        message=f"{key} must be a string",
                        details={"field": key},
                    )
                clean_update[key] = val.strip() if isinstance(val, str) else None

            elif key in {"specialty", "bmdc_number"}:
                if not isinstance(val, str) or not val.strip():
                    raise ValidationError(
                        message=f"{key} must be a non-empty string",
                        details={"field": key},
                    )
                clean_update[key] = val.strip()

        now = datetime.now(timezone.utc)
        clean_update["updated_at"] = to_iso_utc(now)

        updated_doc = await self.user_repo.update(uid, clean_update)
        if not updated_doc:
            raise NotRegisteredError(
                message="User is not registered",
                error_code="NOT_REGISTERED",
            )
        return updated_doc

