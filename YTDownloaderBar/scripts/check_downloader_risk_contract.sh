#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MATRIX="$ROOT_DIR/docs/test-risk-matrix.md"
CHECKLIST="$ROOT_DIR/docs/test-inventory-checklist.md"
fail=0

if ! command -v rg >/dev/null 2>&1; then
  echo "FAIL: ripgrep (rg) is required. Install with: brew install ripgrep"
  exit 1
fi

pass() { echo "PASS: $1"; }
fail_check() { echo "FAIL: $1"; fail=1; }
trim() { sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$1"; }

extract_col() {
  local row="$1"
  local idx="$2"
  awk -F'|' -v idx="$idx" '{value=$idx; gsub(/^[[:space:]]+|[[:space:]]+$/, "", value); print value}' <<<"$row"
}

is_valid_due_utc() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]Z$ ]]
}

status_to_canonical() {
  local normalized
  normalized="$(tr '[:lower:]' '[:upper:]' <<<"$1")"
  normalized="$(trim "$normalized")"
  case "$normalized" in
    PASS|FAIL|WAIVED) printf '%s\n' "$normalized" ;;
    *) return 1 ;;
  esac
}

expected_closure_prefix() {
  case "$1" in
    PASS) printf 'PASS STAYS CLOSED WHEN:' ;;
    WAIVED) printf 'WAIVER CLOSES WHEN:' ;;
    FAIL) printf 'FAIL CLOSES WHEN:' ;;
    *) return 1 ;;
  esac
}

owner_token_is_placeholder() {
  case "$(trim "$1")" in
    ""|"-"|TBD|TODO|TBA|UNASSIGNED|N/A|NA) return 0 ;;
    *) return 1 ;;
  esac
}

validate_owner() {
  local owner="$1"
  local context="$2"
  local token=""

  if owner_token_is_placeholder "$owner"; then
    fail_check "missing owner for $context"
    return
  fi

  if [[ ! "$owner" =~ ^[A-Za-z][A-Za-z[:space:]-]*([[:space:]]\+[[:space:]][A-Za-z][A-Za-z[:space:]-]*)*$ ]]; then
    fail_check "owner format invalid for $context: '$owner' (use canonical format: Team or Team + Team)"
    return
  fi

  while IFS= read -r token; do
    token="$(trim "$token")"
    if owner_token_is_placeholder "$token"; then
      fail_check "owner token invalid for $context: '$owner'"
      return
    fi
  done < <(tr '+' '\n' <<<"$owner")

  pass "owner valid for $context"
}

if [[ ! -f "$MATRIX" ]]; then
  echo "FAIL: missing risk matrix: $MATRIX"
  exit 1
fi

if [[ ! -f "$CHECKLIST" ]]; then
  echo "FAIL: missing inventory checklist: $CHECKLIST"
  exit 1
fi

if rg -n -F '## Downloader Edge-Case Risk Contract' "$MATRIX" >/dev/null; then
  pass "edge-case risk contract section exists"
else
  fail_check "edge-case risk contract section missing"
fi

if rg -n -F '| Edge Case | Evidence Source | Status | Mitigation | Owner | Due (UTC) | Closure Rule |' "$MATRIX" >/dev/null; then
  pass "edge-case risk contract header includes closure rule column"
else
  fail_check "edge-case risk contract header missing required columns"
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
  rows="$(rg -n -F "| $term |" "$MATRIX" || true)"
  row_count="$(sed '/^$/d' <<<"$rows" | wc -l | tr -d '[:space:]')"
  if [[ "$row_count" -eq 0 ]]; then
    fail_check "missing edge-case row: $term"
    continue
  fi

  if [[ "$row_count" -gt 1 ]]; then
    fail_check "duplicate edge-case rows for '$term'"
    echo "$rows"
    continue
  fi

  row="$(head -n1 <<<"$rows")"
  status_raw="$(extract_col "$row" 4)"
  mitigation="$(extract_col "$row" 5)"
  owner="$(extract_col "$row" 6)"
  due="$(extract_col "$row" 7)"
  closure_rule="$(extract_col "$row" 8)"

  status=""
  if status="$(status_to_canonical "$status_raw")"; then
    if [[ "$status_raw" == "$status" ]]; then
      pass "edge-case status normalized for '$term': $status"
    else
      fail_check "edge-case status not normalized for '$term': '$status_raw' (use '$status')"
    fi
  else
    fail_check "invalid edge-case status for '$term': '$status_raw' (expected PASS/FAIL/WAIVED)"
  fi

  if [[ -n "$mitigation" && "$mitigation" != "-" ]]; then
    pass "mitigation present for '$term'"
  else
    fail_check "missing mitigation for '$term'"
  fi

  validate_owner "$owner" "edge-case '$term'"

  if [[ "$status" == "PASS" ]]; then
    if [[ "$due" == "-" ]]; then
      pass "PASS row due-date normalized to '-' for '$term'"
    else
      fail_check "PASS row due-date must be '-' for '$term'"
    fi
  elif is_valid_due_utc "$due"; then
    pass "non-PASS row due-date valid for '$term'"
  else
    fail_check "non-PASS row due-date invalid for '$term': '$due' (expected YYYY-MM-DDTHH:MM:SSZ)"
  fi

  if prefix="$(expected_closure_prefix "$status" 2>/dev/null)"; then
    if [[ "$closure_rule" == "$prefix "* ]]; then
      closure_detail="$(trim "${closure_rule#"$prefix"}")"
      if [[ -n "$closure_detail" && "$closure_detail" != "-" ]]; then
        pass "closure rule valid for '$term'"
      else
        fail_check "closure rule missing acceptance detail for '$term'"
      fi
    else
      fail_check "closure rule prefix invalid for '$term': '$closure_rule' (expected '$prefix ...')"
    fi
  else
    fail_check "closure rule check skipped for '$term' due to invalid status"
  fi
done

if rg -n -F '## Remaining Risk Mitigation Plan' "$CHECKLIST" >/dev/null; then
  pass "inventory checklist mitigation section exists"
else
  fail_check "inventory checklist mitigation section missing"
fi

if rg -n -F '| Risk | Mitigation | Owner | Due (UTC) | Exit Signal |' "$CHECKLIST" >/dev/null; then
  pass "inventory checklist mitigation table header present"
else
  fail_check "inventory checklist mitigation table header missing"
fi

if rg -n -F '## Inventory Status' "$CHECKLIST" >/dev/null; then
  pass "inventory status section exists"
else
  fail_check "inventory status section missing"
fi

if rg -n -F '| ID | Area | Status |' "$CHECKLIST" >/dev/null; then
  pass "inventory status table header present"
else
  fail_check "inventory status table header missing"
fi

inventory_rows="$({
  awk '
    /^## Inventory Status/ {in_section=1; next}
    in_section && /^## / {in_section=0}
    in_section && /^\|/ {print}
  ' "$CHECKLIST"
} || true)"

