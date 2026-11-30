# DevSecOps Real-Time Notes & Team Integration Contract

**Engineer:** Vaishnav M (Engineer 3 — DevOps, DevSecOps & SRE)  
**PRD Scope Covered:** Project 3 — §4.3 (CI), §4.4 (Security Validation), §4.6 (Container Images), §4.8 (Target 1 — AWS Service Simulation)

---

## Week 2 — Stage 2: Immutable Packaging & Vulnerability Scanning

**Branch Merged to `dev`:** `feature/image-build-pipeline`

### What Was Built & Hardened
- **Trigger & Registry ([`.github/workflows/build-images.yml`](../../.github/workflows/build-images.yml)):**
  - Triggers on `push` to `dev`, `release/*`, and `main` (plus `workflow_dispatch`) with `contents: read` and `packages: write` permissions, targeting `ghcr.io`.
- **Single-Build Matrix for 4 Container Images:**
  - Compiles `xev9s-flutter-web`, `xev9s-backend`, `xev9s-vehicle-simulator`, and `xev9s-report-worker` once locally (`load: true`) using `docker/build-push-action` with GitHub Actions layer caching (`type=gha`).
  - Hardened [`frontend/xev9s_app/Dockerfile`](../../frontend/xev9s_app/Dockerfile) to use a digest-pinned unprivileged Nginx runner (`ghcr.io/nginx/nginx-unprivileged:1.30.8-alpine3.24-slim@sha256:04c98c78c1de60ddeada00d7d2207dcd146ecd07b61b9941c9a5799cfb258d28`, `USER nginx`, port `8080`) and updated [`frontend/xev9s_app/nginx.conf`](../../frontend/xev9s_app/nginx.conf) so server-level security headers inherit cleanly.
- **Immutable Tagging & Content Digests (SHA-256):**
  - `docker/metadata-action` tags images with long/short Git Commit SHAs, branch refs, and `latest` on `main`.
  - After security gates pass, `docker push` publishes the already-built image to GHCR and captures the remote `SHA-256` manifest digest via `docker buildx imagetools inspect` (with `docker inspect` fallback).
- **Syft SBOM Generation:**
  - `anchore/sbom-action` generates a `cyclonedx-json` SBOM (`<image_name>-sbom.json`) from the local scan image prior to push and uploads it as a workflow artefact (14-day retention).
- **Trivy Vulnerability Gate (`CRITICAL,HIGH`):**
  - `aquasecurity/trivy-action` scans each local image (`exit-code: 1`, `ignore-unfixed: true`, `vuln-type: os,library`, `trivyignores: '.trivyignore'`).
  - Removed `pip`'s internal static vendor SBOM (`bom.cdx.json`) in the Python Dockerfiles and added [`.trivyignore`](../../.trivyignore) for `pip` build-time vendor false positives.
- **Flutter Android APK Release Artefact:**
  - `build-android-apk` sets up Java 17 and Flutter `3.50.0`, compiles `app-release.apk`, and uploads `xev9s-companion-android-apk` (14-day retention).
- **Supply-Chain & SAST Hardening + Build Report:**
  - Pinned all third-party GitHub Actions in `build-images.yml` to full commit SHAs, replaced direct `${{ ... }}` interpolation in `run:` blocks with intermediate `env:` variables (resolving Semgrep shell-injection findings), and added `publish-build-report` to publish a Markdown summary to `$GITHUB_STEP_SUMMARY`.

---

## Week 3 — Continuation: AWS Service Simulation & Report Worker (Day 1)

**Date:** November 25, 2026  
**Branch Merged to `dev`:** `feature/aws-simulation-report-worker`

### 1. What Was Built on Day 1

#### A. AWS Service Simulation Infrastructure (Target 1 — §4.8)
- **Terraform IaC (`infrastructure/terraform/`):**
  - [`main.tf`](../../infrastructure/terraform/main.tf): Provisions LocalStack AWS resources (`s3_use_path_style = true`, credentials supplied via environment variables):
    - **S3 Bucket:** `xev9s-reports` (public access blocked via `aws_s3_bucket_public_access_block`; SSE-S3 `AES256` encryption enabled).
    - **SQS Main Queue:** `xev9s-report-queue` (60s visibility timeout, 10s long polling, `sqs_managed_sse_enabled = true`, redrive policy `maxReceiveCount = 3`).
    - **SQS Dead-Letter Queue (DLQ):** `xev9s-report-dlq` (14-day retention, `sqs_managed_sse_enabled = true`) for PRD §4.8.4 retry/dead-letter handling.
  - [`variables.tf`](../../infrastructure/terraform/variables.tf) & [`outputs.tf`](../../infrastructure/terraform/outputs.tf): Parameterized inputs and exported bucket name, queue URLs, and ARNs.
- **Docker Compose ([`docker-compose.yml`](../../docker-compose.yml)):**
  - Added `localstack` (`localstack/localstack:3.8`, `SERVICES=sqs,s3`, port `4566`, healthcheck on `/_localstack/health`).
  - Wired `report-worker` with `REPORT_QUEUE_URL`, `REPORT_BUCKET_NAME`, `AWS_ENDPOINT_URL`, and `depends_on: localstack (condition: service_healthy)`.
