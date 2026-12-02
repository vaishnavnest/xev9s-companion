"""Report file generation (PDF and CSV) for XEV 9S trip & energy reports."""

import csv
import io
from datetime import UTC, datetime
from typing import Any

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

from analytics import compute_trip_summary, format_duration_minutes, format_location
from energy_generator import generate_energy_csv, generate_energy_pdf


def _fmt(value: float | None, suffix: str = "") -> str:
    return f"{value}{suffix}" if value is not None else "N/A"

SUPPORTED_REPORT_TYPES = {"trip", "energy"}


def _format_trip_rows(trips: list[dict[str, Any]]) -> list[list[str]]:
    """Convert MongoDB trip documents into tabular string rows."""
    rows = [[
        "Trip ID", "Start Time", "End Time", "Distance (km)",
        "Duration (min)", "Avg Speed (km/h)", "Energy (kWh)", "Start", "End",
    ]]
    for trip in trips:
        rows.append([
            str(trip.get("trip_id", "N/A")),
            str(trip.get("started_at", "N/A"))[:19],
            str(trip.get("ended_at", "N/A"))[:19],
            _fmt(trip.get("distance_km")),
            format_duration_minutes(trip.get("duration_seconds")),
            _fmt(trip.get("average_speed_kmh")),
            _fmt(trip.get("energy_consumed_kwh")),
            format_location(trip.get("start_location")),
            format_location(trip.get("end_location")),
        ])
    return rows


def _compute_totals(trips: list[dict[str, Any]]) -> tuple[float, float, float]:
    """Return (total_distance_km, total_energy_kwh, kwh_per_100km)."""
    total_distance = sum(float(t.get("distance_km") or 0.0) for t in trips)
    total_energy = sum(float(t.get("energy_consumed_kwh") or 0.0) for t in trips)
    efficiency = (total_energy / total_distance * 100.0) if total_distance > 0 else 0.0
    return total_distance, total_energy, efficiency


def generate_csv_report(
    vehicle: dict[str, Any],
    trips: list[dict[str, Any]],
    from_date: str | None = None,
    to_date: str | None = None,
) -> bytes:
    """Build a UTF-8 CSV report containing vehicle summary and trip rows."""
    total_distance, total_energy, efficiency = _compute_totals(trips)
    title = "Vehicle Energy Report" if report_type == "energy" else "Vehicle Trip Report"
    buffer = io.StringIO()
    writer = csv.writer(buffer)
    summary = compute_trip_summary(trips)

    writer.writerow([f"XEV 9S Companion - {title}"])
    writer.writerow(["Vehicle ID", vehicle.get("vehicle_id", "unknown")])
    writer.writerow(["Model", vehicle.get("model", "XEV 9S")])
    writer.writerow(["Period", f"{from_date or 'N/A'} to {to_date or 'N/A'}"])
    writer.writerow(["Generated At (UTC)", datetime.now(UTC).isoformat()])
    writer.writerow(["Completed Trips", summary["trip_count"]])
    writer.writerow(["Total Distance (km)", _fmt(summary["total_distance_km"])])
    writer.writerow(["Total Duration (min)", format_duration_minutes(summary["total_duration_seconds"])])
    writer.writerow(["Average Speed (km/h)", _fmt(summary["average_speed_kmh"])])
    writer.writerow([])

    for row in _format_trip_rows(trips):
        writer.writerow(row)

    return buffer.getvalue().encode("utf-8")


def generate_pdf_report(
    vehicle: dict[str, Any],
    trips: list[dict[str, Any]],
    from_date: str | None = None,
    to_date: str | None = None,
) -> bytes:
    """Build a PDF trip report using ReportLab."""
    buffer = io.BytesIO()
    doc = SimpleDocTemplate(buffer, pagesize=A4)
    styles = getSampleStyleSheet()
    summary = compute_trip_summary(trips)

    elements: list[Any] = [
        Paragraph("XEV 9S Companion — Vehicle Trip Report", styles["Title"]),
        Spacer(1, 10),
        Paragraph(
            f"<b>Vehicle ID:</b> {vehicle.get('vehicle_id', 'unknown')} | "
            f"<b>Model:</b> {vehicle.get('model', 'XEV 9S')}",
            styles["Normal"],
        ),
        Paragraph(f"<b>Reporting Period:</b> {from_date or 'N/A'} to {to_date or 'N/A'}", styles["Normal"]),
        Paragraph(f"<b>Generated At:</b> {datetime.now(UTC).strftime('%Y-%m-%d %H:%M:%S UTC')}", styles["Normal"]),
        Paragraph(
            f"<b>Completed Trips:</b> {summary['trip_count']} | "
            f"<b>Total Distance:</b> {_fmt(summary['total_distance_km'], ' km')} | "
            f"<b>Duration:</b> {format_duration_minutes(summary['total_duration_seconds'])} min | "
            f"<b>Avg Speed:</b> {_fmt(summary['average_speed_kmh'], ' km/h')}",
            styles["Normal"],
        ),
        Spacer(1, 14),
    ]

    if trips:
        table = Table(_format_trip_rows(trips), repeatRows=1)
        table.setStyle(TableStyle([
            ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#1F2937")),
            ("TEXTCOLOR", (0, 0), (-1, 0), colors.whitesmoke),
            ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
            ("GRID", (0, 0), (-1, -1), 0.5, colors.grey),
            ("FONTSIZE", (0, 0), (-1, -1), 7),
        ]))
        elements.append(table)
    else:
        elements.append(Paragraph("No completed trips recorded for this period.", styles["Italic"]))

    doc.build(elements)
    return buffer.getvalue()


def generate_report_bytes(
    report_format: str,
    vehicle: dict[str, Any],
    trips: list[dict[str, Any]],
    report_type: str = "trip",
    sessions: list[dict[str, Any]] | None = None,
    from_date: str | None = None,
    to_date: str | None = None,
) -> tuple[bytes, str]:
    """Generate report bytes and MIME content type for the requested type/format."""
    fmt = report_format.lower().strip()
    rtype = report_type.lower().strip()
    if rtype not in {"trip", "energy"}:
        raise ValueError(f"Unsupported report type: {report_type}")
    if fmt not in {"csv", "pdf"}:
        raise ValueError(f"Unsupported report format: {report_format}")

    if rtype == "energy":
        session_list = sessions or []
        if fmt == "csv":
            return generate_energy_csv(vehicle, trips, session_list, from_date, to_date), "text/csv"
        return generate_energy_pdf(vehicle, trips, session_list, from_date, to_date), "application/pdf"

    if fmt == "csv":
        return generate_csv_report(vehicle, trips, from_date, to_date), "text/csv"
    return generate_pdf_report(vehicle, trips, from_date, to_date), "application/pdf"
