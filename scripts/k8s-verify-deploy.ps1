# ==============================================================================
# XEV 9S Companion Platform - Post-Deployment Verification & Reporting (PRD 4.10)
# Usage:
#   .\scripts\k8s-verify-deploy.ps1 -ReleaseVersion v1.0.0 -TargetEnvironment kind-local
#   .\scripts\k8s-verify-deploy.ps1 -ReleaseVersion v1.0.1-bad -FaultyImage xev9s-backend:faulty-9.9.9 -AutoRollback -TimeoutSec 25
# ==============================================================================

param(
    [string]$ReleaseVersion = "v1.0.0",
    [string]$TargetEnvironment = "kind-local",
    [string]$Namespace = "xev9s",
    [string]$Overlay = "infrastructure/k8s/overlays/kind",
    [string]$BaseUrl = "http://localhost:8080",
    [string]$ApiUrl = "http://localhost:8000",
    [int]$TimeoutSec = 120,
    [switch]$AutoRollback,
    [string]$FaultyImage = "",
    [string]$OutputMd = "deployment-report.md",
    [string]$OutputJson = "deployment-report.json"
)

$ErrorActionPreference = "Continue"
$StartTime = Get-Date
$StartedAtUtc = $StartTime.ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

Write-Host "=== XEV 9S Post-Deployment Verification ($ReleaseVersion -> $TargetEnvironment) ===" -ForegroundColor Cyan

# 1. Deploy approved release (or faulty image for rollback demo)
if ($FaultyImage) {
    Write-Host "Deploying candidate backend image: $FaultyImage ..." -ForegroundColor Yellow
    kubectl -n $Namespace set image deployment/backend "backend=$FaultyImage" | Out-Null
} else {
    Write-Host "Applying Kustomize overlay: $Overlay ..." -ForegroundColor Cyan
    kubectl apply -k $Overlay | Out-Null
}

# 2. Wait for readiness across StatefulSet & Deployments
$Workloads = @(
    @{ Kind = "statefulset"; Name = "mongodb" },
    @{ Kind = "deployment"; Name = "mosquitto" },
    @{ Kind = "deployment"; Name = "backend" },
    @{ Kind = "deployment"; Name = "report-worker" },
    @{ Kind = "deployment"; Name = "simulator" },
    @{ Kind = "deployment"; Name = "frontend" }
)

$ReadinessChecks = @()
$FailedDeployments = @()

foreach ($w in $Workloads) {
    $wt0 = Get-Date
    $target = "$($w.Kind)/$($w.Name)"
    Write-Host "Checking readiness: $target ..." -ForegroundColor Cyan
    $out = kubectl -n $Namespace rollout status $target "--timeout=${TimeoutSec}s" 2>&1
    $passed = ($LASTEXITCODE -eq 0)
    $dur = [math]::Round(((Get-Date) - $wt0).TotalSeconds, 1)
    $ReadinessChecks += @{
        workload = $target
        kind = $w.Kind
        passed = $passed
        duration_seconds = $dur
        detail = ($out | Out-String).Trim()
    }
    if (-not $passed -and $w.Kind -eq "deployment") {
        $FailedDeployments += $w.Name
    }
}

# 3. Snapshot pod status & digests BEFORE rollback (captures failure state if any)
$PodsRaw = kubectl -n $Namespace get pods -o json 2>$null | Out-String
$PodsJson = if ($PodsRaw) { $PodsRaw | ConvertFrom-Json } else { @{ items = @() } }

# 4. Rollback if readiness failed and -AutoRollback is enabled
$Rollback = @{
    triggered = $false
    target = ""
    reason = ""
    recovery_action = "None"
    status = "not_needed"
}

if ($FailedDeployments.Count -gt 0 -and $AutoRollback) {
    $rbStatuses = @()
    foreach ($dep in $FailedDeployments) {
        Write-Host "Readiness failed for deployment/$dep - triggering rollback..." -ForegroundColor Red
        kubectl -n $Namespace rollout undo "deployment/$dep" | Out-Null
        $rbOut = kubectl -n $Namespace rollout status "deployment/$dep" "--timeout=90s" 2>&1
        $rbOk = ($LASTEXITCODE -eq 0)
        $rbStatuses += "$dep`: $(if ($rbOk) { 'restored' } else { ($rbOut | Out-String).Trim() })"
    }
    $Rollback = @{
        triggered = $true
        target = ($FailedDeployments | ForEach-Object { "deployment/$_" }) -join ", "
        reason = "Rollout readiness check failed/timed out within ${TimeoutSec}s"
        recovery_action = "Executed kubectl rollout undo on $($FailedDeployments -join ', ')"
        status = $rbStatuses -join "; "
    }
}