- **Provisioning Scripts:**
  - [`scripts/init-aws.ps1`](../../scripts/init-aws.ps1) & [`scripts/init-aws.sh`](../../scripts/init-aws.sh): Wait for LocalStack SQS/S3 health, inject LocalStack `AWS_ACCESS_KEY_ID`/`AWS_SECRET_ACCESS_KEY` env vars, and run `terraform init && terraform apply`.

#### B. Background Report Worker (`report-worker/`)
- [`report-worker/generator.py`](../../report-worker/generator.py) (105 lines): Generates **PDF** (ReportLab) and **CSV** vehicle trip & energy reports.
- [`report-worker/processor.py`](../../report-worker/processor.py) (108 lines): Queries `vehicles` and `trips` from MongoDB (`Xev9s_db`), uploads generated files to S3 (`reports/<vehicle_id>/<report_id>.<ext>`), updates `reports` status (`Processing` → `Completed` / `Failed` with `failure_reason`), and logs with `correlation_id`.
- [`report-worker/main.py`](../../report-worker/main.py) (106 lines): Polls SQS (`WaitTimeSeconds=10`), deletes messages on success, and leaves failed messages unacknowledged so SQS retries 3 times and routes them to `xev9s-report-dlq`.

#### C. CI/CD, Testing & Security Hardening (§4.3, §4.4, §4.6)
- **Container CVE Remediation (§4.4.3 Demo C):** Upgraded OS packages (`apt-get upgrade -y --no-install-recommends`) in `backend/Dockerfile`, `simulator/Dockerfile`, and `report-worker/Dockerfile` to patch `libzstd1` (`CVE-2026-124851`, HIGH) to `1.5.7+dfsg-1+deb13u1`.
- **Report Worker CI Gate ([`.github/workflows/ci.yml`](../../.github/workflows/ci.yml)):**
  - Added `report-worker/tests/` (`conftest.py`, `test_generator.py`, `test_processor.py`) and `report-worker/ruff.toml`.
  - Added `report-worker-verify` job enforcing the **200-line Python file limit**, **`ruff check .`**, and **`pytest` ≥ 70.0% line coverage** (wired into `ci-gate`).
- **SAST & IaC Security Remediation:**
  - Removed static credentials from `infrastructure/terraform/main.tf` (resolved Semgrep `aws-provider-static-credentials`).
  - Added S3 public access block, SSE-S3 encryption, and SQS managed SSE (resolved Trivy `AWS-0086`, `AWS-0087`, `AWS-0091`, `AWS-0093`, `AWS-0096`; `AVD-AWS-0132` documented inline for `sqs,s3`-only LocalStack).

### 2. Integration Contract for Backend & Frontend Engineers

*(For Backend §3.2.12 Report Generation & Retrieval and Frontend §4.8.3 UI)*

#### AWS Simulation Endpoints (Inside `xev9s-network`)
| Setting | Value |
|:---|:---|
| `AWS_ENDPOINT_URL` | `http://localstack:4566` (Host: `http://localhost:4566`) |
| `AWS_REGION` | `us-east-1` |
| `REPORT_QUEUE_URL` | `http://localstack:4566/000000000000/xev9s-report-queue` |
| `REPORT_BUCKET_NAME` | `xev9s-reports` |

#### SQS Message Payload (Backend → `xev9s-report-queue`)
```json
{
  "report_id": "rep-12345",
  "vehicle_id": "XEV-DEMO-001",
  "format": "pdf"
}
```
*(Supported `format` values: `"pdf"`, `"csv"`.)*

#### MongoDB Collections Read/Written by `report-worker` (`Xev9s_db`)
- **`vehicles`** (read): `{ "vehicle_id": "<id>", "model": "XEV 9S" }`
- **`trips`** (read): `{ "vehicle_id": "<id>", "started_at": "...", "ended_at": "...", "distance_km": 32.5, "duration_minutes": 45.0, "energy_consumed_kwh": 5.8 }`
- **`reports`** (updated by worker):
  - `status`: `"Processing"` → `"Completed"` or `"Failed"`
  - `object_key`: `"reports/<vehicle_id>/<report_id>.<ext>"` (S3 key for backend `GET /reports/{id}/download`)
  - `completed_at` / `updated_at` / `failure_reason`

### 3. Day 1 Verification Evidence
- **Terraform:** `terraform init && terraform apply` → `Apply complete! Resources: 3 added, 0 changed, 0 destroyed.`
- **End-to-End LocalStack Test:** Seeded `XEV-DEMO-001` and `trip-day1-001`, sent SQS message `rep-day1-001`, verified `event=report_completed` in worker logs, `2168` bytes PDF in `s3://xev9s-reports/reports/XEV-DEMO-001/rep-day1-001.pdf`, and `status: 'Completed'` in MongoDB `reports`.
- **Report Worker Quality Gate:** `ruff check .` passed (`0` errors); `pytest` **7/7 passed** with **84% line coverage** (`generator.py`: 100%, `processor.py`: 100%, `main.py`: 62%).
- **CI/CD & Security:** PR checks (`Gitleaks`, `Semgrep`, `Trivy FS`, `report-worker-verify`, `ci-gate`) passed and merged to `dev`.

### 4. Next (Day 2)
1. Add **Target 2 (Kubernetes / zero-AWS) local-PV mode** to `report-worker/` (`WORKER_MODE=local`, writing to `/data/reports` without AWS dependencies per PRD §4.1 & §4.9).
2. Author **Kubernetes Kustomize base manifests** under `infrastructure/k8s/base/`.
