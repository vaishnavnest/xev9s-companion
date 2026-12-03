"""Unit tests for report-worker PDF, CSV, and analytics calculations."""

from datetime import datetime, timedelta, timezone

import pytest

from analytics import (
    compute_charging_summary,
    compute_energy_trend,
    compute_trip_summary,
    format_duration_minutes,
    parse_date_range,
)
from generator import generate_csv_report, generate_pdf_report, generate_report_bytes


def test_generate_trip_csv_and_pdf_with_duration_and_energy():
    vehicle = {"vehicle_id": "XEV & 9S <1>", "model": "XEV & Co <Test>"}
    trips = [
        {
            "trip_id": "trp_1",
            "started_at": "2026-11-25T08:00:00Z",
            "ended_at": "2026-11-25T08:45:00Z",
            "distance_km": 32.5,
            "duration_seconds": 2700,
            "average_speed_kmh": 43.3,
            "energy_consumed_kwh": 5.8,
            "start_location": {"description": "Home"},
            "end_location": {"latitude": 12.9716, "longitude": 77.5946},
        }
    ]

    csv_text = generate_csv_report(vehicle, trips, "2026-11-25", "2026-11-25").decode("utf-8")
    assert "trp_1" in csv_text
    assert "45.0" in csv_text
    assert "Total Energy (kWh),5.8" in csv_text

    pdf_with_trips = generate_pdf_report(vehicle, trips, "2026-11-25", "2026-11-25")
    pdf_empty = generate_pdf_report(vehicle, [], "2026-11-25", "2026-11-25")
    assert pdf_with_trips.startswith(b"%PDF-")
    assert pdf_empty.startswith(b"%PDF-")


def test_generate_energy_zero_kw_and_xml_escaping_and_trend_pdf():
    vehicle = {"vehicle_id": "XEV-DEMO-001", "model": "XEV <Special> & 9S"}
    trips = [
        {
            "trip_id": "trp_1",
            "started_at": "2026-11-25T08:00:00Z",
            "distance_km": 50.0,
            "duration_seconds": 3600,
            "energy_consumed_kwh": 8.0,
        }
    ]
    sessions = [
        {
            "session_id": "sess_0",
            "started_at": "2026-11-25T18:00:00Z",
            "status": "paused",
            "starting_battery_percentage": 30.0,
            "ending_battery_percentage": 30.0,
            "duration_seconds": 600.0,
            "average_charging_power_kw": 0.0,
            "peak_charging_power_kw": 0.0,
            "charging_power_kw": 7.2,
        }
    ]

    csv_data, csv_mime = generate_report_bytes(
        "csv", vehicle, trips, report_type="energy", sessions=sessions,
        from_date="2026-11-25", to_date="2026-11-25",
    )
    csv_text = csv_data.decode("utf-8")
    assert csv_mime == "text/csv"
    assert "Average Charging Power (kW),0.0" in csv_text
    assert "Peak Charging Power (kW),0.0" in csv_text
    assert "sess_0,2026-11-25T18:00:00,paused,30.0%,30.0%,10.0,0.0,0.0" in csv_text

    pdf_data, pdf_mime = generate_report_bytes(
        "pdf", vehicle, trips, report_type="energy", sessions=sessions,
        from_date="2026-11-25", to_date="2026-11-25",
    )
    assert pdf_mime == "application/pdf"
    assert pdf_data.startswith(b"%PDF-")


def test_analytics_edge_cases_timezone_and_validation():
    ist = timezone(timedelta(hours=5, minutes=30))
    trips = [
        {"started_at": datetime(2026, 11, 26, 1, 0, tzinfo=ist), "distance_km": 0.0, "energy_consumed_kwh": 1.2, "duration_seconds": "bad"},
        {"started_at": "2026-11-25T23:30:00-05:00", "distance_km": True, "energy_consumed_kwh": float("nan"), "duration_seconds": 300},
    ]
    summary = compute_trip_summary(trips)
    assert summary["total_distance_km"] == 0.0
    assert summary["efficiency_kwh_per_100_km"] is None
    assert summary["total_duration_seconds"] == 300.0

    trend = compute_energy_trend(trips)
    assert [pt["date"] for pt in trend] == ["2026-11-25", "2026-11-26"]

    chg = compute_charging_summary([
        {"duration_seconds": 60, "average_charging_power_kw": 0.0, "peak_charging_power_kw": 0.0, "charging_power_kw": 11.0}
    ])
    assert chg == {"session_count": 1, "total_duration_seconds": 60.0, "average_power_kw": 0.0, "peak_power_kw": 0.0}
    assert format_duration_minutes("invalid") == "N/A"
    assert format_duration_minutes(True) == "N/A"

    with pytest.raises(ValueError, match="after"):
        parse_date_range("2026-11-26", "2026-11-25")
    with pytest.raises(ValueError, match="together"):
        parse_date_range("2026-11-25", None)


def test_generate_report_bytes_rejects_invalid_type_or_format():
    vehicle = {"vehicle_id": "XEV-DEMO-001"}
    with pytest.raises(ValueError, match="Unsupported report format"):
        generate_report_bytes("xlsx", vehicle, [])
    with pytest.raises(ValueError, match="Unsupported report type"):
        generate_report_bytes("pdf", vehicle, [], report_type="unknown")
