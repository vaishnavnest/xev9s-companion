"""
Lightweight mock server for XEV 9S Companion Platform API.
Runs with Python standard library (no dependencies required).
Supports CORS and conforms to the OpenAPI envelope schema.

POST /control  — update live state without restarting:
  {"battery": 15.0, "vehicleState": "DRIVING", "speedKmh": 90.0,
   "chargingState": "CHARGING", "powerKw": 48.5, "isOnline": false}
"""

import json
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
import sys
import threading
import time
import urllib.parse
import urllib.request
from datetime import datetime, timedelta, timezone

PORT = 4010

# ── Shared mutable state (updated via POST /control) ─────────────────────────
_state_lock = threading.Lock()

_SAMPLE_ROUTE = [
    {"latitude": 12.9716, "longitude": 77.5946, "speed_kmh": 18.0},
    {"latitude": 12.9724, "longitude": 77.5958, "speed_kmh": 34.5},
    {"latitude": 12.9735, "longitude": 77.5975, "speed_kmh": 46.2},
    {"latitude": 12.9748, "longitude": 77.5992, "speed_kmh": 38.0},
    {"latitude": 12.9759, "longitude": 77.6010, "speed_kmh": 24.4},
    {"latitude": 12.9772, "longitude": 77.6032, "speed_kmh": 0.0},
]


