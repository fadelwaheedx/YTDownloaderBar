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

# Module thresholds aligned with the current codebase names.
MODULE_THRESHOLDS = {
    "SitePreflightService.swift": 85,
    "CommandBuilder.swift": 90,
    "ProgressEventParser.swift": 80,
    "QueueScheduler.swift": 80,
    "ToolLocator.swift": 80,
    "SafetyPolicyEngine.swift": 90,
    "DownloadJobStore.swift": 90,
    "LogRedactor.swift": 95,
}

# Weighted aggregate scope for non-UI core logic.
CORE_AGGREGATE_FILES = {
    "CommandBuilder.swift",
    "Runner.swift",
    "Models.swift",
    "SitePreflightService.swift",
    "DownloadJobStore.swift",
    "QueueScheduler.swift",
    "SafetyPolicyEngine.swift",
    "PINService.swift",
    "SafetyAuditStore.swift",
    "EngineUpdateService.swift",
    "EngineManifestVerifier.swift",
    "EngineInstallCoordinator.swift",
    "ToolLocator.swift",
    "JobFactory.swift",
    "ProgressEventParser.swift",
    "FFmpegProgressParser.swift",
    "DownloadHistoryStore.swift",
    "SupportBundleBuilder.swift",
    "LogRedactor.swift",
    "URLParser.swift",
}

EXCLUDED_TARGET_KEYWORDS = ("UITests", "Tests")


@dataclass
class CoverageEntry:
    name: str
    coverage: float
    executable_lines: int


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
            executable_lines = obj.get("executableLines")
            if (
                isinstance(name, str)
                and isinstance(line_cov, (int, float))
                and isinstance(executable_lines, int)
                and executable_lines > 0
            ):
                entries.append(
                    CoverageEntry(
                        name=name,
                        coverage=float(line_cov) * 100.0,
                        executable_lines=executable_lines,
                    )
                )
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
    weighted_numerator = 0.0
    weighted_denominator = 0
    for entry in entries:
        if entry.name in CORE_AGGREGATE_FILES:
            weighted_numerator += entry.coverage * float(entry.executable_lines)
            weighted_denominator += entry.executable_lines

    if weighted_denominator > 0:
        return weighted_numerator / float(weighted_denominator)

    # Fallback to non-test entries if file-level entries are unavailable.
    non_test = [
        entry
        for entry in entries
        if not any(keyword in entry.name for keyword in EXCLUDED_TARGET_KEYWORDS)
    ]
    if not non_test:
        return None
    return sum(entry.coverage for entry in non_test) / float(len(non_test))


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
        threshold = float(required)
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
