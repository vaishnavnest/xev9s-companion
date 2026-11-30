import os

from dotenv import load_dotenv

load_dotenv()

LOW_BATTERY_THRESHOLD_PERCENT = float(
    os.getenv("LOW_BATTERY_THRESHOLD_PERCENT", "20")
)
LOW_BATTERY_REARM_PERCENT = float(
    os.getenv("LOW_BATTERY_REARM_PERCENT", "25")
)

if not 0 < LOW_BATTERY_THRESHOLD_PERCENT < 100:
    raise ValueError("LOW_BATTERY_THRESHOLD_PERCENT must be between 0 and 100")

if not LOW_BATTERY_THRESHOLD_PERCENT < LOW_BATTERY_REARM_PERCENT <= 100:
    raise ValueError(
        "LOW_BATTERY_REARM_PERCENT must be greater than "
        "LOW_BATTERY_THRESHOLD_PERCENT and at most 100"
    )
