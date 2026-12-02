"""Enforce the maximum line count on Python source files in a directory."""

import argparse
from pathlib import Path


def main() -> int:
    """Walk target directory and fail if any .py file exceeds max-lines."""
    parser = argparse.ArgumentParser(description="Enforce Python file line limit.")
    parser.add_argument("directory", help="Root directory to inspect")
    parser.add_argument("--max-lines", type=int, default=200, help="Maximum allowed lines")
    parser.add_argument("--exclude-dir", action="append", default=[], help="Directory names to skip")
    parser.add_argument("--non-recursive", action="store_true", help="Only inspect top-level files")
    args = parser.parse_args()

    root = Path(args.directory)
    excluded = set(args.exclude_dir)
    pattern = "*.py"
    candidates = root.glob(pattern) if args.non_recursive else root.rglob(pattern)

    failed = False
    for path in sorted(candidates):
        if any(part in excluded for part in path.relative_to(root).parts[:-1]):
            continue
        line_count = len(path.read_text(encoding="utf-8").splitlines())
        if line_count > args.max_lines:
            print(f"{path.as_posix()} has {line_count} lines (limit is {args.max_lines})")
            failed = True

    if failed:
        return 1

    print(f"All Python files in {args.directory} are within {args.max_lines} lines.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