validated_inventory_rows=0
while IFS= read -r row; do
  [[ -z "$row" ]] && continue
  if [[ "$row" == '| ID | Area | Status |' ]]; then
    continue
  fi
  if [[ "$row" == *'|---|---|---|'* ]]; then
    continue
  fi

  inventory_id="$(extract_col "$row" 2)"
  inventory_status="$(extract_col "$row" 4)"
  if [[ "$inventory_status" =~ ^(PASS|FAIL|PARTIAL|WAIVED|CONDITIONAL\ SKIP)(\ \(.+\))?$ ]]; then
    pass "inventory status normalized for '$inventory_id': $inventory_status"
  else
    fail_check "inventory status invalid for '$inventory_id': '$inventory_status' (use canonical status tokens)"
  fi
  validated_inventory_rows=$((validated_inventory_rows + 1))
done <<<"$inventory_rows"

if [[ "$validated_inventory_rows" -gt 0 ]]; then
  pass "validated inventory status rows: $validated_inventory_rows"
else
  fail_check "no inventory status rows were validated"
fi

checklist_rows="$({
  awk '
    /^## Remaining Risk Mitigation Plan/ {in_section=1; next}
    in_section && /^## / {in_section=0}
    in_section && /^\|/ {print}
  ' "$CHECKLIST"
} || true)"

validated_rows=0
while IFS= read -r row; do
  [[ -z "$row" ]] && continue
  if [[ "$row" == '| Risk | Mitigation | Owner | Due (UTC) | Exit Signal |' ]]; then
    continue
  fi
  if [[ "$row" == *'|---|---|---|---|---|'* ]]; then
    continue
  fi

  risk_name="$(extract_col "$row" 2)"
  mitigation="$(extract_col "$row" 3)"
  owner="$(extract_col "$row" 4)"
  due="$(extract_col "$row" 5)"
  exit_signal="$(extract_col "$row" 6)"

  if [[ -n "$risk_name" && "$risk_name" != "-" ]]; then
    pass "checklist risk row present: '$risk_name'"
  else
    fail_check "checklist row missing risk name"
    continue
  fi

  if [[ -n "$mitigation" && "$mitigation" != "-" ]]; then
    pass "checklist mitigation present for '$risk_name'"
  else
    fail_check "checklist mitigation missing for '$risk_name'"
  fi

  validate_owner "$owner" "checklist risk '$risk_name'"

  if is_valid_due_utc "$due"; then
    pass "checklist due-date valid for '$risk_name'"
  else
    fail_check "checklist due-date invalid for '$risk_name': '$due' (expected YYYY-MM-DDTHH:MM:SSZ)"
  fi

  if [[ "$exit_signal" == CLOSE\ WHEN:\ * ]]; then
    exit_detail="$(trim "${exit_signal#CLOSE WHEN:}")"
    if [[ -n "$exit_detail" && "$exit_detail" != "-" ]]; then
      pass "checklist exit signal valid for '$risk_name'"
    else
      fail_check "checklist exit signal detail missing for '$risk_name'"
    fi
  else
    fail_check "checklist exit signal must start with 'CLOSE WHEN:' for '$risk_name'"
  fi

  validated_rows=$((validated_rows + 1))
done <<<"$checklist_rows"

if [[ "$validated_rows" -gt 0 ]]; then
  pass "validated checklist mitigation rows: $validated_rows"
else
  fail_check "no checklist mitigation rows were validated"
fi

exit "$fail"
