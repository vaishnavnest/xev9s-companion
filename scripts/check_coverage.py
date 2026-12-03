"""Validate pytest-cov JSON coverage against a threshold and write CI summary."""

import argparse
import json
import os
from pathlib import Path


def main() -> int:
    """Parse coverage.json, append Markdown summary, and enforce line threshold."""
    parser = argparse.ArgumentParser(description="Check pytest-cov coverage threshold.")
    parser.add_argument("--component", required=True, help="Display name for summary")
    parser.add_argument("--coverage-file", default="coverage.json", help="Path to coverage JSON")
    parser.add_argument("--threshold", type=float, default=70.0, help="Minimum line coverage %")
    args = parser.parse_args()

    totals = json.loads(Path(args.coverage_file).read_text(encoding="utf-8"))["totals"]
    num_stmt = totals.get("num_statements", 0)
    cov_lines = totals.get("covered_lines", 0)
    line_cov = (cov_lines / num_stmt * 100.0) if num_stmt else 0.0

    num_br = totals.get("num_branches", 0)
    cov_br = totals.get("covered_branches", 0)
    branch_cov = f"{(cov_br / num_br * 100.0):.1f}%" if num_br else "N/A"

    summary = (
        f"### {args.component} Coverage Summary\n"
        f"- **Line Coverage:** {line_cov:.1f}%\n"
        f"- **Branch Coverage:** {branch_cov}\n"
        f"- **Required Line Threshold:** {args.threshold:.1f}%\n"
    )
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as f:
            f.write(summary)

    if line_cov < args.threshold:
        print(f"{args.component} line coverage {line_cov:.1f}% is below the {args.threshold:.1f}% threshold!")
        return 1

    print(f"{args.component} coverage check passed (line={line_cov:.1f}% >= {args.threshold:.1f}%, branch={branch_cov})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
