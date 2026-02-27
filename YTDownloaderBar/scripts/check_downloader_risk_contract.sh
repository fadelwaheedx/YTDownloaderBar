#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MATRIX="$ROOT_DIR/docs/test-risk-matrix.md"
fail=0

if ! command -v rg >/dev/null 2>&1; then
  echo "FAIL: ripgrep (rg) is required. Install with: brew install ripgrep"
  exit 1
fi

pass() { echo "PASS: $1"; }
fail_check() { echo "FAIL: $1"; fail=1; }

if [[ ! -f "$MATRIX" ]]; then
  echo "FAIL: missing risk matrix: $MATRIX"
  exit 1
fi

if rg -n -F '## Downloader Edge-Case Risk Contract' "$MATRIX" >/dev/null; then
  pass "edge-case risk contract section exists"
else
  fail_check "edge-case risk contract section missing"
fi

required_terms=(
  'huge playlists'
  'unknown totals'
  'live streams'
  'auth-required content'
  'redirects/shorteners'
  'update mid-download'
  'disk full'
  'permission failures'
)

for term in "${required_terms[@]}"; do
  row="$(rg -n -F "| $term |" "$MATRIX" | head -n1 || true)"
  if [[ -z "$row" ]]; then
    fail_check "missing edge-case row: $term"
    continue
  fi

  status="$(echo "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $4); print $4}')"
  owner="$(echo "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $6); print $6}')"
  due="$(echo "$row" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/, "", $7); print $7}')"

  if [[ "$status" =~ ^(PASS|FAIL|WAIVED)$ ]]; then
    pass "edge-case status valid for '$term': $status"
  else
    fail_check "invalid edge-case status for '$term': $status (expected PASS/FAIL/WAIVED)"
  fi

  if [[ -n "$owner" && "$owner" != "-" ]]; then
    pass "edge-case owner set for '$term'"
  else
    fail_check "missing edge-case owner for '$term'"
  fi

  if [[ "$status" == "PASS" ]]; then
    pass "PASS row due-date optional for '$term'"
  else
    if [[ -n "$due" && "$due" != "-" ]]; then
      pass "non-PASS row due-date set for '$term'"
    else
      fail_check "missing due date for non-PASS row '$term'"
    fi
  fi
done

exit "$fail"
