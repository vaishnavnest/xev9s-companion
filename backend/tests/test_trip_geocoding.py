from datetime import UTC, datetime, timedelta
from unittest.mock import MagicMock

from backend.app.repositories.trip_repository import TripRepository
from backend.app.schemas.telemetry import TelemetryPayload
from backend.app.services.geocoding_service import GeocodingService
from backend.app.services.trip_calculations import resolve_location_description
from backend.app.services.trip_lifecycle import TripLifecycleManager
from backend.app.services.trip_service import TripService


def _telemetry(**kwargs) -> TelemetryPayload:
    defaults = {
        "vehicle_id": "XEV-001",
        "timestamp": datetime(2026, 12, 1, 10, 0, tzinfo=UTC),
        "battery_percentage": 80.0,
        "estimated_range_km": 300.0,
        "speed_kph": 40.0,
        "odometer_km": 1000.0,
        "latitude": 12.9716,
        "longitude": 77.5946,
        "operating_state": "driving",
        "is_locked": False,
        "charging_status": "disconnected",
        "charging_power_kw": 0.0,
        "cabin_preconditioning_active": False,
    }
    defaults.update(kwargs)
    return TelemetryPayload(**defaults)


def _fake_trip_repo():
    stored: dict[str, dict] = {}
    col = MagicMock()

    def insert_one(doc):
        stored[doc["trip_id"]] = dict(doc)
        return MagicMock(inserted_id="obj-1")

    def find_one(query):
        for doc in stored.values():
            if all(doc.get(k) == v for k, v in query.items()):
                return dict(doc)
        return None

    def find_one_and_update(query, update, return_document=None):
        doc = find_one(query)
        if doc is None:
            return None
        doc.update(update["$set"])
        stored[doc["trip_id"]] = doc
        return dict(doc)

    col.insert_one.side_effect = insert_one
    col.find_one.side_effect = find_one
    col.find_one_and_update.side_effect = find_one_and_update
    col.update_one.return_value = MagicMock(modified_count=1)
    return TripRepository(col), stored


def test_trip_start_and_end_populate_and_persist_geocoded_descriptions():
    http_get = MagicMock(
        side_effect=[
            {"address": {"road": "MG Road", "city": "Bengaluru"}},
            {"address": {"road": "100 Feet Road", "suburb": "Indiranagar", "city": "Bengaluru"}},
        ]
    )
    geocoder = GeocodingService(http_get=http_get, sleep_fn=lambda _s: None)
    repo, stored = _fake_trip_repo()
    manager = TripLifecycleManager(repo, geocoding_service=geocoder)

    t0 = datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    started = manager.process_telemetry(_telemetry(timestamp=t0, latitude=12.9716, longitude=77.5946))
    assert started is not None
    assert started["start_location"] == {
        "latitude": 12.9716,
        "longitude": 77.5946,
        "description": "MG Road, Bengaluru",
    }

    completed = manager.process_telemetry(
        _telemetry(
            timestamp=t0 + timedelta(minutes=20),
            operating_state="parked",
            speed_kph=0.0,
            odometer_km=1012.5,
            battery_percentage=76.0,
            latitude=12.9784,
            longitude=77.6408,
        )
    )
    assert completed is not None
    assert completed["start_location"]["description"] == "MG Road, Bengaluru"
    assert completed["end_location"] == {
        "latitude": 12.9784,
        "longitude": 77.6408,
        "description": "100 Feet Road, Indiranagar, Bengaluru",
    }
    assert stored[completed["trip_id"]]["end_location"]["description"] == "100 Feet Road, Indiranagar, Bengaluru"


def test_geocoding_failure_does_not_block_trip_start_or_completion():
    geocoder = MagicMock()
    geocoder.reverse_geocode.side_effect = RuntimeError("nominatim down")
    repo, _ = _fake_trip_repo()
    manager = TripLifecycleManager(repo, geocoding_service=geocoder)

    t0 = datetime(2026, 12, 1, 10, 0, tzinfo=UTC)
    started = manager.process_telemetry(_telemetry(timestamp=t0))
    assert started is not None
    assert started["start_location"] == {"latitude": 12.9716, "longitude": 77.5946, "description": None}

    completed = manager.process_telemetry(
        _telemetry(
            timestamp=t0 + timedelta(minutes=10),
            operating_state="parked",
            speed_kph=0.0,
            odometer_km=1005.0,
            latitude=12.98,
            longitude=77.60,
        )
    )
    assert completed is not None
    assert completed["status"] == "completed"
    assert completed["end_location"] == {"latitude": 12.98, "longitude": 77.60, "description": None}


def test_missing_and_invalid_coordinates_skip_geocoding():
    geocoder = MagicMock()
    assert resolve_location_description(geocoder, None, None) is None
    assert resolve_location_description(geocoder, float("nan"), 77.59) is None
    assert resolve_location_description(geocoder, 95.0, 77.59) is None
    assert resolve_location_description(geocoder, True, 77.59) is None
    geocoder.reverse_geocode.assert_not_called()

    repo, _ = _fake_trip_repo()
    manager = TripLifecycleManager(repo, geocoding_service=geocoder)
    started = manager.process_telemetry(_telemetry(latitude=None, longitude=None))
    assert started is not None
    assert started["start_location"] == {"latitude": None, "longitude": None, "description": None}
    geocoder.reverse_geocode.assert_not_called()


def test_get_trips_does_not_geocode_and_handles_legacy_records_without_description():
    legacy_trip = {
        "trip_id": "trp_legacy",
        "vehicle_id": "XEV-001",
        "status": "completed",
        "started_at": datetime(2026, 11, 1, 8, 0, tzinfo=UTC),
        "ended_at": datetime(2026, 11, 1, 8, 30, tzinfo=UTC),
        "start_location": {"latitude": 12.9716, "longitude": 77.5946},
        "end_location": {"latitude": 12.9784, "longitude": 77.6408},
        "distance_km": 5.0,
        "duration_seconds": 1800,
        "energy_consumed_kwh": 1.0,
        "route": [],
    }
    trip_repo = MagicMock()
    trip_repo.list_trips.return_value = ([legacy_trip], 1)
    trip_repo.get_trip_by_id.return_value = legacy_trip
    vehicle_repo = MagicMock()
    vehicle_repo.get_vehicle_by_id.return_value = {"vehicle_id": "XEV-001", "is_active": True}
    vehicle_repo.is_vehicle_associated_with_user.return_value = True

    geocoder = MagicMock()
    lifecycle = TripLifecycleManager(trip_repo, geocoding_service=geocoder)
    service = TripService(trip_repo, vehicle_repo, lifecycle)

    listed = service.list_trips("user-1", "XEV-001")
    detail = service.get_trip_detail("user-1", "XEV-001", "trp_legacy")

    assert listed.trips[0].start_location.description is None
    assert detail.end_location is not None and detail.end_location.description is None
    geocoder.reverse_geocode.assert_not_called()
