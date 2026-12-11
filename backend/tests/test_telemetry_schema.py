
import pytest
from backend.app.schemas.telemetry import TelemetryPayload
from pydantic import ValidationError


@pytest.fixture
def valid_telemetry():
    return {
        "vehicle_id": "XEV9S-001",
        "timestamp": "2026-11-23T09:30:00+00:00",
        "battery_percentage": 80.0,
        "estimated_range_km": 300.0,
        "speed_kph": 0.0,
        "odometer_km": 1200.5,
        "latitude": 8.5241,
        "longitude": 76.9366,
        "operating_state": "parked",
        "is_locked": True,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
    }


def test_valid_telemetry_payload(valid_telemetry):
    telemetry = TelemetryPayload(**valid_telemetry)

    assert telemetry.vehicle_id == "XEV9S-001"
    assert telemetry.battery_percentage == 80.0
    assert telemetry.operating_state == "parked"


@pytest.mark.parametrize(
    ("operating_state", "charging_status", "charging_power_kw"),
    [
        ("parked", "disconnected", 0.0),
        ("parked", "connected", 0.0),
        ("charging", "charging", 7.2),
        ("charging", "paused", 0.0),
        ("interrupted", "interrupted", 0.0),
    ],
)
def test_supported_charging_statuses_are_accepted(
    valid_telemetry,
    operating_state,
    charging_status,
    charging_power_kw,
):
    valid_telemetry["operating_state"] = operating_state
    valid_telemetry["charging_status"] = charging_status
    valid_telemetry["charging_power_kw"] = charging_power_kw

    telemetry = TelemetryPayload(**valid_telemetry)

    assert telemetry.charging_status == charging_status


def test_missing_required_field_rejected(valid_telemetry):
    valid_telemetry.pop("battery_percentage")

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


@pytest.mark.parametrize("battery", [-1, 101])
def test_invalid_battery_percentage_rejected(valid_telemetry, battery):
    valid_telemetry["battery_percentage"] = battery

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


@pytest.mark.parametrize(
    ("latitude", "longitude"),
    [(91, 0), (-91, 0), (0, 181), (0, -181)],
)
def test_invalid_coordinates_rejected(
    valid_telemetry,
    latitude,
    longitude,
):
    valid_telemetry["latitude"] = latitude
    valid_telemetry["longitude"] = longitude

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


@pytest.mark.parametrize(
    ("latitude", "longitude"),
    [(None, 76.9366), (8.5241, None)],
)
def test_incomplete_coordinates_rejected(
    valid_telemetry,
    latitude,
    longitude,
):
    valid_telemetry["latitude"] = latitude
    valid_telemetry["longitude"] = longitude

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


@pytest.mark.parametrize(
    "operating_state",
    ["unknown", "idle", "offline"],
)
def test_invalid_operating_state_rejected(
    valid_telemetry,
    operating_state,
):
    valid_telemetry["operating_state"] = operating_state

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


@pytest.mark.parametrize(
    "charging_status",
    ["unknown", "offline"],
)
def test_invalid_charging_status_rejected(
    valid_telemetry,
    charging_status,
):
    valid_telemetry["charging_status"] = charging_status

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


def test_unexpected_field_rejected(valid_telemetry):
    valid_telemetry["unexpected_field"] = "not-allowed"

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


def test_negative_measurement_rejected(valid_telemetry):
    valid_telemetry["speed_kph"] = -10

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


def test_optional_recovery_fields_accepted_and_trimmed(valid_telemetry):
    valid_telemetry["event_id"] = "  evt-123  "
    valid_telemetry["state_version"] = 4
    valid_telemetry["state_hash"] = "  abc123  "

    telemetry = TelemetryPayload(**valid_telemetry)

    assert telemetry.event_id == "evt-123"
    assert telemetry.state_version == 4
    assert telemetry.state_hash == "abc123"


def test_legacy_payload_without_recovery_fields_remains_valid(valid_telemetry):
    telemetry = TelemetryPayload(**valid_telemetry)

    assert telemetry.event_id is None
    assert telemetry.state_version is None
    assert telemetry.state_hash is None


@pytest.mark.parametrize("bad_version", [-1, True, False])
def test_invalid_state_version_rejected(valid_telemetry, bad_version):
    valid_telemetry["state_version"] = bad_version

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)


@pytest.mark.parametrize("field", ["event_id", "state_hash"])
def test_blank_optional_identifier_rejected(valid_telemetry, field):
    valid_telemetry[field] = "   "

    with pytest.raises(ValidationError):
        TelemetryPayload(**valid_telemetry)
