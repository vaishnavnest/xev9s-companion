# XEV 9S SLI / SLO Measurement Report

- **Timestamp (UTC):** `2026-12-09T04:28:20Z`
- **Observation Duration:** `60s`
- **Workload:** `87` API reads, `3` remote commands (`2` succeeded), `2` reports (`2` completed)

| SLI | Measured | Target | Status |
|:---|---:|---:|:---:|
| `api_availability_percent` | `100.0` | `>= 99.0%` | PASS |
| `api_read_p95_ms` | `56.0` | `< 500 ms` | PASS |
| `telemetry_propagation_p95_s` | `0.0469` | `< 3.0 s` | PASS |
| `command_completion_p95_s` | `0.0095` | `< 3.0 s` | PASS |
| `report_completion_rate_percent` | `100.0` | `100%` | PASS |
