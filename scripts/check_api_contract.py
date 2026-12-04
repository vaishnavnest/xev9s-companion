"""Verify parity between docs/openapi.yaml and the FastAPI application schema."""

from pathlib import Path

import yaml

from backend.app.main import app

HTTP_METHODS = {"get", "post", "put", "patch", "delete", "options", "head"}


def _collect_endpoints(
    paths: dict, *, skip_ws: bool = False
) -> set[tuple[str, str]]:
    """Return a set of (path, method) pairs from an OpenAPI paths mapping."""
    endpoints: set[tuple[str, str]] = set()
    for path, operations in paths.items():
        if skip_ws and path.startswith("/ws/"):
            continue
        if not isinstance(operations, dict):
            continue
        for method in operations:
            lower = method.lower()
            if lower in HTTP_METHODS:
                endpoints.add((path, lower))
    return endpoints


def main() -> int:
    """Validate docs/openapi.yaml structure and path/method parity with FastAPI."""
    spec_path = Path("docs/openapi.yaml")
    if not spec_path.exists():
        print("ERROR: docs/openapi.yaml not found")
        return 1

    spec = yaml.safe_load(spec_path.read_text(encoding="utf-8"))
    if not isinstance(spec, dict):
        print("ERROR: docs/openapi.yaml did not parse as a mapping")
        return 1

    for key in ("openapi", "info", "paths", "components"):
        if key not in spec:
            print(f"ERROR: docs/openapi.yaml missing required key: {key}")
            return 1

    app_schema = app.openapi()
    app_endpoints = _collect_endpoints(app_schema.get("paths", {}))
    spec_endpoints = _collect_endpoints(spec.get("paths", {}), skip_ws=True)

    missing_in_spec = sorted(app_endpoints - spec_endpoints)
    extra_in_spec = sorted(spec_endpoints - app_endpoints)

    if missing_in_spec or extra_in_spec:
        for path, method in missing_in_spec:
            print(f"DRIFT: {method.upper()} {path} is in FastAPI app but missing from docs/openapi.yaml")
        for path, method in extra_in_spec:
            print(f"DRIFT: {method.upper()} {path} is in docs/openapi.yaml but not in FastAPI app")
        return 1

    print(
        f"API contract check passed: {len(app_endpoints)} REST endpoints match "
        f"between FastAPI app and docs/openapi.yaml."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
