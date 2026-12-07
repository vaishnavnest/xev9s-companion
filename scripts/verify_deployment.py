"""CLI entrypoint for XEV 9S post-deployment verification & reporting (PRD §4.10)."""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

from deploy_report import build_report_data, render_markdown, run_smoke_checks
from verify_aws_sim import collect_aws_sim_live, parse_compose_containers
from verify_k8s import collect_k8s_live, parse_pods_snapshot


def main() -> int:
    """Run post-deployment verification for kubernetes or aws-simulation targets."""
    parser = argparse.ArgumentParser(description="XEV 9S Post-Deployment Verification & Reporting")
    parser.add_argument("--target-type", choices=["kubernetes", "aws-simulation"], default=os.getenv("TARGET_TYPE", "kubernetes"))
    parser.add_argument("--release-version", default=os.getenv("RELEASE_VERSION", "v1.0.0"))
    parser.add_argument("--target-environment", default=os.getenv("TARGET_ENV", "kind-local"))
    parser.add_argument("--namespace", default=os.getenv("K8S_NAMESPACE", "xev9s"))
    parser.add_argument("--overlay", default=os.getenv("K8S_OVERLAY", "infrastructure/k8s/overlays/kind"))
    parser.add_argument("--compose-file", default="docker-compose.yml")
    parser.add_argument("--api-url", default=os.getenv("VERIFY_API_URL", "http://localhost:8000"))
    parser.add_argument("--frontend-url", default=os.getenv("VERIFY_FRONTEND_URL", "http://localhost:8080"))
    parser.add_argument("--localstack-url", default=os.getenv("LOCALSTACK_URL", "http://localhost:4566"))
    parser.add_argument("--timeout", type=int, default=120)
    parser.add_argument("--max-restarts", type=int, default=0)
    parser.add_argument("--apply", action="store_true", help="Run kubectl apply -k before verification")
    parser.add_argument("--auto-rollback", action="store_true", help="Trigger rollback/recovery on failure")
    parser.add_argument("--input-json", default="", help="Pre-collected K8s/Compose JSON snapshot path")
    parser.add_argument("--run-smoke", action="store_true", help="Run HTTP smoke checks even with --input-json")
    parser.add_argument("--output-md", default="deployment-report.md")
    parser.add_argument("--output-json", default="deployment-report.json")
    args = parser.parse_args()

    if args.input_json:
        data = json.loads(Path(args.input_json).read_text(encoding="utf-8-sig"))
        if args.run_smoke:
            data["smoke_checks"] = run_smoke_checks(args.frontend_url, args.api_url)
        if "workloads" in data:
            workloads = data["workloads"]
        elif "docker_inspect" in data:
            workloads = parse_compose_containers(data["docker_inspect"])
        else:
            workloads = parse_pods_snapshot(data.get("pods_json") or {"items": []})
    elif args.target_type == "aws-simulation":
        data = collect_aws_sim_live(
            compose_file=args.compose_file,
            timeout_s=args.timeout,
            auto_rollback=args.auto_rollback,
            api_url=args.api_url,
            frontend_url=args.frontend_url,
            localstack_url=args.localstack_url,
        )
        workloads = data["workloads"]
    else:
        data = collect_k8s_live(
            namespace=args.namespace,
            overlay=args.overlay,
            apply_overlay=args.apply,
            timeout_s=args.timeout,
            auto_rollback=args.auto_rollback,
            api_url=args.api_url,
            frontend_url=args.frontend_url,
        )
        workloads = parse_pods_snapshot(data.get("pods_json") or {"items": []})

    report = build_report_data(args, workloads, data)
    md = render_markdown(report)
    Path(args.output_json).write_text(json.dumps(report, indent=2), encoding="utf-8")
    Path(args.output_md).write_text(md, encoding="utf-8")
    print(md)
    return 0 if report["outcome"] == "SUCCESS" else 1


if __name__ == "__main__":
    sys.exit(main())
