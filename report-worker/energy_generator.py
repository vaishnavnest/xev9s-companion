"""PDF and CSV generation for XEV 9S energy reports."""

import csv
import io
from datetime import UTC, datetime
from typing import Any

from reportlab.lib import colors
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.platypus import Paragraph, SimpleDocTemplate, Spacer, Table, TableStyle

from analytics import (
    compute_charging_summary,
    compute_energy_trend,
    compute_trip_summary,
    format_duration_minutes,
)


def _fmt(value: float | None, suffix: str = "") -> str:
    return f"{value}{suffix}" if value is not None else "N/A"


def _session_rows(sessions: list[dict[str, Any]]) -> list[list[str]]:
    rows = [[
        "Session ID", "Started At", "Status", "Start %", "End %",
        "Duration (min)", "Avg kW", "Peak kW",
    ]]
    for s in sessions:
        avg_kw = s.get("average_charging_power_kw") or s.get("charging_power_kw")
        peak_kw = s.get("peak_charging_power_kw") or s.get("charging_power_kw")
        rows.append([
            str(s.get("session_id", "N/A")),
            str(s.get("started_at", "N/A"))[:19],
            str(s.get("status", "N/A")),
            _fmt(s.get("starting_battery_percentage"), "%"),
            _fmt(s.get("ending_battery_percentage"), "%"),
            format_duration_minutes(s.get("duration_seconds")),
            _fmt(avg_kw),
            _fmt(peak_kw),
        ])
    return rows


def generate_energy_csv(
    vehicle: dict[str, Any],
    trips: list[dict[str, Any]],
    sessions: list[dict[str, Any]],
    from_date: str | None = None,
    to_date: str | None = None,
) -> bytes:
    """Build a UTF-8 CSV energy report from recorded trips and charging sessions."""
    buffer = io.StringIO()
    writer = csv.writer(buffer)
    trip_sum = compute_trip_summary(trips)
    chg_sum = compute_charging_summary(sessions)

    writer.writerow(["XEV 9S Companion - Vehicle Energy Report"])
    writer.writerow(["Vehicle ID", vehicle.get("vehicle_id", "unknown")])
    writer.writerow(["Model", vehicle.get("model", "XEV 9S")])
    writer.writerow(["Period", f"{from_date or 'N/A'} to {to_date or 'N/A'}"])
    writer.writerow(["Generated At (UTC)", datetime.now(UTC).isoformat()])
    writer.writerow([])
    writer.writerow(["Driving Energy Summary"])
    writer.writerow(["Completed Trips", trip_sum["trip_count"]])
    writer.writerow(["Total Distance (km)", _fmt(trip_sum["total_distance_km"])])
    writer.writerow(["Total Driving Energy (kWh)", _fmt(trip_sum["total_energy_kwh"])])
    writer.writerow(["Efficiency (kWh/100km)", _fmt(trip_sum["efficiency_kwh_per_100_km"])])
    writer.writerow([])
    writer.writerow(["Daily Energy Trend", "Trips", "Distance (km)", "Energy (kWh)"])
    for pt in compute_energy_trend(trips):
        writer.writerow([
            pt["date"], pt["trip_count"], _fmt(pt["distance_km"]), _fmt(pt["energy_kwh"])
        ])
    writer.writerow([])
    writer.writerow(["Charging Sessions Summary (Recorded Measurements)"])
    writer.writerow(["Session Count", chg_sum["session_count"]])
    writer.writerow(["Total Charging Duration (min)", format_duration_minutes(chg_sum["total_duration_seconds"])])
    writer.writerow(["Average Charging Power (kW)", _fmt(chg_sum["average_power_kw"])])
    writer.writerow(["Peak Charging Power (kW)", _fmt(chg_sum["peak_power_kw"])])
    writer.writerow([])
    for row in _session_rows(sessions):
        writer.writerow(row)

    return buffer.getvalue().encode("utf-8")


def generate_energy_pdf(
    vehicle: dict[str, Any],
    trips: list[dict[str, Any]],
    sessions: list[dict[str, Any]],
    from_date: str | None = None,
    to_date: str | None = None,
) -> bytes:
    """Build a PDF energy report using ReportLab."""
    buffer = io.BytesIO()
    doc = SimpleDocTemplate(buffer, pagesize=A4)
    styles = getSampleStyleSheet()
    trip_sum = compute_trip_summary(trips)
    chg_sum = compute_charging_summary(sessions)

    elements: list[Any] = [
        Paragraph("XEV 9S Companion — Vehicle Energy Report", styles["Title"]),
        Spacer(1, 10),
        Paragraph(
            f"<b>Vehicle ID:</b> {vehicle.get('vehicle_id', 'unknown')} | "
            f"<b>Model:</b> {vehicle.get('model', 'XEV 9S')}",
            styles["Normal"],
        ),
        Paragraph(f"<b>Reporting Period:</b> {from_date or 'N/A'} to {to_date or 'N/A'}", styles["Normal"]),
        Paragraph(f"<b>Generated At:</b> {datetime.now(UTC).strftime('%Y-%m-%d %H:%M:%S UTC')}", styles["Normal"]),
        Spacer(1, 10),
        Paragraph(
            f"<b>Driving Energy:</b> {_fmt(trip_sum['total_energy_kwh'], ' kWh')} | "
            f"<b>Distance:</b> {_fmt(trip_sum['total_distance_km'], ' km')} | "
            f"<b>Efficiency:</b> {_fmt(trip_sum['efficiency_kwh_per_100_km'], ' kWh/100km')}",
            styles["Normal"],
        ),
        Paragraph(
            f"<b>Charging Sessions:</b> {chg_sum['session_count']} | "
            f"<b>Charging Duration:</b> {format_duration_minutes(chg_sum['total_duration_seconds'])} min | "
            f"<b>Avg/Peak Power:</b> {_fmt(chg_sum['average_power_kw'], ' kW')} / "
            f"{_fmt(chg_sum['peak_power_kw'], ' kW')}",
            styles["Normal"],
        ),
        Spacer(1, 14),
    ]

    if sessions:
        table = Table(_session_rows(sessions), repeatRows=1)
        table.setStyle(TableStyle([
            ("BACKGROUND", (0, 0), (-1, 0), colors.HexColor("#1F2937")),
            ("TEXTCOLOR", (0, 0), (-1, 0), colors.whitesmoke),
            ("FONTNAME", (0, 0), (-1, 0), "Helvetica-Bold"),
            ("GRID", (0, 0), (-1, -1), 0.5, colors.grey),
            ("FONTSIZE", (0, 0), (-1, -1), 8),
        ]))
        elements.append(table)
    else:
        elements.append(Paragraph("No charging sessions recorded for this period.", styles["Italic"]))

    doc.build(elements)
    return buffer.getvalue()
