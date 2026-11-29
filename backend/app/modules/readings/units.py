from typing import Final

MMOL_TO_MGDL_FACTOR: Final[float] = 18.0
SUGAR_UNITS: Final[tuple[str, str]] = ("mg/dL", "mmol/L")
SUGAR_RANGES: Final[dict[str, tuple[float, float]]] = {
    "mg/dL": (20.0, 600.0),
    "mmol/L": (1.1, 33.3),
}


def mmol_to_mgdl(value: float) -> float:
    """Convert a blood sugar reading from mmol/L to mg/dL (1 mmol/L = 18 mg/dL)."""
    return round(float(value) * MMOL_TO_MGDL_FACTOR, 4)


def mgdl_to_mmol(value: float) -> float:
    """Convert a blood sugar reading from mg/dL to mmol/L (1 mmol/L = 18 mg/dL)."""
    return round(float(value) / MMOL_TO_MGDL_FACTOR, 4)


def convert_sugar(value: float, from_unit: str, to_unit: str) -> float:
    """Convert a blood sugar value between 'mg/dL' and 'mmol/L'."""
    if from_unit not in SUGAR_UNITS:
        raise ValueError(f"Unsupported sugar unit: '{from_unit}'. Must be 'mg/dL' or 'mmol/L'.")
    if to_unit not in SUGAR_UNITS:
        raise ValueError(f"Unsupported sugar unit: '{to_unit}'. Must be 'mg/dL' or 'mmol/L'.")
    if from_unit == to_unit:
        return float(value)
    if from_unit == "mmol/L" and to_unit == "mg/dL":
        return mmol_to_mgdl(value)
    return mgdl_to_mmol(value)
