from datetime import date, datetime, timedelta
import re
from typing import Any
from zoneinfo import ZoneInfo

DHAKA_TZ = ZoneInfo("Asia/Dhaka")
_TIME_REGEX = re.compile(r"^([01]\d|2[0-3]):[0-5]\d$")
_DATE_REGEX = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def now_dhaka() -> datetime:
    """Return the current datetime in Asia/Dhaka timezone."""
    return datetime.now(DHAKA_TZ)


def today_dhaka_date() -> date:
    """Return today's date in Asia/Dhaka timezone."""
    return now_dhaka().date()


def today_dhaka_str() -> str:
    """Return today's date string 'YYYY-MM-DD' in Asia/Dhaka timezone."""
    return today_dhaka_date().strftime("%Y-%m-%d")


def to_iso_dhaka(dt: datetime) -> str:
    """Format datetime as ISO 8601 with Asia/Dhaka timezone (+06:00)."""
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=DHAKA_TZ)
    else:
        dt = dt.astimezone(DHAKA_TZ)
    return dt.isoformat()


def build_scheduled_at(date_str: str, time_str: str) -> datetime:
    """
    Construct an aware datetime in Asia/Dhaka timezone from date 'YYYY-MM-DD'
    and time 'HH:MM'.
    """
    date_clean = date_str[:10]
    time_clean = time_str[:5]
    y, m, d = [int(p) for p in date_clean.split("-")]
    hour, minute = [int(p) for p in time_clean.split(":")]
    return datetime(y, m, d, hour, minute, 0, tzinfo=DHAKA_TZ)


def parse_datetime_dhaka(val: Any) -> datetime | None:
    """Parse various datetime representations into an aware Asia/Dhaka datetime."""
    if val is None:
        return None
    if isinstance(val, datetime):
        if val.tzinfo is None:
            return val.replace(tzinfo=DHAKA_TZ)
        return val.astimezone(DHAKA_TZ)
    if isinstance(val, str):
        val = val.strip()
        if not val:
            return None
        try:
            dt = datetime.fromisoformat(val)
            if dt.tzinfo is None:
                return dt.replace(tzinfo=DHAKA_TZ)
            return dt.astimezone(DHAKA_TZ)
        except Exception:
            return None
    return None


def deterministic_dose_id(date_str: str, time_str: str, medicine_id: str) -> str:
    """
    Generate deterministic dose_log ID: {date}_{time}_{medicine_id}.
    Example: 20261022_0800_med-001
    """
    date_compact = date_str[:10].replace("-", "")
    time_compact = time_str[:5].replace(":", "")
    return f"{date_compact}_{time_compact}_{medicine_id}"


def validate_time_format(time_str: str) -> bool:
    """Validate that a string is in 24-hour HH:MM format."""
    return bool(_TIME_REGEX.match(time_str.strip()))


def validate_date_format(date_str: str) -> bool:
    """Validate that a string is in YYYY-MM-DD format."""
    return bool(_DATE_REGEX.match(date_str.strip()))
