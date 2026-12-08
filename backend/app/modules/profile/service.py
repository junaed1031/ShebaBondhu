from datetime import datetime, timezone
from typing import Any

from app.core.errors import AuthorizationError, NotRegisteredError, ValidationError
from app.modules.auth.repository import UserRepository, get_user_repository
from app.modules.doctor.specialties import get_valid_specialty_ids
from app.modules.profile.schemas import (
    FORBIDDEN_FIELDS,
    ROLE_ALLOWED_FIELDS,
    VALID_BLOOD_GROUPS,
)

SPECIALTY_OTHER_MAX_LEN = 100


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
        if user_doc.get("role") == "doctor" and not user_doc.get("verification_status"):
            enriched = dict(user_doc)
            enriched["verification_status"] = "pending"
            return enriched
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
                clean_update["name_lower"] = clean_update["name"].lower()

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

            elif key == "bmdc_number":
                if not isinstance(val, str) or not val.strip():
                    raise ValidationError(
                        message="bmdc_number must be a non-empty string",
                        details={"field": "bmdc_number"},
                    )
                clean_update["bmdc_number"] = val.strip()

        if role == "doctor" and ("specialty" in payload or "specialty_other" in payload):
            await self._validate_and_apply_doctor_specialty(
                uid=uid,
                payload=payload,
                clean_update=clean_update,
            )

        now = datetime.now(timezone.utc)
        clean_update["updated_at"] = to_iso_utc(now)

        updated_doc = await self.user_repo.update(uid, clean_update)
        if not updated_doc:
            raise NotRegisteredError(
                message="User is not registered",
                error_code="NOT_REGISTERED",
            )
        return updated_doc

    @staticmethod
    def _validate_specialty_other_value(raw_val: Any) -> str:
        if not isinstance(raw_val, str) or not raw_val.strip():
            raise ValidationError(
                message="specialty_other is required when specialty is 'other'",
                details={"field": "specialty_other"},
            )
        cleaned = raw_val.strip()
        if len(cleaned) > SPECIALTY_OTHER_MAX_LEN:
            raise ValidationError(
                message=f"specialty_other must be at most {SPECIALTY_OTHER_MAX_LEN} characters",
                details={"field": "specialty_other"},
            )
        return cleaned

    async def _validate_and_apply_doctor_specialty(
        self,
        *,
        uid: str,
        payload: dict[str, Any],
        clean_update: dict[str, Any],
    ) -> None:
        if "specialty" in payload:
            raw_spec = payload["specialty"]
            if not isinstance(raw_spec, str) or not raw_spec.strip():
                raise ValidationError(
                    message="specialty must be a non-empty string",
                    details={"field": "specialty"},
                )
            cleaned_spec = raw_spec.strip()
            valid_ids = get_valid_specialty_ids()
            if cleaned_spec not in valid_ids:
                raise ValidationError(
                    message="Invalid specialty id",
                    details={"field": "specialty", "allowed_ids": sorted(valid_ids)},
                )

            if cleaned_spec == "other":
                if "specialty_other" not in payload:
                    raise ValidationError(
                        message="specialty_other is required when specialty is 'other'",
                        details={"field": "specialty_other"},
                    )
                clean_update["specialty"] = "other"
                clean_update["specialty_other"] = self._validate_specialty_other_value(
                    payload["specialty_other"]
                )
            else:
                if "specialty_other" in payload and payload["specialty_other"] is not None:
                    raw_other = payload["specialty_other"]
                    if not isinstance(raw_other, str) or raw_other.strip() != "":
                        raise ValidationError(
                            message="specialty_other is only allowed when specialty is 'other'",
                            details={"field": "specialty_other"},
                        )
                clean_update["specialty"] = cleaned_spec
                clean_update["specialty_other"] = None
            return

        # Only specialty_other was sent; verify the existing doctor profile uses "other".
        existing = await self.user_repo.get_by_uid(uid)
        if not existing:
            raise NotRegisteredError(
                message="User is not registered",
                error_code="NOT_REGISTERED",
            )
        if existing.get("specialty") != "other":
            raise ValidationError(
                message="specialty_other is only allowed when specialty is 'other'",
                details={"field": "specialty_other"},
            )
        clean_update["specialty_other"] = self._validate_specialty_other_value(
            payload["specialty_other"]
        )

