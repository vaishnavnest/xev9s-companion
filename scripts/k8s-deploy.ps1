# ==============================================================================
# XEV 9S Companion Platform - Kubernetes (kind) Deployment & Verification Script
# Usage: .\scripts\k8s-deploy.ps1 [-Namespace xev9s] [-Overlay infrastructure/k8s/overlays/kind]
# ==============================================================================

param(
    [string]$Namespace = "xev9s",
    [string]$Overlay = "infrastructure/k8s/overlays/kind",
    [string]$ReportPath = "k8s-deployment-report.md",
    [string]$BaseUrl = "http://localhost:8080"
)

$ErrorActionPreference = "Stop"
$StartTime = Get-Date

Write-Host "Applying Kustomize overlay: $Overlay ..." -ForegroundColor Cyan
kubectl apply -k $Overlay
if ($LASTEXITCODE -ne 0) { throw "kubectl apply -k failed" }

Write-Host "Waiting for MongoDB StatefulSet readiness..." -ForegroundColor Cyan
kubectl -n $Namespace rollout status statefulset/mongodb --timeout=120s
if ($LASTEXITCODE -ne 0) { throw "MongoDB rollout failed" }

$Deployments = @("mosquitto", "backend", "report-worker", "simulator", "frontend")
foreach ($dep in $Deployments) {
    Write-Host "Waiting for deployment/$dep ..." -ForegroundColor Cyan
    kubectl -n $Namespace rollout status "deployment/$dep" --timeout=120s
    if ($LASTEXITCODE -ne 0) { throw "Deployment $dep failed readiness check" }
}

Write-Host "Running HTTP smoke checks against $BaseUrl ..." -ForegroundColor Cyan
$FrontendStatus = (Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/healthz" -TimeoutSec 10).StatusCode
$ApiHealth = Invoke-RestMethod -Uri "$BaseUrl/api/health" -TimeoutSec 10
$DbHealth = Invoke-RestMethod -Uri "$BaseUrl/api/health/database" -TimeoutSec 10
if ($FrontendStatus -ne 200 -or $ApiHealth.status -ne "healthy" -or $DbHealth.database -ne "connected") {
    throw "Smoke checks failed: frontend=$FrontendStatus api=$($ApiHealth.status) db=$($DbHealth.database)"
}

$PodsJson = kubectl -n $Namespace get pods -o json | ConvertFrom-Json
$DurationSec = [math]::Round(((Get-Date) - $StartTime).TotalSeconds, 1)

$Rows = foreach ($pod in $PodsJson.items) {
    $cs = $pod.status.containerStatuses[0]
    $ready = if ($cs.ready) { "Ready" } else { "NotReady" }
    "| ``$($pod.metadata.name)`` | $($pod.status.phase) ($ready) | $($cs.restartCount) | ``$($cs.image)`` | ``$($cs.imageID)`` |"
}

$Report = @(
    "# XEV 9S Kubernetes Deployment Verification Report"
    ""
    "- **Timestamp (UTC):** $((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'))"
    "- **Namespace:** ``$Namespace``"
    "- **Overlay:** ``$Overlay``"
    "- **Duration:** ${DurationSec}s"
    "- **Smoke Checks:** Frontend ``/healthz`` ($FrontendStatus), Backend ``/api/health`` ($($ApiHealth.status)), Database ``/api/health/database`` ($($DbHealth.database))"
    "- **Outcome:** **SUCCESS**"
    ""
    "## Workload Status & Image Digests"
    ""
    "| Pod | Status | Restarts | Image | Image ID / Digest |"
    "|---|---|---:|---|---|"
    $Rows
) -join "`n"

Set-Content -Path $ReportPath -Value $Report -Encoding UTF8
Write-Host "`nDeployment verified in ${DurationSec}s. Report written to $ReportPath" -ForegroundColor Green
