"""Unit tests for report-worker PDF and CSV report generation."""

import pytest

from generator import generate_csv_report, generate_pdf_report, generate_report_bytes


def test_generate_trip_csv_and_pdf_with_duration_seconds():
    vehicle = {"vehicle_id": "XEV-DEMO-001", "model": "XEV 9S"}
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
    assert "XEV-DEMO-001" in csv_text
    assert "trp_1" in csv_text
    assert "45.0" in csv_text
    assert "32.5" in csv_text
    assert "Home" in csv_text

    pdf_with_trips = generate_pdf_report(vehicle, trips, "2026-11-25", "2026-11-25")
    pdf_empty = generate_pdf_report(vehicle, [], "2026-11-25", "2026-11-25")
    assert pdf_with_trips.startswith(b"%PDF-")
    assert pdf_empty.startswith(b"%PDF-")


def test_generate_energy_csv_and_pdf_with_trips_and_sessions():
    vehicle = {"vehicle_id": "XEV-DEMO-001", "model": "XEV 9S"}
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
            "session_id": "sess_1",
            "started_at": "2026-11-25T18:00:00Z",
            "status": "completed",
            "starting_battery_percentage": 30.0,
            "ending_battery_percentage": 80.0,
            "duration_seconds": 1800.0,
            "average_charging_power_kw": 7.0,
            "peak_charging_power_kw": 7.2,
        }
    ]

    csv_data, csv_mime = generate_report_bytes(
        "csv", vehicle, trips, report_type="energy", sessions=sessions,
        from_date="2026-11-25", to_date="2026-11-25",
    )
    csv_text = csv_data.decode("utf-8")
    assert csv_mime == "text/csv"
    assert "Vehicle Energy Report" in csv_text
    assert "sess_1" in csv_text
    assert "16.0" in csv_text  # efficiency 8/50 * 100
    assert "30.0" in csv_text

    pdf_data, pdf_mime = generate_report_bytes(
        "pdf", vehicle, trips, report_type="energy", sessions=sessions,
        from_date="2026-11-25", to_date="2026-11-25",
    )
    assert pdf_mime == "application/pdf"
    assert pdf_data.startswith(b"%PDF-")

    empty_pdf, _ = generate_report_bytes("pdf", vehicle, [], report_type="energy", sessions=[])
    assert empty_pdf.startswith(b"%PDF-")


def test_generate_report_bytes_rejects_invalid_type_or_format():
    vehicle = {"vehicle_id": "XEV-DEMO-001"}
    with pytest.raises(ValueError, match="Unsupported report format"):
        generate_report_bytes("xlsx", vehicle, [])
    with pytest.raises(ValueError, match="Unsupported report type"):
        generate_report_bytes("pdf", vehicle, [], report_type="unknown")
