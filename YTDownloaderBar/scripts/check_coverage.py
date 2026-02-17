#!/usr/bin/env python3
"""Coverage gate for xccov JSON reports.

Usage:
  python3 scripts/check_coverage.py --input build/coverage-report.json \
      --threshold-core 80 --threshold-module-default 85
"""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import dataclass
from pathlib import Path

# Module thresholds aligned with docs/test-comprehensive-plan.md section 3.
MODULE_THRESHOLDS = {
    "PreflightService": 90,
    "CapabilitiesBuilder": 95,
    "PlaylistValidator": 98,
    "DownloadJob": 90,
    "CommandBuilder": 92,
    "ProcessRunner": 85,
    "ProgressParser": 96,
    "QueueManager": 88,
    "FileManagerService": 88,
    "YtDlpUpdater": 90,
    "SafetyPolicyEngine": 95,
    "CookieManager": 90,
    "LogRedactor": 98,
    "DiagnosticsBundler": 90,
    "RuntimeMutationLock": 95,
    "SiteProfileStore": 90,
}

EXCLUDED_TARGET_KEYWORDS = ("UITests", "Tests")


@dataclass
class CoverageEntry:
    name: str
    coverage: float


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Enforce xccov coverage thresholds")
    parser.add_argument("--input", required=True, help="Path to xccov JSON report")
    parser.add_argument("--threshold-core", type=float, default=80.0, help="Minimum aggregate core percentage")
    parser.add_argument(
        "--threshold-module-default",
        type=float,
        default=85.0,
        help="Default minimum module percentage when module-specific threshold is unavailable",
    )
    return parser.parse_args()


def load_report(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        raise RuntimeError(f"Unable to read coverage report at {path}: {exc}") from exc


def iter_entries(node: object) -> list[CoverageEntry]:
    entries: list[CoverageEntry] = []

    def walk(obj: object) -> None:
        if isinstance(obj, dict):
            name = obj.get("name")
            line_cov = obj.get("lineCoverage")
            if isinstance(name, str) and isinstance(line_cov, (int, float)):
                entries.append(CoverageEntry(name=name, coverage=float(line_cov) * 100.0))
            for value in obj.values():
                walk(value)
        elif isinstance(obj, list):
            for item in obj:
                walk(item)

    walk(node)
    return entries


def find_module_coverage(entries: list[CoverageEntry], module_name: str) -> float | None:
    # Prefer exact then substring match for resilience across xccov naming shapes.
    for entry in entries:
        if entry.name == module_name:
            return entry.coverage
    for entry in entries:
        if module_name in entry.name:
            return entry.coverage
    return None


def aggregate_core_coverage(entries: list[CoverageEntry]) -> float | None:
    # Use app target when present, fallback to average of non-test entries.
    for entry in entries:
        if entry.name in {"YT_Downloader", "YTDownloaderBar"}:
            return entry.coverage

    non_test = [
        entry.coverage
        for entry in entries
        if not any(keyword in entry.name for keyword in EXCLUDED_TARGET_KEYWORDS)
    ]
    if not non_test:
        return None
    return sum(non_test) / len(non_test)


def main() -> int:
    args = parse_args()
    report_path = Path(args.input)
    report = load_report(report_path)
    entries = iter_entries(report)

    failures: list[str] = []

    aggregate = aggregate_core_coverage(entries)
    if aggregate is None:
        failures.append("Could not derive aggregate core coverage from report")
    elif aggregate < args.threshold_core:
        failures.append(
            f"Aggregate non-UI core coverage {aggregate:.2f}% < required {args.threshold_core:.2f}%"
        )

    for module_name, required in MODULE_THRESHOLDS.items():
        coverage = find_module_coverage(entries, module_name)
        threshold = max(float(required), float(args.threshold_module_default))
        if coverage is None:
            # Do not hard-fail unknown module names in xccov output; surface as warning.
            print(f"[coverage] warning: module '{module_name}' not found in xccov report")
            continue
        if coverage < threshold:
            failures.append(
                f"{module_name} coverage {coverage:.2f}% < required {threshold:.2f}%"
            )

    if failures:
        print("[coverage] gate failed")
        for failure in failures:
            print(f" - {failure}")
        return 1

    print("[coverage] gate passed")
    if aggregate is not None:
        print(f"[coverage] aggregate core: {aggregate:.2f}%")
    return 0


if __name__ == "__main__":
    sys.exit(main())
