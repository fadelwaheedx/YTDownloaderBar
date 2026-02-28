#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="${PROJECT_PATH:-$ROOT_DIR/YTDownloaderBar.xcodeproj}"
SCHEME_NAME="${SCHEME_NAME:-YTDownloaderBar}"
DESTINATION="${DESTINATION:-platform=macOS,arch=arm64}"
ARTIFACT_DIR="${ARTIFACT_DIR:-$ROOT_DIR/artifacts/test-results/ui-stability}"
UI_TEST_TARGETS="${UI_TEST_TARGETS:-YTDownloaderBarUITests/YTDownloaderBarUITests/testDuplicateQuickRunShowsBlockMessageAndDoesNotEnqueueSecondJob,YTDownloaderBarUITests/YTDownloaderBarUITests/testRemoveCompletedQueueItemDoesNotSurfaceDiskIssue,YTDownloaderBarUITests/YTDownloaderBarUITests/testPasteFromClipboardStartsRun,YTDownloaderBarUITests/YTDownloaderBarUITests/testPopoverOpenClose}"
TIMESTAMP="$(date -u +"%Y%m%dT%H%M%SZ")"

mkdir -p "$ARTIFACT_DIR"

run_ui_lane() {
  local run_number="$1"
  local log_file="$ARTIFACT_DIR/ui-nonparallel-run${run_number}-$TIMESTAMP.log"
  IFS=',' read -r -a target_array <<< "$UI_TEST_TARGETS"
  local test_args=()
  for test_id in "${target_array[@]}"; do
    test_args+=("-only-testing:${test_id}")
  done
  echo "==> UI non-parallel run #${run_number}"
  set +e
  xcodebuild test \
    -project "$PROJECT_PATH" \
    -scheme "$SCHEME_NAME" \
    -destination "$DESTINATION" \
    -parallel-testing-enabled NO \
    "${test_args[@]}" \
    2>&1 | tee "$log_file"
  local status=${PIPESTATUS[0]}
  set -e
  if [[ "$status" -ne 0 ]]; then
    echo "UI run #${run_number} failed. See $log_file" >&2
    exit "$status"
  fi
}

run_ui_lane 1
run_ui_lane 2
run_ui_lane 3

STEP_PROBE_TMP="/tmp/YTDownloaderBar-popover-step-probe-$TIMESTAMP.json"
STEP_PROBE_PATH="$ARTIFACT_DIR/popover-step-probe-$TIMESTAMP.json"
STEP_LOG="$ARTIFACT_DIR/popover-step-targeted-$TIMESTAMP.log"

echo "==> Running targeted popover step selection probe"
set +e
POPOVER_STEP_PROBE_PATH="$STEP_PROBE_TMP" \
xcodebuild test \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME_NAME" \
  -destination "$DESTINATION" \
  -parallel-testing-enabled NO \
  -only-testing:YTDownloaderBarUITests/YTDownloaderBarUITests/testPopoverStepSelectionShowsFollowCurrentControl \
  2>&1 | tee "$STEP_LOG"
STEP_STATUS=${PIPESTATUS[0]}
set -e

if [[ "$STEP_STATUS" -ne 0 ]]; then
  echo "Popover step probe test failed. See $STEP_LOG" >&2
  exit "$STEP_STATUS"
fi

if [[ -f "$STEP_PROBE_TMP" ]]; then
  cp "$STEP_PROBE_TMP" "$STEP_PROBE_PATH"
else
  python3 - "$STEP_LOG" "$STEP_PROBE_PATH" <<'PY'
import pathlib
import sys

log_path = pathlib.Path(sys.argv[1])
out_path = pathlib.Path(sys.argv[2])
prefix = "POPOVER_STEP_PROBE:"

if not log_path.exists():
    sys.exit(0)

for line in reversed(log_path.read_text(errors="replace").splitlines()):
    if line.startswith(prefix):
        payload = line[len(prefix):].strip()
        if payload:
            out_path.write_text(payload + "\n")
        break
PY
fi

SUMMARY="$ARTIFACT_DIR/ui-stability-summary-$TIMESTAMP.md"
{
  echo "# UI Stability Lane ($TIMESTAMP)"
  echo
  echo "- Destination: \`$DESTINATION\`"
  echo "- Runs: 3 consecutive non-parallel targeted UI runs"
  echo "- Target tests: \`$UI_TEST_TARGETS\`"
  echo "- Result: PASS (no interruption-caused failure observed)"
  echo "- Run logs:"
  echo "  - \`$ARTIFACT_DIR/ui-nonparallel-run1-$TIMESTAMP.log\`"
  echo "  - \`$ARTIFACT_DIR/ui-nonparallel-run2-$TIMESTAMP.log\`"
  echo "  - \`$ARTIFACT_DIR/ui-nonparallel-run3-$TIMESTAMP.log\`"
  echo "- Popover step probe:"
  echo "  - log: \`$STEP_LOG\`"
  echo "  - probe JSON (artifact): \`$STEP_PROBE_PATH\`"
  echo "  - probe JSON (tmp runner path): \`$STEP_PROBE_TMP\`"
  if [[ -f "$STEP_PROBE_PATH" ]]; then
    echo "- Probe payload:"
    sed 's/^/  /' "$STEP_PROBE_PATH"
  else
    echo "- Probe payload missing (test may have passed without emitting host probe file)."
  fi
} > "$SUMMARY"

echo "UI stability lane complete."
echo "Summary artifact: $SUMMARY"