def _build_mock_trips():
    now = datetime.now(timezone.utc)
    trips = []

    ongoing_start = now - timedelta(minutes=14)
    trips.append({
        "trip_id": "trp_ongoing_01",
        "status": "ongoing",
        "started_at": ongoing_start.isoformat(),
        "ended_at": None,
        "start_location": {
            "latitude": 12.9716,
            "longitude": 77.5946,
            "description": "MG Road, Bengaluru",
        },
        "end_location": None,
        "distance_km": 4.2,
        "duration_seconds": None,
        "energy_consumed_kwh": None,
        "average_speed_kmh": None,
        "battery": {"start_percent": 82.0, "end_percent": None},
        "route": [
            {**pt, "timestamp": (ongoing_start + timedelta(minutes=idx * 3)).isoformat()}
            for idx, pt in enumerate(_SAMPLE_ROUTE[:4])
        ],
    })

    empty_start = now - timedelta(hours=3)
    trips.append({
        "trip_id": "trp_empty_route",
        "status": "completed",
        "started_at": empty_start.isoformat(),
        "ended_at": (empty_start + timedelta(minutes=18)).isoformat(),
        "start_location": {
            "latitude": 12.9352,
            "longitude": 77.6245,
            "description": "Koramangala 4th Block, Bengaluru",
        },
        "end_location": {
            "latitude": 12.9784,
            "longitude": 77.6408,
            "description": "Indiranagar 100ft Road, Bengaluru",
        },
        "distance_km": 6.4,
        "duration_seconds": 1080,
        "energy_consumed_kwh": 1.1,
        "average_speed_kmh": 21.3,
        "battery": {"start_percent": 78.0, "end_percent": 76.0},
        "route": [],
    })

    null_start = now - timedelta(hours=28)
    trips.append({
        "trip_id": "trp_null_fields",
        "status": "completed",
        "started_at": null_start.isoformat(),
        "ended_at": (null_start + timedelta(minutes=25)).isoformat(),
        "start_location": {
            "latitude": 12.9716,
            "longitude": 77.5946,
            "description": "Cubbon Park, Bengaluru",
        },
        "end_location": None,
        "distance_km": 9.8,
        "duration_seconds": 1500,
        "energy_consumed_kwh": None,
        "average_speed_kmh": 23.5,
        "battery": {"start_percent": 70.0, "end_percent": None},
        "route": [
            {**pt, "timestamp": (null_start + timedelta(minutes=idx * 4)).isoformat()}
            for idx, pt in enumerate(_SAMPLE_ROUTE)
        ],
    })

    for i in range(1, 26):
        days_ago = (i - 1) // 2
        start = now - timedelta(days=days_ago, hours=2 + (i % 5))
        duration_sec = 900 + i * 120
        end = start + timedelta(seconds=duration_sec)
        dist = round(5.2 + i * 1.15, 1)
        energy = round(dist * 0.17, 1)
        avg_speed = round((dist / duration_sec) * 3600, 1)
        trips.append({
            "trip_id": f"trp_{100 + i:04d}",
            "status": "completed",
            "started_at": start.isoformat(),
            "ended_at": end.isoformat(),
            "start_location": {
                "latitude": 12.9716,
                "longitude": 77.5946,
                "description": "Whitefield Main Rd, Bengaluru" if i % 2 == 0 else "MG Road, Bengaluru",
            },
            "end_location": {
                "latitude": 12.9772,
                "longitude": 77.6032,
                "description": "Hebbal Flyover, Bengaluru" if i % 2 == 0 else "Trinity Circle, Bengaluru",
            },
            "distance_km": dist,
            "duration_seconds": duration_sec,
            "energy_consumed_kwh": energy,
            "average_speed_kmh": avg_speed,
            "battery": {"start_percent": 80.0, "end_percent": round(80.0 - energy * 1.3, 1)},
            "route": [
                {**pt, "timestamp": (start + timedelta(seconds=idx * (duration_sec // len(_SAMPLE_ROUTE)))).isoformat()}
                for idx, pt in enumerate(_SAMPLE_ROUTE)
            ],
        })

    trips.sort(key=lambda t: t["started_at"], reverse=True)
    return trips


mock_trips = _build_mock_trips()


def _build_mock_notifications():
    now = datetime.now(timezone.utc)
    templates = [
        ("LOW_BATTERY", "BATTERY", "Low battery alert", "Battery level dropped to 18%. Charge soon.", "CHARGING", None),
        ("CHARGING_STARTED", "CHARGING", "Charging started", "DC fast charging started at 48.5 kW.", "CHARGING", "ses_mock_01"),
        ("CHARGING_COMPLETED", "CHARGING", "Charging completed", "Vehicle reached your 80% target.", "CHARGING", "ses_mock_01"),
        ("CHARGING_INTERRUPTED", "CHARGING", "Charging interrupted", "Charging stopped unexpectedly at 62%.", "CHARGING", "ses_missing_999"),
        ("VEHICLE_UNLOCKED", "VEHICLE", "Vehicle unlocked", "Doors were unlocked via companion app.", "CONTROLS", None),
        ("COMMAND_FAILED", "REMOTE_OPERATION", "Remote command failed", "Lock command failed because the vehicle is in motion.", "CONTROLS", "cmd_9001"),
        ("COMMAND_TIMED_OUT", "REMOTE_OPERATION", "Remote command timed out", "Cabin preconditioning did not acknowledge in time.", "CONTROLS", "cmd_9002"),
        ("VEHICLE_OFFLINE", "CONNECTIVITY", "Vehicle offline", "No telemetry heartbeat received in the last 15 minutes.", "LOCATION", None),
        ("CONNECTIVITY_RESTORED", "CONNECTIVITY", "Connectivity restored", "Vehicle reconnected to the cloud platform.", "HOME", None),
        ("TRIP_COMPLETED", "VEHICLE", "Trip completed", "Completed an 18.4 km trip with 3.1 kWh consumed.", "TRIPS", "trp_0101"),
    ]
    items = []
    for i in range(45):
        n_type, cat, title, msg, screen, ref_id = templates[i % len(templates)]
        vid = "veh_mock_9s_02" if i % 3 == 0 else "veh_mock_9s_01"
        occurred = (now - timedelta(hours=i * 4, minutes=(i % 5) * 3)).strftime("%Y-%m-%dT%H:%M:%SZ")
        is_unread = (i % 3 != 2) if i < 14 else (i % 5 == 0)
        if i == 1:
            screen, ref_id = "TRIPS", "trp_missing_999"
        elif i == 2:
            screen, ref_id = "DRIVING_ENERGY", None
        elif i == 4:
            screen, ref_id = "PROFILE", None
        items.append({
            "notificationId": f"notif_{i + 1:03d}",
            "vehicleId": vid,
            "type": n_type,
            "category": cat,
            "title": title,
            "message": f"{msg} (#{i + 1})",
            "occurredAt": occurred,
            "read": not is_unread,
            "link": {"screen": screen, "referenceId": ref_id},
        })
    return items


mock_notifications = _build_mock_notifications()
mock_reports = []
_report_seq = 1


def _build_report_bytes(report):
    if report['format'] == 'csv':
        csv_text = (
            'date,vehicle_id,report_type,distance_km,energy_kwh\n'
            f"{report['from']},{report['vehicle_id']},{report['report_type']},24.1,4.2\n"
            f"{report['to']},{report['vehicle_id']},{report['report_type']},44.3,7.7\n"
        )
        return csv_text.encode('utf-8')
    pdf_body = (
        f"BT /F1 14 Tf 50 750 Td (XEV 9S {report['report_type'].upper()} Report) Tj "
        f"0 -24 Td (Vehicle: {report['vehicle_id']} | Range: {report['from']} to {report['to']}) Tj ET"
    )
    pdf = (
        "%PDF-1.4\n"
        "1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj\n"
        "2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj\n"
        "3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj\n"
        f"4 0 obj << /Length {len(pdf_body)} >> stream\n{pdf_body}\nendstream\nendobj\n"
        "5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj\n"
        "xref\n0 6\n0000000000 65535 f \n0000000009 00000 n \n0000000058 00000 n \n0000000115 00000 n \n0000000241 00000 n \n"
        "trailer << /Size 6 /Root 1 0 R >>\nstartxref\n390\n%%EOF\n"
    )
    return pdf.encode('utf-8')


def _get_vehicle_trips(vehicle_id: str):
    """Returns mock trips for vehicle_id with trp_ongoing_01 reflecting live vehicleState."""
    v_state = _get_vehicle_state(vehicle_id).get("vehicleState", "PARKED")
    is_driving = v_state == "DRIVING"
    result = []
    for trip in mock_trips:
        if trip.get("trip_id") == "trp_ongoing_01" and not is_driving:
            started_dt = datetime.fromisoformat(trip["started_at"].replace("Z", "+00:00"))
            ended_dt = started_dt + timedelta(minutes=14)
            completed_trip = dict(trip)
            completed_trip.update({
                "status": "completed",
                "ended_at": ended_dt.isoformat(),
                "end_location": {
                    "latitude": 12.9772,
                    "longitude": 77.6032,
                    "description": "Trinity Circle, Bengaluru",
                },
                "distance_km": 4.2,
                "duration_seconds": 840,
                "energy_consumed_kwh": 0.7,
                "average_speed_kmh": 18.0,
                "battery": {"start_percent": 82.0, "end_percent": 81.0},
            })
            result.append(completed_trip)
        else:
            result.append(trip)
    return result

vehicle_states = {
    "veh_mock_9s_01": {
        "vehicleId":            "veh_mock_9s_01",
        "name":                 "My XEV 9S",
        "model":                "XEV 9S AWD Performance",
        "vehicleState":         "PARKED",
        "isOnline":             True,
        "batteryPercent":       64.0,
        "speedKmh":             0.0,
        "odometerKm":           12874.3,
        "lockState":            "LOCKED",
        "preconditioningState": "INACTIVE",
        "chargingState":        "CONNECTED",
        "powerKw":              0.0,
        "targetPercent":        80,
        "sessionDurationSeconds": None,
        "currentSessionId":      None,
        "schedule": {
            "enabled": True,
            "startTime": "22:00",
            "endTime": "06:00",
            "daysOfWeek": ["MON", "TUE", "WED", "THU", "FRI"],
        },
        "location": {
            "latitude": 12.9716,
            "longitude": 77.5946,
            "description": "MG Road, Bengaluru",
        },
    },
    "veh_mock_9s_02": {
        "vehicleId":            "veh_mock_9s_02",
        "name":                 "Asha's City Cruiser",
        "model":                "XEV 9S Long Range RWD",
        "vehicleState":         "CHARGING",
        "isOnline":             True,
        "batteryPercent":       42.0,
        "speedKmh":             0.0,
        "odometerKm":           5420.8,
        "lockState":            "LOCKED",
        "preconditioningState": "ACTIVE",
        "chargingState":        "CHARGING",
        "powerKw":              48.5,
        "targetPercent":        90,
        "sessionDurationSeconds": 1800,
        "currentSessionId":      "chs_mock_003",
        "schedule": {
            "enabled": False,
            "startTime": "00:00",
            "endTime": "06:00",
            "daysOfWeek": ["SAT", "SUN"],
        },
        "location": {
            "latitude": 12.9352,
            "longitude": 77.6245,
            "description": "Koramangala 4th Block, Bengaluru",
        },
    },
}

# Global in-memory list of command records
mock_commands = []
command_counter = 7730

def _sync_to_ws_server(payload: dict):
    """Notify mock WebSocket servers (port 4012 for python, port 4011 for node) of state changes."""
    data = json.dumps(payload).encode("utf-8")
    for port in (4012, 4011):
        try:
            req = urllib.request.Request(
                f"http://127.0.0.1:{port}/control",
                data=data,
                headers={"Content-Type": "application/json"},
                method="POST"
            )
            with urllib.request.urlopen(req, timeout=0.8) as _:
                pass
        except Exception:
            pass

def _get_vehicle_state(vehicle_id: str) -> dict:
    if vehicle_id in vehicle_states:
        return vehicle_states[vehicle_id]
    return vehicle_states["veh_mock_9s_01"]

def _extract_vehicle_id(path: str) -> str:
    if '/vehicles/' in path:
        parts = path.split('/vehicles/')[1].split('/')
        if parts and parts[0]:
            return parts[0]
    return 'veh_mock_9s_01'

charging_sessions = [
    {
        "sessionId": "chs_mock_001",
        "vehicleId": "veh_mock_9s_01",
        "startedAt": "2026-11-23T08:00:00Z",
        "endedAt": "2026-11-23T09:30:00Z",
        "durationSeconds": 5400,
        "startBatteryPercent": 30.0,
        "endBatteryPercent": 80.0,
        "targetPercent": 80,
        "avgPowerKw": 11.2,
        "maxPowerKw": 11.4,
        "status": "COMPLETED",
        "interruptionReason": None
    },
    {
        "sessionId": "chs_mock_002",
        "vehicleId": "veh_mock_9s_01",
        "startedAt": "2026-11-22T14:00:00Z",
        "endedAt": "2026-11-22T14:25:00Z",
        "durationSeconds": 1500,
        "startBatteryPercent": 45.0,
        "endBatteryPercent": 55.0,
        "targetPercent": 90,
        "avgPowerKw": 9.5,
        "maxPowerKw": 11.0,
        "status": "INTERRUPTED",
        "interruptionReason": "Connector unlatched during charge"
    },
    {
        "sessionId": "chs_mock_003",
        "vehicleId": "veh_mock_9s_02",
        "startedAt": "2026-11-23T10:30:00Z",
        "endedAt": None,
        "durationSeconds": 1800,
        "startBatteryPercent": 18.0,
        "endBatteryPercent": 42.0,
        "targetPercent": 90,
        "avgPowerKw": 48.0,
        "maxPowerKw": 50.2,
        "status": "CHARGING",
        "interruptionReason": None
    },
    {
        "sessionId": "chs_mock_004",
        "vehicleId": "veh_mock_9s_02",
        "startedAt": "2026-11-21T18:00:00Z",
        "endedAt": "2026-11-21T19:15:00Z",
        "durationSeconds": 4500,
        "startBatteryPercent": 25.0,
        "endBatteryPercent": 85.0,
        "targetPercent": 85,
        "avgPowerKw": 22.4,
        "maxPowerKw": 24.0,
        "status": "COMPLETED",
        "interruptionReason": None
    }
]

DEFAULT_TOKEN = "mock_jwt_access_token_123456789"
# Map of token -> list of associated vehicles
# Default demo user token has 2 pre-associated vehicles with distinct data.
# Newly registered users start with an empty vehicle list.
user_vehicles = {
    DEFAULT_TOKEN: [
        {
            "vehicleId": "veh_mock_9s_01",
            "name": "My XEV 9S",
            "model": "XEV 9S AWD Performance",
            "identifier": "VIN9S2026MOCK01",
            "associationStatus": "ASSOCIATED",
            "connectivity": "ONLINE",
        },
        {
            "vehicleId": "veh_mock_9s_02",
            "name": "Asha's City Cruiser",
            "model": "XEV 9S Long Range RWD",
            "identifier": "VIN9S2026MOCK02",
            "associationStatus": "ASSOCIATED",
            "connectivity": "ONLINE",
        },
    ]
}
user_profiles = {
    DEFAULT_TOKEN: {
        "userId": "usr_mock_001",
        "name": "Jane Doe",
        "email": "jane@example.com",
    }
}
user_passwords = {
    "jane@example.com": "password123",
}

class MockApiHandler(BaseHTTPRequestHandler):
    def _send_cors_headers(self):
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Methods', 'GET, POST, PUT, PATCH, DELETE, OPTIONS')
        self.send_header('Access-Control-Allow-Headers', 'Authorization, Content-Type, Accept, X-Requested-With')

    def do_OPTIONS(self):
        self.send_response(204)
        self._send_cors_headers()
        self.end_headers()

    def _send_raw_json(self, status_code, body_dict):
        body = json.dumps(body_dict).encode('utf-8')
        self.send_response(status_code)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Connection', 'close')
        self._send_cors_headers()
        self.end_headers()
        self.wfile.write(body)

    def _send_json(self, status_code, data=None, error=None, meta=None):
        if meta is None:
            meta = {"requestId": "mock_req_123", "timestamp": "2026-11-17T09:00:00Z"}
        
        response = {
            "success": error is None,
            "data": data,
            "meta": meta,
            "error": error
        }
        
        body = json.dumps(response).encode('utf-8')
        self.send_response(status_code)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Connection', 'close')
        self._send_cors_headers()
        self.end_headers()
        self.wfile.write(body)

    def _get_auth_token(self):
        auth = self.headers.get('Authorization', '')
        if auth.startswith('Bearer '):
            return auth[7:].strip()
        return auth.strip()

    def _read_body_json(self):
        content_length = int(self.headers.get('Content-Length', 0))
        if content_length > 0:
            raw = self.rfile.read(content_length).decode('utf-8')
            try:
                return json.loads(raw)
            except Exception:
                return {}
        return {}

    def do_GET(self):
        path = self.path.split('?')[0]
        token = self._get_auth_token()

        if path in ('/auth/me', '/api/v1/auth/me'):
            profile = user_profiles.get(token, user_profiles.get(DEFAULT_TOKEN))
            self._send_raw_json(200, {
                "id": profile["userId"],
                "full_name": profile["name"],
                "email": profile["email"],
                "is_active": True,
                "created_at": "2026-01-01T00:00:00Z"
            })
        elif path in ('/users/me', '/api/v1/users/me'):
            profile = user_profiles.get(token, user_profiles.get(DEFAULT_TOKEN))
            self._send_json(200, data={
                "userId": profile["userId"],
                "name": profile["name"],
                "email": profile["email"],
                "createdAt": "2026-01-01T00:00:00Z"
            })
        elif path in ('/vehicles', '/api/v1/vehicles'):
            with _state_lock:
                if token and token in user_vehicles:
                    veh_list = [dict(v) for v in user_vehicles[token]]
                elif not token:
                    veh_list = [dict(v) for v in user_vehicles.get(DEFAULT_TOKEN, [])]
                else:
                    veh_list = []

                for v in veh_list:
                    s = _get_vehicle_state(v.get("vehicleId"))
                    v["connectivity"] = "ONLINE" if s["isOnline"] else "OFFLINE"
            # Format as VehicleListResponse per openapi.yaml
            formatted_vehicles = [
                {
                    "vehicle_id": v.get("vehicleId"),
                    "model": v.get("model", "XEV 9S"),
                    "association_status": "ACTIVE" if v.get("associationStatus") == "ASSOCIATED" else "ACTIVE"
                }
                for v in veh_list
            ]
            self._send_raw_json(200, {
                "vehicles": formatted_vehicles,
                "total": len(formatted_vehicles)
            })
        elif '/telemetry/latest' in path:
            vehicle_id = _extract_vehicle_id(path)
            with _state_lock:
                s = dict(_get_vehicle_state(vehicle_id))
            battery_pct = s["batteryPercent"]
            now_iso = datetime.now(timezone.utc).isoformat()
            loc = s.get("location", {"latitude": 12.9716, "longitude": 77.5946, "description": "MG Road, Bengaluru"})
            self._send_raw_json(200, {
                "vehicle_id": vehicle_id,
                "timestamp": now_iso,
                "battery_percentage": battery_pct,
                "estimated_range_km": round(battery_pct * 4.8, 1),
                "speed_kph": s.get("speedKmh", 0.0),
                "odometer_km": s.get("odometerKm", 12874.3),
                "latitude": loc["latitude"],
                "longitude": loc["longitude"],
                "is_locked": s.get("lockState") == "LOCKED",
                "cabin_preconditioning_active": s.get("preconditioningState") == "ACTIVE",
                "operating_state": s.get("vehicleState", "PARKED") if s.get("isOnline", True) else "OFFLINE",
                "charging_status": "CHARGING" if s.get("chargingState") == "CHARGING" else "DISCONNECTED",
                "charging_power_kw": s.get("powerKw", 0.0) if s.get("chargingState") == "CHARGING" else 0.0,
                "received_at": now_iso
            })
        elif '/telemetry/history' in path:
            vehicle_id = _extract_vehicle_id(path)
            with _state_lock:
                s = dict(_get_vehicle_state(vehicle_id))
            battery_pct = s["batteryPercent"]
            now_iso = datetime.now(timezone.utc).isoformat()
            loc = s.get("location", {"latitude": 12.9716, "longitude": 77.5946, "description": "MG Road, Bengaluru"})
            sample = {
                "vehicle_id": vehicle_id,
                "timestamp": now_iso,
                "battery_percentage": battery_pct,
                "estimated_range_km": round(battery_pct * 4.8, 1),
                "speed_kph": s.get("speedKmh", 0.0),
                "odometer_km": s.get("odometerKm", 12874.3),
                "latitude": loc["latitude"],
                "longitude": loc["longitude"],
                "is_locked": s.get("lockState") == "LOCKED",
                "cabin_preconditioning_active": s.get("preconditioningState") == "ACTIVE",
                "operating_state": s.get("vehicleState", "PARKED") if s.get("isOnline", True) else "OFFLINE",
                "charging_status": "CHARGING" if s.get("chargingState") == "CHARGING" else "DISCONNECTED",
                "charging_power_kw": s.get("powerKw", 0.0) if s.get("chargingState") == "CHARGING" else 0.0,
                "received_at": now_iso
            }
            self._send_raw_json(200, {
                "telemetry": [sample],
                "total": 1,
                "limit": 50,
                "offset": 0
            })
        elif '/status' in path:
            vehicle_id = _extract_vehicle_id(path)
            with _state_lock:
                s = dict(_get_vehicle_state(vehicle_id))
            battery_pct = s["batteryPercent"]
            self._send_json(200, data={
                "vehicleId": vehicle_id,
                "name": s["name"],
                "model": s["model"],
                "vehicleState": s["vehicleState"],
                "connectivity": "ONLINE" if s["isOnline"] else "OFFLINE",
                "battery": {
                    "percent": battery_pct,
                    "level": "WARNING" if battery_pct <= 20 else "NORMAL",
                },
                "range": {
                    "estimatedKm": round(battery_pct * 4.8, 1),
                },
                "odometerKm": s["odometerKm"],
                "speedKmh": s["speedKmh"],
                "lockState": s["lockState"],
                "preconditioningState": s["preconditioningState"],
                "charging": {
                    "state": s["chargingState"],
                    "powerKw": s["powerKw"],
                },
                "lastUpdatedAt": datetime.now(timezone.utc).isoformat(),
                "isStale": not s["isOnline"],
            })
        elif '/trips/' in path:
            vehicle_id = _extract_vehicle_id(path)
            trip_id = path.split('/trips/')[1].split('?')[0].strip('/')
            with _state_lock:
                trips_for_vehicle = _get_vehicle_trips(vehicle_id)
                found = next((t for t in trips_for_vehicle if t.get("trip_id") == trip_id), None)
            if found:
                self._send_json(200, data=found)
            else:
                self._send_json(404, error={"code": "NOT_FOUND", "message": f"Trip {trip_id} not found", "retryable": False})
            return
        elif path.endswith('/trips'):
            vehicle_id = _extract_vehicle_id(path)
            parsed_q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            page = max(1, int(parsed_q.get("page", ["1"])[0]))
            raw_ps = parsed_q.get("pageSize", parsed_q.get("page_size", ["20"]))[0]
            page_size = max(1, min(100, int(raw_ps)))
            status_f = parsed_q.get("status", [None])[0]
            from_f = parsed_q.get("from", [None])[0]
            to_f = parsed_q.get("to", [None])[0]

            with _state_lock:
                filtered = _get_vehicle_trips(vehicle_id)
            if status_f:
                filtered = [t for t in filtered if t["status"].lower() == status_f.lower()]
            if from_f:
                from_dt = datetime.fromisoformat(from_f.replace("Z", "+00:00"))
                filtered = [t for t in filtered if datetime.fromisoformat(t["started_at"].replace("Z", "+00:00")) >= from_dt]
            if to_f:
                to_dt = datetime.fromisoformat(to_f.replace("Z", "+00:00"))
                filtered = [t for t in filtered if datetime.fromisoformat(t["started_at"].replace("Z", "+00:00")) <= to_dt]

            total_items = len(filtered)
            total_pages = max(1, (total_items + page_size - 1) // page_size)
            offset = (page - 1) * page_size
            page_items = [
                {k: v for k, v in t.items() if k not in ("average_speed_kmh", "battery", "route")}
                for t in filtered[offset:offset + page_size]
            ]
            self._send_json(200, data={
                "trips": page_items,
                "pagination": {
                    "page": page,
                    "page_size": page_size,
                    "total_items": total_items,
                    "total_pages": total_pages,
                },
            })
            return
        elif '/charging/sessions/' in path:
            session_id = path.split('/charging/sessions/')[1].split('?')[0]
            with _state_lock:
                for sess in charging_sessions:
                    if sess["sessionId"] == session_id:
                        self._send_json(200, data=sess)
                        return
            self._send_json(404, error={"code": "NOT_FOUND", "message": "Session not found", "retryable": False})
            return
        elif '/charging/sessions' in path:
            vehicle_id = _extract_vehicle_id(path)
            with _state_lock:
                items = [sess for sess in charging_sessions if sess.get("vehicleId") == vehicle_id]
                if not items and vehicle_id == "veh_mock_9s_01":
                    items = list(charging_sessions)
            self._send_json(200, data={
                "items": items,
                "page": 1,
                "pageSize": 20,
                "total": len(items),
                "totalPages": 1
            })
            return
        elif '/charging' in path:
            vehicle_id = _extract_vehicle_id(path)
            with _state_lock:
                s = dict(_get_vehicle_state(vehicle_id))
            self._send_json(200, data={
                "state": s["chargingState"],
                "batteryPercent": s["batteryPercent"],
                "targetPercent": s.get("targetPercent", 80),
                "powerKw": s["powerKw"],
                "sessionDurationSeconds": s.get("sessionDurationSeconds"),
                "schedule": s.get("schedule"),
                "currentSessionId": s.get("currentSessionId")
            })
            return
        elif '/location' in path:
            vehicle_id = _extract_vehicle_id(path)
            with _state_lock:
                s = dict(_get_vehicle_state(vehicle_id))
            is_online = s.get("isOnline", True)
            loc = s.get("location", {"latitude": 12.9716, "longitude": 77.5946, "description": "MG Road, Bengaluru"})
            self._send_json(200, data={
                "vehicleId": vehicle_id,
                "latitude": loc["latitude"],
                "longitude": loc["longitude"],
                "description": loc["description"],
                "vehicleState": s.get("vehicleState", "PARKED") if is_online else "OFFLINE",
                "reportedAt": datetime.now(timezone.utc).isoformat(),
                "isCurrent": is_online,
            })
        elif '/commands' in path:
            vehicle_id = _extract_vehicle_id(path)
            parts = [p for p in path.split('/') if p]
            # Check if specific commandId was requested: /vehicles/{id}/commands/{commandId}
            if len(parts) >= 4 and parts[0] == 'vehicles' and parts[2] == 'commands':
                cmd_id = parts[3]
                with _state_lock:
                    found = next((c for c in mock_commands if c.get('commandId') == cmd_id), None)
                if found:
                    self._send_json(200, data=found)
                else:
                    self._send_json(404, error={
                        "code": "NOT_FOUND",
                        "message": f"Command {cmd_id} not found",
                        "details": None,
                        "retryable": False
                    })
                return

            with _state_lock:
                cmds = [dict(c) for c in mock_commands if c.get('vehicleId') == vehicle_id]
                cmds.sort(key=lambda x: x.get('requestedAt', ''), reverse=True)
            self._send_json(200, data=cmds, meta={
                "pagination": {
                    "total": len(cmds),
                    "page": 1,
                    "pageSize": 20,
                    "hasMore": False,
                }
            })
            return
        elif '/analytics/summary' in path:
            qs = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            period_type = (qs.get('period', ['week'])[0] or 'week').lower()
            from_param = qs.get('from', [None])[0]
            to_param = qs.get('to', [None])[0]
            now = datetime.now(timezone.utc)
            today_str = now.strftime('%Y-%m-%d')

            if period_type == 'custom' and from_param and to_param and to_param < from_param:
                self._send_raw_json(422, {"detail": "'to' date must be on or after 'from' date"})
                return

            if period_type == 'day':
                summary_payload = {
                    "period": {"type": "day", "from": today_str, "to": today_str},
                    "summary": {
                        "total_distance_km": 34.6,
                        "trip_count": 3,
                        "total_driving_time_seconds": 3120,
                        "average_speed_kmh": 39.9,
                        "total_energy_kwh": 6.1,
                        "efficiency_kwh_per_100km": 17.6,
                    },
                    "trend": {
                        "granularity": "hour",
                        "points": [
                            {"date": f"{today_str}T08:00:00Z", "energy_kwh": 2.1, "distance_km": 12.0, "trip_ids": ["trp_0101"]},
                            {"date": f"{today_str}T10:00:00Z", "energy_kwh": None, "distance_km": None, "trip_ids": []},
                            {"date": f"{today_str}T13:00:00Z", "energy_kwh": 1.6, "distance_km": 9.2, "trip_ids": ["trp_0102"]},
                            {"date": f"{today_str}T18:00:00Z", "energy_kwh": 2.4, "distance_km": 13.4, "trip_ids": ["trp_0103"]},
                        ],
                    },
                }
            elif period_type == 'month':
                start = now - timedelta(days=29)
                w1 = start.strftime('%Y-%m-%d')
                w2 = (start + timedelta(days=7)).strftime('%Y-%m-%d')
                w3 = (start + timedelta(days=14)).strftime('%Y-%m-%d')
                w4 = (start + timedelta(days=21)).strftime('%Y-%m-%d')
                summary_payload = {
                    "period": {"type": "month", "from": w1, "to": today_str},
                    "summary": {
                        "total_distance_km": 412.8,
                        "trip_count": 24,
                        "total_driving_time_seconds": 37440,
                        "average_speed_kmh": 39.7,
                        "total_energy_kwh": 73.4,
                        "efficiency_kwh_per_100km": 17.8,
                    },
                    "trend": {
                        "granularity": "week",
                        "points": [
                            {"date": w1, "energy_kwh": 18.2, "distance_km": 102.0, "trip_ids": []},
                            {"date": w2, "energy_kwh": 16.5, "distance_km": 94.5, "trip_ids": []},
                            {"date": w3, "energy_kwh": 21.1, "distance_km": 118.3, "trip_ids": []},
                            {"date": w4, "energy_kwh": 17.6, "distance_km": 98.0, "trip_ids": []},
                        ],
                    },
                }
            elif period_type == 'custom':
                from_d = from_param or (now - timedelta(days=6)).strftime('%Y-%m-%d')
                to_d = to_param or today_str
                if from_d <= '2020-12-31':
                    summary_payload = {
                        "period": {"type": "custom", "from": from_d, "to": to_d},
                        "summary": {
                            "total_distance_km": 0.0,
                            "trip_count": 0,
                            "total_driving_time_seconds": 0,
                            "average_speed_kmh": None,
                            "total_energy_kwh": None,
                            "efficiency_kwh_per_100km": None,
                        },
                        "trend": {"granularity": "day", "points": []},
                    }
                else:
                    summary_payload = {
                        "period": {"type": "custom", "from": from_d, "to": to_d},
                        "summary": {
                            "total_distance_km": 68.4,
                            "trip_count": 5,
                            "total_driving_time_seconds": 6120,
                            "average_speed_kmh": 40.2,
                            "total_energy_kwh": 11.9,
                            "efficiency_kwh_per_100km": 17.4,
                        },
                        "trend": {
                            "granularity": "day",
                            "points": [
                                {"date": from_d, "energy_kwh": 4.2, "distance_km": 24.1, "trip_ids": ["trp_0101"]},
                                {"date": to_d, "energy_kwh": 7.7, "distance_km": 44.3, "trip_ids": ["trp_0102", "trp_0103"]},
                            ],
                        },
                    }
            else:  # default: week
                days = [(now - timedelta(days=6 - i)).strftime('%Y-%m-%d') for i in range(7)]
                summary_payload = {
                    "period": {"type": "week", "from": days[0], "to": days[6]},
                    "summary": {
                        "total_distance_km": 146.2,
                        "trip_count": 9,
                        "total_driving_time_seconds": 13680,
                        "average_speed_kmh": 38.5,
                        "total_energy_kwh": 26.8,
                        "efficiency_kwh_per_100km": 18.3,
                    },
                    "trend": {
                        "granularity": "day",
                        "points": [
                            {"date": days[0], "energy_kwh": 3.8, "distance_km": 21.0, "trip_ids": ["trp_0101"]},
                            {"date": days[1], "energy_kwh": 5.4, "distance_km": 29.8, "trip_ids": ["trp_0102", "trp_0103"]},
                            {"date": days[2], "energy_kwh": None, "distance_km": None, "trip_ids": []},
                            {"date": days[3], "energy_kwh": 4.1, "distance_km": 22.5, "trip_ids": ["trp_0104"]},
                            {"date": days[4], "energy_kwh": 6.2, "distance_km": 34.0, "trip_ids": ["trp_0105", "trp_0106"]},
                            {"date": days[5], "energy_kwh": 3.1, "distance_km": 16.9, "trip_ids": ["trp_0107"]},
                            {"date": days[6], "energy_kwh": 4.2, "distance_km": 22.0, "trip_ids": ["trp_0108", "trp_0109"]},
                        ],
                    },
                }

            self._send_raw_json(200, summary_payload)
            return
        elif path.startswith('/reports/') and path.endswith('/download'):
            report_id = path.split('/reports/')[-1].split('/download')[0].strip('/')
            with _state_lock:
                report = next((dict(r) for r in mock_reports if r['report_id'] == report_id), None)
            if not report:
                self._send_json(404, error={"code": "NOT_FOUND", "message": f"Report {report_id} not found.", "retryable": False})
                return
            if report['status'] != 'completed':
                self._send_json(409, error={"code": "REPORT_NOT_READY", "message": "Report is not ready yet.", "retryable": True})
                return
            content = _build_report_bytes(report)
            filename = f"xev9s_{report['report_type']}_{report['from']}_{report['to']}.{report['format']}"
            ctype = 'text/csv; charset=utf-8' if report['format'] == 'csv' else 'application/pdf'
            self.send_response(200)
            self.send_header('Content-Type', ctype)
            self.send_header('Content-Disposition', f'attachment; filename="{filename}"')
            self.send_header('Access-Control-Expose-Headers', 'Content-Disposition')
            self.send_header('Content-Length', str(len(content)))
            self.send_header('Connection', 'close')
            self._send_cors_headers()
            self.end_headers()
            self.wfile.write(content)
            return
        elif path.startswith('/reports/') or path.startswith('/api/v1/reports/'):
            report_id = path.split('/reports/')[-1].strip('/')
            with _state_lock:
                report = next((dict(r) for r in mock_reports if r['report_id'] == report_id), None)
            if not report:
                self._send_json(404, error={"code": "NOT_FOUND", "message": f"Report {report_id} not found.", "retryable": False})
                return
            self._send_raw_json(200, report)
            return
        elif path in ('/reports', '/api/v1/reports'):
            qs = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            page = max(1, int(qs.get('page', ['1'])[0]))
            page_size = max(1, min(100, int(qs.get('page_size', qs.get('pageSize', ['20']))[0])))
            vid = qs.get('vehicle_id', qs.get('vehicleId', [None]))[0]
            status_f = qs.get('status', [None])[0]
            with _state_lock:
                filtered = [dict(r) for r in mock_reports]
            if vid:
                filtered = [r for r in filtered if r['vehicle_id'] == vid]
            if status_f:
                filtered = [r for r in filtered if r['status'] == status_f.lower()]
            total_items = len(filtered)
            total_pages = max(1, (total_items + page_size - 1) // page_size)
            offset = (page - 1) * page_size
            self._send_raw_json(200, {
                "reports": filtered[offset:offset + page_size],
                "pagination": {
                    "page": page,
                    "page_size": page_size,
                    "total_items": total_items,
                    "total_pages": total_pages,
                },
            })
            return
        elif path in ('/notifications/unread-count', '/api/v1/notifications/unread-count'):
            qs = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            vid = qs.get('vehicle_id', qs.get('vehicleId', [None]))[0]
            with _state_lock:
                count = sum(1 for n in mock_notifications if not n['read'] and (not vid or n['vehicleId'] == vid))
            self._send_raw_json(200, {"unreadCount": count})
            return
        elif path.startswith('/notifications/') or path.startswith('/api/v1/notifications/'):
            notif_id = path.split('/notifications/')[-1].strip('/')
            with _state_lock:
                found = next((dict(n) for n in mock_notifications if n['notificationId'] == notif_id), None)
            if not found:
                self._send_raw_json(404, {"error": {"code": "NOT_FOUND", "message": f"Notification {notif_id} not found"}})
                return
            self._send_raw_json(200, found)
            return
        elif path in ('/notifications', '/api/v1/notifications'):
            qs = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            page = max(1, int(qs.get('page', ['1'])[0]))
            page_size = max(1, min(100, int(qs.get('page_size', qs.get('pageSize', ['20']))[0])))
            vid = qs.get('vehicle_id', qs.get('vehicleId', [None]))[0]
            category = qs.get('category', [None])[0]
            read_param = qs.get('is_read', qs.get('read', [None]))[0]
            with _state_lock:
                filtered = [dict(n) for n in mock_notifications]
            if vid:
                filtered = [n for n in filtered if n['vehicleId'] == vid]
            if category:
                filtered = [n for n in filtered if n['category'] == category.upper()]
            if read_param is not None:
                want_read = read_param.lower() == 'true'
                filtered = [n for n in filtered if n['read'] is want_read]
            filtered.sort(key=lambda n: n['occurredAt'], reverse=True)
            total_items = len(filtered)
            total_pages = max(1, (total_items + page_size - 1) // page_size)
            offset = (page - 1) * page_size
            self._send_raw_json(200, {
                "notifications": filtered[offset:offset + page_size],
                "pagination": {
                    "page": page,
                    "pageSize": page_size,
                    "totalItems": total_items,
                    "totalPages": total_pages,
                },
            })
            return
        elif path in ('/control/state', '/api/v1/control/state'):
            # Read-only view of current mock state
            with _state_lock:
                self._send_json(200, data=dict(vehicle_states))
        else:
            self._send_json(200, data={})

    def do_POST(self):
        path = self.path.split('?')[0]
        body = self._read_body_json()

        # ── Control endpoint: update live mock state ──────────────────────────
        if path in ('/control', '/api/v1/control'):
            vid = body.get('vehicleId', 'veh_mock_9s_01')
            with _state_lock:
                target_state = _get_vehicle_state(vid)
                if 'battery' in body:
                    target_state['batteryPercent'] = float(body['battery'])
                if 'vehicleState' in body:
                    target_state['vehicleState'] = body['vehicleState']
                    if target_state['vehicleState'] == 'PARKED':
                        target_state['speedKmh'] = 0.0
                    elif target_state['vehicleState'] == 'DRIVING':
                        if target_state.get('speedKmh', 0.0) == 0.0:
                            target_state['speedKmh'] = 42.0
                        if 'chargingState' not in body:
                            target_state['chargingState'] = 'NOT_CONNECTED'
                            target_state['powerKw'] = None
                            target_state['sessionDurationSeconds'] = None
                            target_state['currentSessionId'] = None
                if 'speedKmh' in body:
                    target_state['speedKmh'] = float(body['speedKmh'])
                    if 'vehicleState' not in body:
                        target_state['vehicleState'] = 'DRIVING' if target_state['speedKmh'] > 0 else 'PARKED'
                    if target_state['speedKmh'] > 0 and 'chargingState' not in body:
                        target_state['chargingState'] = 'NOT_CONNECTED'
                        target_state['powerKw'] = None
                        target_state['sessionDurationSeconds'] = None
                        target_state['currentSessionId'] = None
                if 'isOnline' in body:
                    target_state['isOnline'] = bool(body['isOnline'])
                if 'lockState' in body:
                    target_state['lockState'] = body['lockState']
                if 'preconditioningState' in body:
                    target_state['preconditioningState'] = body['preconditioningState']
                if 'chargingState' in body:
                    target_state['chargingState'] = body['chargingState']
                if 'powerKw' in body:
                    target_state['powerKw'] = body['powerKw']
                if 'odometerKm' in body:
                    target_state['odometerKm'] = float(body['odometerKm'])
                if isinstance(body.get('notification'), dict):
                    mock_notifications.insert(0, dict(body['notification']))
                if isinstance(body.get('trip'), dict):
                    mock_trips.insert(0, dict(body['trip']))
                current = dict(target_state)
            print(f"[MockServer] /control → state updated: {current}")
            sys.stdout.flush()
            _sync_to_ws_server(dict(body))
            self._send_json(200, data={"message": "State updated", "state": current})
        elif path in ('/reports', '/api/v1/reports'):
            global _report_seq
            vid = body.get('vehicle_id') or body.get('vehicleId')
            report_type = str(body.get('report_type') or body.get('reportType') or 'trip').lower()
            fmt = str(body.get('format') or 'pdf').lower()
            from_d = str(body.get('from') or '')
            to_d = str(body.get('to') or '')
            if not vid or not from_d or not to_d or to_d < from_d:
                self._send_json(400, error={"code": "VALIDATION_ERROR", "message": "Invalid report request parameters.", "retryable": False})
                return
            with _state_lock:
                report_id = f"rpt_{_report_seq:04d}"
                _report_seq += 1
                report = {
                    "report_id": report_id,
                    "vehicle_id": vid,
                    "report_type": report_type,
                    "format": fmt,
                    "from": from_d,
                    "to": to_d,
                    "status": "requested",
                    "requested_at": datetime.now(timezone.utc).isoformat(),
                    "completed_at": None,
                    "failure_reason": None,
                    "download_url": None,
                }
                mock_reports.insert(0, report)

            should_fail = (report_type == 'energy' and fmt == 'csv' and from_d < '2020-01-01')

            def _advance_report(rid=report_id, fail=should_fail):
                time.sleep(3)
                with _state_lock:
                    r = next((x for x in mock_reports if x['report_id'] == rid), None)
                    if r:
                        r['status'] = 'processing'
                time.sleep(5)
                with _state_lock:
                    r = next((x for x in mock_reports if x['report_id'] == rid), None)
                    if r:
                        r['completed_at'] = datetime.now(timezone.utc).isoformat()
                        if fail:
                            r['status'] = 'failed'
                            r['failure_reason'] = 'No data available for the requested range'
                        else:
                            r['status'] = 'completed'
                            r['download_url'] = f'/reports/{rid}/download'

            threading.Thread(target=_advance_report, daemon=True).start()
            self._send_raw_json(202, dict(report))
            return
        elif path in ('/notifications/delete', '/api/v1/notifications/delete'):
            ids = body.get('notificationIds') or body.get('notification_ids') or []
            if not isinstance(ids, list):
                self._send_raw_json(400, {"error": {"code": "VALIDATION_ERROR", "message": "notificationIds must be a list"}})
                return
            id_set = set(str(i) for i in ids)
            with _state_lock:
                before = len(mock_notifications)
                mock_notifications[:] = [n for n in mock_notifications if n['notificationId'] not in id_set]
                deleted_count = before - len(mock_notifications)
            self._send_raw_json(200, {"deletedCount": deleted_count})
            return
        elif path in ('/notifications/read-all', '/api/v1/notifications/read-all'):
            vid = body.get('vehicleId') if isinstance(body, dict) else None
            updated_count = 0
            with _state_lock:
                for n in mock_notifications:
                    if not n['read'] and (not vid or n['vehicleId'] == vid):
                        n['read'] = True
                        updated_count += 1
            self._send_raw_json(200, {"updatedCount": updated_count})
            return
            return
        # ─────────────────────────────────────────────────────────────────────

        token = self._get_auth_token()

        if path in ('/auth/register', '/api/v1/auth/register'):
            name = body.get('full_name') or body.get('name', 'Jane Doe')
            email = body.get('email', 'jane@example.com')
            password = body.get('password', '')
            user_id = f"usr_{abs(hash(email)) % 1000000:06d}"
            user_token = f"mock_jwt_token_{abs(hash(email)) % 1000000:06d}"

            with _state_lock:
                user_profiles[user_token] = {
                    "userId": user_id,
                    "name": name,
                    "email": email,
                }
                user_passwords[email] = password
                user_vehicles[user_token] = []

            # If full_name is present, it's following openapi.yaml UserCreate schema
            if 'full_name' in body:
                self._send_raw_json(201, {
                    "id": user_id,
                    "full_name": name,
                    "email": email,
                    "is_active": True,
                    "created_at": "2026-01-01T00:00:00Z"
                })
            else:
                self._send_json(201, data={
                    "accessToken": user_token,
                    "refreshToken": f"mock_refresh_{user_token}",
                    "tokenType": "Bearer",
                    "expiresIn": 900,
                    "user": {
                        "userId": user_id,
                        "name": name,
                        "email": email
                    }
                })
        elif path in ('/auth/login', '/api/v1/auth/login'):
            identifier = (body.get('email') or body.get('identifier', '')).strip()
            password = body.get('password', '')

            # Validate credentials
            with _state_lock:
                expected_password = user_passwords.get(identifier)

            # If user does not exist or password does not match -> 401 INVALID_CREDENTIALS
            if expected_password is None or expected_password != password:
                if 'email' in body:
                    self._send_raw_json(401, {"detail": "Incorrect email or password."})
                else:
                    self._send_json(401, error={
                        "code": "INVALID_CREDENTIALS",
                        "message": "Incorrect email or password.",
                        "details": None,
                        "retryable": True
                    })
                return

            # Find matching token or generate one
            matched_token = None
            for tok, prof in user_profiles.items():
                if prof.get("email") == identifier:
                    matched_token = tok
                    break
            if not matched_token:
                matched_token = DEFAULT_TOKEN

            profile = user_profiles.get(matched_token, user_profiles[DEFAULT_TOKEN])
            if 'email' in body:
                self._send_raw_json(200, {
                    "access_token": matched_token,
                    "refresh_token": f"mock_refresh_{matched_token}",
                    "token_type": "bearer",
                    "expires_in": 900
                })
            else:
                self._send_json(200, data={
                    "accessToken": matched_token,
                    "refreshToken": f"mock_refresh_{matched_token}",
                    "tokenType": "Bearer",
                    "expiresIn": 900,
                    "user": {
                        "userId": profile["userId"],
                        "name": profile["name"],
                        "email": profile["email"]
                    }
                })
        elif path in ('/auth/refresh', '/api/v1/auth/refresh'):
            if 'refresh_token' in body:
                self._send_raw_json(200, {
                    "access_token": "mock_refreshed_access_token_987654321",
                    "refresh_token": "mock_jwt_refresh_token_123456789",
                    "token_type": "bearer",
                    "expires_in": 900
                })
            else:
                self._send_json(200, data={
                    "accessToken": "mock_refreshed_access_token_987654321",
                    "refreshToken": "mock_jwt_refresh_token_123456789",
                    "tokenType": "Bearer",
                    "expiresIn": 900,
                    "user": {
                        "userId": "usr_mock_001",
                        "name": "Jane Doe",
                        "email": "jane@example.com"
                    }
                })
        elif path in ('/auth/logout', '/api/v1/auth/logout'):
            if 'refresh_token' in body:
                self._send_raw_json(200, {"message": "Successfully logged out"})
            else:
                self._send_json(200, data={"message": "Logged out successfully"})
        elif '/commands' in path:
            vehicle_id = _extract_vehicle_id(path)
            global command_counter
            command_type = body.get('commandType', 'LOCK')
            now_iso = datetime.now(timezone.utc).isoformat()
            with _state_lock:
                command_counter += 1
                cmd_id = f"cmd_{command_counter}"
                cmd_record = {
                    "commandId": cmd_id,
                    "vehicleId": vehicle_id,
                    "commandType": command_type,
                    "status": "SUBMITTED",
                    "requestedAt": now_iso,
                    "completedAt": None,
                    "failureReason": None,
                    "resultingState": None,
                }
                mock_commands.insert(0, cmd_record)

            # Notify WebSocket server of new command
            _sync_to_ws_server({
                "vehicleId": vehicle_id,
                "command": dict(cmd_record),
            })

            def _progress_command(cid, vid, ctype):
                time.sleep(0.8)
                with _state_lock:
                    rec = next((c for c in mock_commands if c.get("commandId") == cid), None)
                    if rec:
                        rec["status"] = "ACCEPTED"
                time.sleep(0.8)
                with _state_lock:
                    rec = next((c for c in mock_commands if c.get("commandId") == cid), None)
                    if rec:
                        rec["status"] = "EXECUTING"
                time.sleep(1.0)
                with _state_lock:
                    vs = _get_vehicle_state(vid)
                    if ctype == "LOCK":
                        vs["lockState"] = "LOCKED"
                    elif ctype == "UNLOCK":
                        vs["lockState"] = "UNLOCKED"
                    elif ctype == "START_PRECONDITIONING":
                        vs["preconditioningState"] = "ACTIVE"
                    elif ctype == "STOP_PRECONDITIONING":
                        vs["preconditioningState"] = "INACTIVE"
                    resulting = {
                        "lockState": vs["lockState"],
                        "preconditioningState": vs["preconditioningState"],
                    }
                    rec = next((c for c in mock_commands if c.get("commandId") == cid), None)
                    if rec:
                        rec["status"] = "SUCCEEDED"
                        rec["completedAt"] = datetime.now(timezone.utc).isoformat()
                        rec["resultingState"] = resulting
                _sync_to_ws_server({
                    "vehicleId": vid,
                    "lockState": resulting["lockState"],
                    "preconditioningState": resulting["preconditioningState"],
                })

            threading.Thread(
                target=_progress_command,
                args=(cmd_id, vehicle_id, command_type),
                daemon=True,
            ).start()

            # Return 202 with status SUBMITTED per openapi.yaml
            self._send_json(202, data=dict(cmd_record))
            return
        elif path in ('/vehicles/associate', '/api/v1/vehicles/associate'):
            target_token = token if token and token in user_vehicles else DEFAULT_TOKEN
            veh_id = body.get('vehicle_id') or body.get('vehicleIdentifier') or f"veh_mock_{int(datetime.now().timestamp())}"
            with _state_lock:
                if target_token not in user_vehicles:
                    user_vehicles[target_token] = []

                new_veh = {
                    "vehicleId": veh_id,
                    "name": "XEV 9S",
                    "model": "XEV 9S",
                    "identifier": veh_id,
                    "associationStatus": "ASSOCIATED",
                    "connectivity": "ONLINE"
                }
                user_vehicles[target_token].append(new_veh)
            self._send_raw_json(200, {
                "vehicle_id": veh_id,
                "association_status": "ACTIVE",
                "message": "Vehicle associated successfully"
            })
        elif path in ('/vehicles', '/api/v1/vehicles'):
            target_token = token if token and token in user_vehicles else DEFAULT_TOKEN
            with _state_lock:
                if target_token not in user_vehicles:
                    user_vehicles[target_token] = []

                new_veh = {
                    "vehicleId": f"veh_mock_{int(datetime.now().timestamp())}",
                    "name": body.get("name") or "My XEV 9S",
                    "model": "XEV 9S",
                    "identifier": body.get("vehicleIdentifier", "VIN9S2026MOCK01"),
                    "associationStatus": "ASSOCIATED",
                    "connectivity": "ONLINE" if state["isOnline"] else "OFFLINE"
                }
                user_vehicles[target_token].append(new_veh)
                current_list = [dict(v) for v in user_vehicles[target_token]]

            self._send_json(201, data=current_list)
        else:
            self._send_json(200, data={})

    def do_PUT(self):
        path = self.path.split('?')[0]
        body = self._read_body_json()
        vehicle_id = _extract_vehicle_id(path)
        if '/charging/target' in path:
            target = body.get('targetPercent')
            with _state_lock:
                s = _get_vehicle_state(vehicle_id)
                s['targetPercent'] = target
                snap = dict(s)
            _sync_to_ws_server({"vehicleId": vehicle_id, "targetPercent": target})
            self._send_json(200, data={
                "state": snap["chargingState"],
                "batteryPercent": snap["batteryPercent"],
                "targetPercent": snap.get("targetPercent", 80),
                "powerKw": snap["powerKw"],
                "sessionDurationSeconds": snap.get("sessionDurationSeconds"),
                "schedule": snap.get("schedule"),
                "currentSessionId": snap.get("currentSessionId")
            })
        elif '/charging/schedule' in path:
            with _state_lock:
                s = _get_vehicle_state(vehicle_id)
                s['schedule'] = {
                    "enabled": body.get("enabled", True),
                    "startTime": body.get("startTime", "22:00"),
                    "endTime": body.get("endTime", "06:00"),
                    "daysOfWeek": body.get("daysOfWeek", ["MON", "TUE", "WED", "THU", "FRI"])
                }
                snap = dict(s)
            _sync_to_ws_server({"vehicleId": vehicle_id, "schedule": snap['schedule']})
            self._send_json(200, data={
                "state": snap["chargingState"],
                "batteryPercent": snap["batteryPercent"],
                "targetPercent": snap.get("targetPercent", 80),
                "powerKw": snap["powerKw"],
                "sessionDurationSeconds": snap.get("sessionDurationSeconds"),
                "schedule": snap.get("schedule"),
                "currentSessionId": snap.get("currentSessionId")
            })
        else:
            self._send_json(200, data={})

    def do_PATCH(self):
        path = self.path.split('?')[0]
        body = self._read_body_json()
        if path.startswith('/vehicles/') or path.startswith('/api/v1/vehicles/'):
            vid = path.split('/vehicles/')[-1].strip('/')
            new_name = body.get('name') if isinstance(body, dict) else None
            if not isinstance(new_name, str) or not new_name.strip():
                self._send_raw_json(400, {"error": {"code": "VALIDATION_ERROR", "message": "Field 'name' must be a non-empty string"}})
                return
            updated_vehicle = None
            with _state_lock:
                for veh_list in user_vehicles.values():
                    for v in veh_list:
                        if v.get('vehicleId') == vid:
                            v['name'] = new_name.strip()
                            updated_vehicle = dict(v)
            if updated_vehicle is None:
                self._send_raw_json(404, {"error": {"code": "NOT_FOUND", "message": f"Vehicle {vid} not found"}})
                return
            self._send_raw_json(200, updated_vehicle)
            return
        if path.startswith('/notifications/') or path.startswith('/api/v1/notifications/'):
            notif_id = path.split('/notifications/')[-1].strip('/')
            if not isinstance(body, dict) or not isinstance(body.get('read'), bool):
                self._send_raw_json(400, {"error": {"code": "VALIDATION_ERROR", "message": "Field 'read' must be a boolean"}})
                return
            with _state_lock:
                found = next((n for n in mock_notifications if n['notificationId'] == notif_id), None)
                if found is None:
                    self._send_raw_json(404, {"error": {"code": "NOT_FOUND", "message": f"Notification {notif_id} not found"}})
                    return
                found['read'] = body['read']
                snapshot = dict(found)
            self._send_raw_json(200, snapshot)
            return
        self._send_json(404, error={"code": "NOT_FOUND", "message": "Endpoint not found"})

    def do_DELETE(self):
        path = self.path.split('?')[0]
        if path.startswith('/vehicles/') or path.startswith('/api/v1/vehicles/'):
            vid = urllib.parse.unquote(path.split('/vehicles/')[-1].strip('/'))
            removed = 0
            with _state_lock:
                for token_key, veh_list in user_vehicles.items():
                    before = len(veh_list)
                    user_vehicles[token_key] = [v for v in veh_list if v.get('vehicleId') != vid]
                    removed += before - len(user_vehicles[token_key])
            if removed == 0:
                self._send_raw_json(404, {"error": {"code": "NOT_FOUND", "message": f"Vehicle {vid} not found"}})
                return
            self._send_raw_json(200, {"deleted": True})
            return
        if path.startswith('/notifications/') or path.startswith('/api/v1/notifications/'):
            notif_id = urllib.parse.unquote(path.split('/notifications/')[-1].strip('/'))
            with _state_lock:
                before = len(mock_notifications)
                mock_notifications[:] = [n for n in mock_notifications if n['notificationId'] != notif_id]
                removed = before - len(mock_notifications)
            if removed == 0:
                self._send_raw_json(404, {"error": {"code": "NOT_FOUND", "message": f"Notification {notif_id} not found"}})
                return
            self._send_raw_json(200, {"deleted": True})
            return
        vehicle_id = _extract_vehicle_id(path)
        if '/charging/schedule' in path:
            with _state_lock:
                s = _get_vehicle_state(vehicle_id)
                s['schedule'] = None
                snap = dict(s)
            _sync_to_ws_server({"vehicleId": vehicle_id, "schedule": None})
            self._send_json(200, data={
                "state": snap["chargingState"],
                "batteryPercent": snap["batteryPercent"],
                "targetPercent": snap.get("targetPercent", 80),
                "powerKw": snap["powerKw"],
                "sessionDurationSeconds": snap.get("sessionDurationSeconds"),
                "schedule": None,
                "currentSessionId": snap.get("currentSessionId")
            })
        else:
            self._send_json(200, data={})

    def log_message(self, format, *args):
        sys.stdout.write(f"[MockServer] {self.address_string()} - {format % args}\n")
        sys.stdout.flush()

if __name__ == '__main__':
    def _bg_ticker():
        while True:
            time.sleep(3)
            with _state_lock:
                for vid, v_state in vehicle_states.items():
                    if not v_state.get("isOnline", True):
                        continue
                    if v_state.get("vehicleState") == "DRIVING":
                        new_battery = round(v_state["batteryPercent"] - 0.1, 1)
                        if new_battery <= 0.0:
                            v_state["batteryPercent"] = 0.0
                            v_state["speedKmh"] = 0.0
                            v_state["vehicleState"] = "OFFLINE"
                            v_state["isOnline"] = False
                        else:
                            v_state["batteryPercent"] = new_battery
                    elif v_state.get("chargingState") == "CHARGING" or v_state.get("vehicleState") == "CHARGING":
                        target = float(v_state.get("targetPercent") or 80)
                        current_bat = float(v_state.get("batteryPercent", 50.0))
                        if current_bat < target:
                            v_state["batteryPercent"] = round(min(target, current_bat + 0.2), 1)
                            if v_state.get("sessionDurationSeconds") is not None:
                                v_state["sessionDurationSeconds"] += 3
                            else:
                                v_state["sessionDurationSeconds"] = 3
                        elif current_bat >= target:
                            v_state["chargingState"] = "COMPLETED"
                            if v_state.get("vehicleState") == "CHARGING":
                                v_state["vehicleState"] = "PARKED"
                            v_state["powerKw"] = 0.0

    ticker_thread = threading.Thread(target=_bg_ticker, daemon=True)
    ticker_thread.start()

    server = ThreadingHTTPServer(('0.0.0.0', PORT), MockApiHandler)
    print(f"XEV 9S Mock Server running on http://127.0.0.1:{PORT} (and 0.0.0.0:{PORT})")
    print("Press Ctrl+C to stop.")
    sys.stdout.flush()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopping Mock Server...")
        server.server_close()
