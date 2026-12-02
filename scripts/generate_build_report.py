"""Generate consolidated release build and packaging report (PRD §4.6.3)."""

import glob
import json
import os
import urllib.error
import urllib.request
from datetime import UTC, datetime
from typing import Any


def _github_get(url: str, token: str) -> dict[str, Any]:
    req = urllib.request.Request(
        url,
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {token}",
            "User-Agent": "xev9s-build-report",
        },
    )
    with urllib.request.urlopen(req, timeout=10) as resp:
        return json.loads(resp.read().decode("utf-8"))


def _fetch_run_timing(repo: str, run_id: str, token: str) -> tuple[str, int]:
    now = datetime.now(UTC)
    if not token or not repo or not run_id:
        return now.strftime("%Y-%m-%dT%H:%M:%SZ"), 0
    try:
        run_data = _github_get(f"https://api.github.com/repos/{repo}/actions/runs/{run_id}", token)
        started_raw = run_data.get("run_started_at") or run_data.get("created_at")
        if started_raw:
            started_dt = datetime.fromisoformat(started_raw)
            duration_s = max(0, int((now - started_dt).total_seconds()))
            return started_dt.strftime("%Y-%m-%dT%H:%M:%SZ"), duration_s
    except (urllib.error.URLError, TimeoutError, ValueError, json.JSONDecodeError):
        pass
    return "N/A", 0


def _fetch_check_runs(repo: str, sha: str, token: str) -> list[dict[str, str]]:
    if not token or not repo or not sha:
        return []
    try:
        data = _github_get(
            f"https://api.github.com/repos/{repo}/commits/{sha}/check-runs?per_page=100",
            token,
        )
        return [
            {
                "name": str(cr.get("name") or "unknown"),
                "status": str(cr.get("status") or "unknown"),
                "conclusion": str(cr.get("conclusion") or "in_progress"),
            }
            for cr in data.get("check_runs", [])
        ]
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as exc:
        return [{"name": "Check-run lookup", "status": "unavailable", "conclusion": str(exc)}]


def main() -> int:
    """Collect build metadata, query GitHub commit checks, and write MD/JSON reports."""
    repo = os.environ["REPOSITORY"]
    sha = os.environ["COMMIT_SHA"]
    run_id = os.environ["RUN_ID"]
    token = os.environ.get("GITHUB_TOKEN", "")
    containers_result = os.environ["CONTAINERS_RESULT"]
    android_result = os.environ["ANDROID_RESULT"]

    start_iso, duration_s = _fetch_run_timing(repo, run_id, token)
    mins, secs = divmod(duration_s, 60)

    images = []
    for path in sorted(glob.glob("build-meta/build-meta-*.json")):
        with open(path, encoding="utf-8") as f:
            images.append(json.load(f))

    check_runs = _fetch_check_runs(repo, sha, token)
    overall = "success" if containers_result == "success" and android_result == "success" else "failure"

    report_data = {
        "build_number": os.environ["BUILD_NUMBER"],
        "run_id": run_id,
        "source_commit": sha,
        "branch_or_ref": os.environ["GIT_REF"],
        "start_time_utc": start_iso,
        "duration_seconds": duration_s,
        "overall_result": overall,
        "container_build_result": containers_result,
        "android_apk_result": android_result,
        "images": images,
        "commit_checks": check_runs,
    }
    with open("build-report.json", "w", encoding="utf-8") as f:
        json.dump(report_data, f, indent=2)

    lines = [
        "## Consolidated Release Build & Packaging Report (PRD §4.6.3)",
        "",
        "| Property | Value |",
        "|:---|:---|",
        f"| **Build Number / Run ID** | `#{os.environ['BUILD_NUMBER']}` (`{run_id}`) |",
        f"| **Source Commit** | `{sha}` |",
        f"| **Branch / Release Version** | `{os.environ['GIT_REF']}` |",
        f"| **Start Time (UTC)** | `{start_iso}` |",
        f"| **Build Duration** | `{mins}m {secs}s` ({duration_s}s) |",
        f"| **Triggered By** | `{os.environ['ACTOR']}` via `{os.environ['EVENT_NAME']}` |",
        f"| **Overall Build Result** | `{overall.upper()}` (Containers: `{containers_result}`, Android APK: `{android_result}`) |",
        "",
        "### Container Images, Digests & SBOM References",
        "",
        "| Image | Primary Tag | Digest | Trivy Scan | SBOM Artefact |",
        "|:---|:---|:---|:---|:---|",
    ]
    for img in images:
        primary_tag = img["tags"][0] if img.get("tags") else "N/A"
        lines.append(
            f"| `{img['image_name']}` | `{primary_tag}` | `{img['digest']}` | "
            f"{img['trivy_scan']} | `{img['sbom_artifact']}` (`{img['sbom_file']}`) |"
        )
    if not images:
        lines.append("| _No image metadata artefacts collected_ | - | - | - | - |")

    lines.extend([
        "",
        "### Associated CI, Test, Coverage & Security Checks on Commit",
        "",
        "| Check Name | Status | Conclusion |",
        "|:---|:---|:---|",
    ])
    for cr in check_runs:
        lines.append(f"| {cr['name']} | `{cr['status']}` | `{cr['conclusion']}` |")

    lines.extend([
        "",
        "> [!NOTE]",
        "> Unit test counts, coverage HTML/summaries, static analysis, and DAST findings are published on the corresponding commit/PR CI checks (`ci.yml`, `dast-zap.yml`, `e2e-integration.yml`). All 4 container images are built once and promoted by immutable digest to both Target 1 (Compose/LocalStack) and Target 2 (Kubernetes).",
    ])

    md = "\n".join(lines) + "\n"
    with open("build-report.md", "w", encoding="utf-8") as f:
        f.write(md)
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as f:
            f.write(md)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
