from app.agents.registry import ToolRegistry
from app.agents.tools.appointment_tools import register_appointment_tools
from app.agents.tools.doctor_tools import register_doctor_tools
from app.agents.tools.medicine_tools import register_medicine_tools
from app.agents.tools.reading_tools import register_reading_tools


def register_all_tools(registry: ToolRegistry) -> None:
    """Register all active domain tools onto the shared ToolRegistry."""
    register_medicine_tools(registry)
    register_reading_tools(registry)
    register_doctor_tools(registry)
    register_appointment_tools(registry)
