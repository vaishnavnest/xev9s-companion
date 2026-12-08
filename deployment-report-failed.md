# XEV 9S Post-Deployment Verification Report — `FAILED`

| Property | Value |
|:---|:---|
| **Release Version** | `v1.0.1-faulty` |
| **Target Environment** | `kind-local` (`namespace: xev9s`) |
| **Deployment Outcome** | **FAILED** |
| **Timestamp (UTC)** | `2026-12-07T17:09:28Z` |
| **Deployment Duration** | `30.6s` (E2E: `0s`) |
| **Total Pod Restarts** | `0` |
| **Failed Checks** | `12` |
| **Recovery / Rollback Action** | Executed kubectl rollout undo on backend (backend: restored) |

## 1. Deployment Versions & Image Digests

| Workload Pod | Phase | Ready | Restarts | Image | Image Digest |
|:---|:---|:---:|---:|:---|:---|
| `backend-5c8d857d7d-zskmr` | `Pending` | FAIL (ImagePullBackOff: Back-off pulling image "xev9s-backend:faulty-9.9.9": ErrImagePull: failed to pull and unpack image "docker.io/library/xev9s-backend:faulty-9.9.9": failed to resolve reference "docker.io/library/xev9s-backend:faulty-9.9.9": failed to do request: Head "https://registry-1.docker.io/v2/library/xev9s-backend/manifests/faulty-9.9.9": dial tcp: lookup registry-1.docker.io on 192.168.65.254:53: server misbehaving) | 0 | `xev9s-backend:faulty-9.9.9` | `unavailable` |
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
| Readiness: `deployment/backend` | FAIL | Waiting for deployment "backend" rollout to finish: 1 old replicas are pending termination...
kubectl : error: timed out waiting for the condition
At C:\Users\vaishnav.m\xev9s-companion\scripts\k8s-verify-deploy.ps1:55 char:12
+     $out = kubectl -n $Namespace rollout status $target "--timeout=${ ...
+            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (error: timed ou...r the condition:String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError |
| Readiness: `deployment/report-worker` | PASS | deployment "report-worker" successfully rolled out |
| Readiness: `deployment/simulator` | PASS | deployment "simulator" successfully rolled out |
| Readiness: `deployment/frontend` | PASS | deployment "frontend" successfully rolled out |
| Smoke: Frontend `/healthz` | PASS | HTTP 200 — `OK` |
| Health: Backend `/api/health` | PASS | HTTP 200 — `healthy` |
| Database: `/api/health/database` | PASS | HTTP 200 — `connected` |

## 3. Critical End-to-End Test Results

| E2E Check | Result | Observed Detail |
|:---|:---:|:---|
| Health & Proxy | FAIL | `Not observed in E2E output` |
| Auth & Vehicle Pairing | FAIL | `Not observed in E2E output` |
| Telemetry Update & API Verification | FAIL | `Not observed in E2E output` |
| Remote Command & Simulator Result | FAIL | `Not observed in E2E output` |
| Charging Preferences & History | FAIL | `Not observed in E2E output` |
| Trips & Analytics API | FAIL | `Not observed in E2E output` |
| Location & Connectivity | FAIL | `Not observed in E2E output` |
| Notifications & History | FAIL | `Not observed in E2E output` |
| Report Generation Workflow | FAIL | `Not observed in E2E output` |
| Live WebSocket Telemetry | FAIL | `Not observed in E2E output` |

## 4. Restarts, Errors & Rollback Details

### Failed Checks
- **FAIL:** Readiness `deployment/backend`: Waiting for deployment "backend" rollout to finish: 1 old replicas are pending termination...
kubectl : error: timed out waiting for the condition
At C:\Users\vaishnav.m\xev9s-companion\scripts\k8s-verify-deploy.ps1:55 char:12
+     $out = kubectl -n $Namespace rollout status $target "--timeout=${ ...
+            ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
    + CategoryInfo          : NotSpecified: (error: timed ou...r the condition:String) [], RemoteException
    + FullyQualifiedErrorId : NativeCommandError
- **FAIL:** Workload `backend-5c8d857d7d-zskmr`: ImagePullBackOff: Back-off pulling image "xev9s-backend:faulty-9.9.9": ErrImagePull: failed to pull and unpack image "docker.io/library/xev9s-backend:faulty-9.9.9": failed to resolve reference "docker.io/library/xev9s-backend:faulty-9.9.9": failed to do request: Head "https://registry-1.docker.io/v2/library/xev9s-backend/manifests/faulty-9.9.9": dial tcp: lookup registry-1.docker.io on 192.168.65.254:53: server misbehaving
- **FAIL:** E2E `Health & Proxy`: Not observed in E2E output
- **FAIL:** E2E `Auth & Vehicle Pairing`: Not observed in E2E output
- **FAIL:** E2E `Telemetry Update & API Verification`: Not observed in E2E output
- **FAIL:** E2E `Remote Command & Simulator Result`: Not observed in E2E output
- **FAIL:** E2E `Charging Preferences & History`: Not observed in E2E output
- **FAIL:** E2E `Trips & Analytics API`: Not observed in E2E output
- **FAIL:** E2E `Location & Connectivity`: Not observed in E2E output
- **FAIL:** E2E `Notifications & History`: Not observed in E2E output
- **FAIL:** E2E `Report Generation Workflow`: Not observed in E2E output
- **FAIL:** E2E `Live WebSocket Telemetry`: Not observed in E2E output

- **Container Errors Observed:**
  - `simulator`: 10 error line(s) (latest: `Traceback (most recent call last):`)
- **Rollback Triggered:** `True` — Executed kubectl rollout undo on backend (backend: restored)
