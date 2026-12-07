# XEV 9S Post-Deployment Verification Report — `SUCCESS`

| Property | Value |
|:---|:---|
| **Release Version** | `v1.0.0` |
| **Target Environment** | `kind-local` (`namespace: xev9s`) |
| **Deployment Outcome** | **SUCCESS** |
| **Timestamp (UTC)** | `2026-12-07T17:08:03Z` |
| **Deployment Duration** | `31.1s` (E2E: `23.2s`) |
| **Total Pod Restarts** | `0` |
| **Failed Checks** | `0` |
| **Recovery / Rollback Action** | None |

## 1. Deployment Versions & Image Digests

| Workload Pod | Phase | Ready | Restarts | Image | Image Digest |
|:---|:---|:---:|---:|:---|:---|
| `backend-7bb4d49d8d-4hmzw` | `Running` | PASS | 0 | `docker.io/library/xev9s-backend:1.0.0` | `docker.io/library/import-2026-12-07@sha256:3b63fa66fff48df9faf15d8604009bd4653706e706ae0a4ea06957e4100c1444` |
| `frontend-798989ff8c-24jj6` | `Running` | PASS | 0 | `docker.io/library/xev9s-flutter-web:latest` | `sha256:2e64b2980276f3d4b68f104b48d0abe94e6142e0d79f58b76448991a4797da8d` |
| `mongodb-0` | `Running` | PASS | 0 | `docker.io/library/mongo:7.0` | `docker.io/library/mongo@sha256:41e8195b2791692695e1dc9bd21cd51d0a3af05fff8ace9304a5c1acf94f1ae1` |
| `mosquitto-5d8ff8d8f9-9pxg2` | `Running` | PASS | 0 | `docker.io/library/eclipse-mosquitto:2.0` | `docker.io/library/eclipse-mosquitto@sha256:6a332cc7a8dbe011cbc076180cbb76b37c6f0f55809682ea08e7980ef0112ad9` |
| `report-worker-5b8d6c857-wx455` | `Running` | PASS | 0 | `docker.io/library/xev9s-report-worker:latest` | `sha256:3cc60486ea64f75c5f832d4eac0474b52f892fddc55c417f14b0449b1ec3b0e2` |
| `simulator-c4d85f7cb-zgkkz` | `Running` | PASS | 0 | `docker.io/library/xev9s-vehicle-simulator:latest` | `sha256:876d20742647203716decbe5a215cf6d9d92c2f6ac99af80db9fb0e8a8408884` |

## 2. Readiness & Health / Smoke Checks

| Check | Result | Detail |
|:---|:---:|:---|
| Readiness: `statefulset/mongodb` | PASS | partitioned roll out complete: 1 new pods have been updated... |
| Readiness: `deployment/mosquitto` | PASS | deployment "mosquitto" successfully rolled out |
| Readiness: `deployment/backend` | PASS | deployment "backend" successfully rolled out |
| Readiness: `deployment/report-worker` | PASS | deployment "report-worker" successfully rolled out |
| Readiness: `deployment/simulator` | PASS | deployment "simulator" successfully rolled out |
| Readiness: `deployment/frontend` | PASS | deployment "frontend" successfully rolled out |
| Smoke: Frontend `/healthz` | PASS | HTTP 200 — `OK` |
| Health: Backend `/api/health` | PASS | HTTP 200 — `healthy` |
| Database: `/api/health/database` | PASS | HTTP 200 — `connected` |

## 3. Critical End-to-End Test Results

| E2E Check | Result | Observed Detail |
|:---|:---:|:---|
| Health & Proxy | PASS | `[PASS] Health checks (Backend, MongoDB, Frontend Web & /api proxy)` |
| Auth & Vehicle Pairing | PASS | `[PASS] Auth & Vehicle Association (XEV9S000007)` |
| Telemetry Update & API Verification | PASS | `[PASS] E2E Test 1 (Telemetry/Dashboard): battery=79.1732%, state=parked, is_locked=False` |
| Remote Command & Simulator Result | PASS | `[PASS] E2E Test 2 (Remote Command): lock (a5228c98-a760-44b9-af4e-a20a954cc6e0) -> succeeded` |
| Charging Preferences & History | PASS | `[PASS] E2E Test 3 (Charging Preferences & 0 Session(s))` |
| Trips & Analytics API | PASS | `[PASS] E2E Test 4 (Trips & Analytics API): 0 trip(s), summary tripCount=0` |
| Location & Connectivity | PASS | `[PASS] Location API: lat=12.9716, lon=77.5946` |
| Notifications & History | PASS | `[PASS] Notifications & History API: 0 notification(s), 5 telemetry & 1 command history record(s)` |
| Report Generation Workflow | PASS | `[PASS] AWS Simulation Report E2E: rep_ca5ab146f1dd -> reports/XEV9S000007/rep_ca5ab146f1dd.pdf (2066 bytes PDF)` |
| Live WebSocket Telemetry | PASS | `[PASS] WebSocket Live Stream (Frontend Nginx /ws/): battery=79.1732%, state=parked` |

## 4. Restarts, Errors & Rollback Details

- **Failed Checks:** None — all mandatory readiness, health, database, smoke, and E2E checks passed.
- **Container Errors Observed:**
  - `simulator`: 10 error line(s) (latest: `Traceback (most recent call last):`)
- **Rollback Triggered:** `False` — None
