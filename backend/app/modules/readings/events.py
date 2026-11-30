from datetime import datetime
import logging
from typing import Any

from app.agents.safety_rules import get_rule_engine

logger = logging.getLogger(__name__)


async def raise_reading_event(
    reading: dict[str, Any],
    *,
    patient_id: str | None = None,
    location: dict[str, float] | None = None,
    now: datetime | None = None,
) -> dict[str, Any]:
    """
    Hook invoked after a reading is successfully recorded.
    Evaluates threshold rules from triage_rules.json and triggers the emergency
    guardian alert pipeline when RED. Never logs reading values or notes.
    """
    from app.agents.guardian_alert import (
        format_reading_snapshot,
        get_guardian_alert_agent,
    )

    rule_eval = get_rule_engine().evaluate_reading(reading)
    logger.info(
        "Reading rule evaluation completed: reading_id=%s rule_ids=%s severity=%s",
        reading.get("id"),
        rule_eval.rule_ids,
        rule_eval.severity,
    )

    resolved_patient_id = (
        patient_id or reading.get("patient_id") or reading.get("user_id")
    )
    agent = get_guardian_alert_agent()

    if rule_eval.severity == "red" and rule_eval.notify_guardian:
        if resolved_patient_id:
            snapshot = format_reading_snapshot(reading)
            alert_res = await agent.send_emergency_alert(
                patient_id=str(resolved_patient_id),
                source="reading",
                location=location,
                latest_reading=snapshot,
                now=now,
            )
            guardian_notified = bool(alert_res.get("guardian_notified", False))
            has_guardians = bool(alert_res.get("has_guardians", False))
        else:
            guardian_notified = False
            has_guardians = False
        return {
            "severity": "red",
            "show_emergency_actions": True,
            "guardian_notified": guardian_notified,
            "has_guardians": has_guardians,
        }

    has_guardians = (
        await agent.has_active_guardians(str(resolved_patient_id))
        if resolved_patient_id
        else False
    )
    return {
        "severity": "green",
        "show_emergency_actions": False,
        "guardian_notified": False,
        "has_guardians": has_guardians,
    }
