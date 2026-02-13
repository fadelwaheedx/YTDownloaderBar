#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if rg -n '^"S72".*"blocked","blocked"' "$ROOT_DIR/docs/scenario-results.csv" >/dev/null; then
  echo "FAIL: S72 is still blocked in scenario-results.csv"
  exit 1
fi

if rg -n '^`block`$' "$ROOT_DIR/docs/test-run-report.md" >/dev/null && \
   rg -n 'S72.*blocked' "$ROOT_DIR/docs/test-run-report.md" >/dev/null; then
  echo "FAIL: test-run-report still indicates blocked release due to S72"
  exit 1
fi

echo "PASS: S72 gating block removed"
