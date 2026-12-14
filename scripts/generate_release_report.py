"""Build the consolidated release evidence report from workflow artifacts."""

from __future__ import annotations

import argparse
import json
import os
from datetime import UTC, datetime
from pathlib import Path
from typing import Any


def _read_json_files(root: Path) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    for path in sorted(root.rglob("*.json")):
        try:
            value = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if isinstance(value, dict):
            value["_source_file"] = str(path.relative_to(root))
            records.append(value)
        elif isinstance(value, list):
            for item in value:
                if isinstance(item, dict):
                    item["_source_file"] = str(path.relative_to(root))
                    records.append(item)
    return records


def build_report(evidence_dir: Path) -> dict[str, Any]:
    images: list[dict[str, Any]] = []
    deployments: list[dict[str, Any]] = []
    for record in _read_json_files(evidence_dir):
        if {"image_name", "digest"}.issubset(record):
            images.append(record)
        elif "outcome" in record or "workloads" in record:
            deployments.append(record)

    gate_1 = os.getenv("GATE_1_RESULT", "unknown")
    gate_2 = os.getenv("GATE_2_RESULT", "unknown")
    gate_3 = os.getenv("GATE_3_RESULT", "unknown")
    gate_4 = os.getenv("GATE_4_RESULT", "unknown")
    return {
        "release_version": os.getenv("RELEASE_VERSION", "unknown"),
        "source_branch": os.getenv("SOURCE_BRANCH", "unknown"),
        "source_commit": os.getenv("SOURCE_COMMIT", "unknown"),
        "workflow_run_id": os.getenv("WORKFLOW_RUN_ID", "unknown"),
        "generated_at_utc": datetime.now(UTC).isoformat(),
        "gates": {
            "gate_1_quality": gate_1,
            "gate_2_security": gate_2,
            "gate_3_build_publish": gate_3,
            "gate_4_deployment": gate_4,
            "gate_5_approval_promotion": "pending",
        },
        "images": sorted(images, key=lambda item: item.get("image_name", "")),
        "deployments": deployments,
        "promotion": {"approval": "pending", "promoted": False, "tag": None},
    }


def render_markdown(report: dict[str, Any]) -> str:
    lines = [
        "# XEV 9S Consolidated Release Report",
        "",
        f"- Release version: `{report['release_version']}`",
        f"- Source branch: `{report['source_branch']}`",
        f"- Source commit: `{report['source_commit']}`",
        f"- Workflow run: `{report['workflow_run_id']}`",
        f"- Generated UTC: `{report['generated_at_utc']}`",
        "",
        "## Gate results",
        "",
        "| Gate | Result |",
        "|---|---|",
    ]
    for name, result in report["gates"].items():
        lines.append(f"| {name} | {result} |")
    lines.extend(["", "## Immutable image evidence", "", "| Image | Repository | Digest | SBOM |", "|---|---|---|---|"])
    for image in report["images"]:
        lines.append(
            f"| {image.get('image_name', 'unknown')} | {image.get('image', 'unknown')} | "
            f"`{image.get('digest', 'unknown')}` | {image.get('sbom', 'unknown')} |"
        )
    lines.extend(["", "## Deployment evidence", ""])
    if not report["deployments"]:
        lines.append("Deployment reports were not available.")
    else:
        for deployment in report["deployments"]:
            lines.append(f"- `{deployment.get('_source_file', 'deployment report')}`: {deployment.get('outcome', 'unknown')}")
    lines.extend(["", "Promotion remains pending until the protected release approval is granted.", ""])
    return "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate consolidated release evidence.")
    parser.add_argument("--evidence-dir", type=Path, default=Path("release-evidence"))
    parser.add_argument("--output-md", type=Path, default=Path("consolidated-release-report.md"))
    parser.add_argument("--output-json", type=Path, default=Path("consolidated-release-report.json"))
    args = parser.parse_args()
    report = build_report(args.evidence_dir)
    args.output_json.parent.mkdir(parents=True, exist_ok=True)
    args.output_md.parent.mkdir(parents=True, exist_ok=True)
    args.output_json.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    args.output_md.write_text(render_markdown(report), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