# 5. HTTP Smoke Checks (Frontend /healthz, Backend /api/health, DB /api/health/database)
Write-Host "Running HTTP smoke checks..." -ForegroundColor Cyan
function Invoke-SmokeCheck($Url, $CheckType) {
    try {
        $resp = Invoke-WebRequest -UseBasicParsing -Uri $Url -TimeoutSec 10
        $code = [int]$resp.StatusCode
        if ($CheckType -eq "healthz") {
            return @{ passed = ($code -eq 200); status_code = $code; detail = "OK" }
        }
        $json = $resp.Content | ConvertFrom-Json
        if ($CheckType -eq "api") {
            return @{ passed = ($code -eq 200 -and $json.status -eq "healthy"); status_code = $code; detail = [string]$json.status }
        }
        return @{ passed = ($code -eq 200 -and $json.database -eq "connected"); status_code = $code; detail = [string]$json.database }
    } catch {
        return @{ passed = $false; status_code = 0; detail = $_.Exception.Message }
    }
}

$SmokeChecks = @{
    frontend_healthz = Invoke-SmokeCheck "$BaseUrl/healthz" "healthz"
    backend_health = Invoke-SmokeCheck "$BaseUrl/api/health" "api"
    database_connectivity = Invoke-SmokeCheck "$BaseUrl/api/health/database" "db"
}

# 6. Seed E2E vehicle & run full E2E suite (Telemetry, Remote Command, Report Generation, WS)
$E2eExit = 1
$E2eOutput = "Skipped because workload readiness failed."
$E2eDuration = 0

if ($FailedDeployments.Count -eq 0) {
    Write-Host "Seeding E2E vehicle XEV9S000007 in MongoDB..." -ForegroundColor Cyan
    $SeedCmd = @'
from datetime import UTC, datetime, timedelta
from backend.app.core.database import connect_to_database, close_database_connection
from backend.app.core.security import hash_pairing_code
db = connect_to_database()
now = datetime.now(UTC)
db['vehicles'].update_one(
    {'vehicle_id': 'XEV9S000007'},
    {'$set': {'vehicle_id': 'XEV9S000007', 'model': 'XEV 9S', 'is_active': True, 'pairing_code_hash': hash_pairing_code('E2E-PAIR-CODE-9007'), 'pairing_expires_at': now + timedelta(minutes=30), 'updated_at': now}, '$unset': {'pairing_code_used_at': ''}},
    upsert=True,
)
close_database_connection()
'@
    kubectl -n $Namespace exec deployment/backend -- python -c $SeedCmd | Out-Null

    Write-Host "Running critical E2E verification suite (including report-worker PDF)..." -ForegroundColor Cyan
    $e2eT0 = Get-Date
    $E2eRaw = docker run --rm `
        --add-host=host.docker.internal:host-gateway `
        -v "${RepoRoot}\scripts:/scripts:ro" `
        -e E2E_API_URL=http://host.docker.internal:8000 `
        -e E2E_FRONTEND_URL=http://host.docker.internal:8080 `
        -e E2E_TEST_REPORTS=1 `
        xev9s-backend:latest python /scripts/e2e_tests.py 2>&1
    $E2eExit = $LASTEXITCODE
    $E2eDuration = [math]::Round(((Get-Date) - $e2eT0).TotalSeconds, 1)
    $E2eOutput = ($E2eRaw | Out-String).Trim()
}

# 7. Check container logs for ERROR/CRITICAL/Traceback during verification window
$ErrorLogs = @{}
foreach ($w in $Workloads) {
    $target = "$($w.Kind)/$($w.Name)"
    $logOut = kubectl -n $Namespace logs $target --since=5m --tail=200 2>$null
    if ($logOut) {
        $errs = @($logOut | Where-Object { $_ -match "\b(ERROR|CRITICAL|Traceback)\b" })
        if ($errs.Count -gt 0) {
            $ErrorLogs[$w.Name] = @($errs | Select-Object -Last 10)
        }
    }
}

$TotalDuration = [math]::Round(((Get-Date) - $StartTime).TotalSeconds, 1)

# 8. Build snapshot JSON and render final reports via verify_deployment.py
$Snapshot = @{
    started_at_utc = $StartedAtUtc
    duration_seconds = $TotalDuration
    readiness_checks = $ReadinessChecks
    pods_json = $PodsJson
    smoke_checks = $SmokeChecks
    e2e_result = @{
        exit_code = $E2eExit
        duration_seconds = $E2eDuration
        output = $E2eOutput
    }
    error_logs = $ErrorLogs
    rollback = $Rollback
}

$SnapshotPath = Join-Path $RepoRoot "verify-snapshot.tmp.json"
$Snapshot | ConvertTo-Json -Depth 16 | Set-Content -Path $SnapshotPath -Encoding UTF8

docker run --rm `
    -v "${RepoRoot}:/work" `
    -w /work `
    xev9s-backend:latest python /work/scripts/verify_deployment.py `
        --release-version $ReleaseVersion `
        --target-environment $TargetEnvironment `
        --namespace $Namespace `
        --overlay $Overlay `
        --input-json /work/verify-snapshot.tmp.json `
        --output-md "/work/$OutputMd" `
        --output-json "/work/$OutputJson"

$VerifyExit = $LASTEXITCODE
Remove-Item -Path $SnapshotPath -Force -ErrorAction SilentlyContinue
exit $VerifyExit
