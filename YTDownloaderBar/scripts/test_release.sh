#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_PATH="${PROJECT_PATH:-$ROOT_DIR/YTDownloaderBar.xcodeproj}"
SCHEME_NAME="${SCHEME_NAME:-YTDownloaderBar}"
DESTINATION="${DESTINATION:-platform=macOS}"
RELEASE_CHECK_SCRIPT="${RELEASE_CHECK_SCRIPT:-$ROOT_DIR/scripts/release_check.sh}"
UI_RETRY_ON_TIMEOUT="${UI_RETRY_ON_TIMEOUT:-1}"
BUILD_CONFIGURATION="${BUILD_CONFIGURATION:-Release}"
DISTRIBUTION_CHANNEL="${DISTRIBUTION_CHANNEL:-direct}"
REQUIRE_STAPLED_NOTARIZATION="${REQUIRE_STAPLED_NOTARIZATION:-0}"

TIMESTAMP="$(date -u +"%Y%m%dT%H%M%SZ")"
RESULTS_DIR="$ROOT_DIR/xcresults"
mkdir -p "$RESULTS_DIR"

TEST_LOG="$RESULTS_DIR/test-release-tests-$TIMESTAMP.log"
UNIT_LOG="$RESULTS_DIR/test-release-unit-$TIMESTAMP.log"
UI_LOG="$RESULTS_DIR/test-release-ui-$TIMESTAMP.log"
BUILD_LOG="$RESULTS_DIR/test-release-build-$TIMESTAMP.log"
CHECK_LOG="$RESULTS_DIR/test-release-release-check-$TIMESTAMP.log"
SUMMARY_FILE="$RESULTS_DIR/test-release-summary-$TIMESTAMP.txt"

run_xcode_test() {
  local log_file="$1"
  shift

  set +e
  xcodebuild "$@" 2>&1 | tee "$log_file"
  local status=${PIPESTATUS[0]}
  set -e

  return "$status"
}

echo "==> Running unit/integration suite"
run_xcode_test "$UNIT_LOG" test \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME_NAME" \
  -destination "$DESTINATION" \
  -only-testing:YTDownloaderBarTests

echo "==> Running UI suite"
set +e
run_xcode_test "$UI_LOG" test \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME_NAME" \
  -destination "$DESTINATION" \
  -only-testing:YTDownloaderBarUITests
UI_STATUS=$?
set -e

if [[ "$UI_STATUS" -ne 0 ]]; then
  if [[ "$UI_RETRY_ON_TIMEOUT" -eq 1 ]] && grep -Eq "Timed out while enabling automation mode|Failed to initialize for UI testing|Failed to activate application .*Running Background" "$UI_LOG"; then
    echo "==> UI lane hit known startup/activation flake; retrying once"
    set +e
    run_xcode_test "$UI_LOG" test \
      -project "$PROJECT_PATH" \
      -scheme "$SCHEME_NAME" \
      -destination "$DESTINATION" \
      -only-testing:YTDownloaderBarUITests
    UI_STATUS=$?
    set -e
  fi
fi

if [[ "$UI_STATUS" -ne 0 ]]; then
  echo "UI suite failed. See $UI_LOG" >&2
  exit "$UI_STATUS"
fi

cat "$UNIT_LOG" "$UI_LOG" > "$TEST_LOG"

echo "==> Building app artifact"
xcodebuild build \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME_NAME" \
  -configuration "$BUILD_CONFIGURATION" \
  -destination "$DESTINATION" \
  | tee "$BUILD_LOG"

echo "==> Resolving built app path"
BUILD_SETTINGS="$(xcodebuild -project "$PROJECT_PATH" -scheme "$SCHEME_NAME" -configuration "$BUILD_CONFIGURATION" -destination "$DESTINATION" -showBuildSettings)"
TARGET_BUILD_DIR="$(echo "$BUILD_SETTINGS" | awk -F' = ' '/TARGET_BUILD_DIR = / {print $2; exit}')"
FULL_PRODUCT_NAME="$(echo "$BUILD_SETTINGS" | awk -F' = ' '/FULL_PRODUCT_NAME = / {print $2; exit}')"
APP_PATH="$TARGET_BUILD_DIR/$FULL_PRODUCT_NAME"

if [[ ! -d "$APP_PATH" ]]; then
  APP_PATH="$(find "$HOME/Library/Developer/Xcode/DerivedData" -type d -name "YT Downloader.app" -print | tail -n 1)"
fi

if [[ -z "${APP_PATH:-}" || ! -d "$APP_PATH" ]]; then
  echo "Could not locate built app artifact." >&2
  exit 1
fi

if [[ ! -x "$RELEASE_CHECK_SCRIPT" ]]; then
  echo "Release check script not found or not executable: $RELEASE_CHECK_SCRIPT" >&2
  exit 1
fi

echo "==> Running macOS release checks"
DISTRIBUTION_CHANNEL="$DISTRIBUTION_CHANNEL" \
REQUIRE_STAPLED_NOTARIZATION="$REQUIRE_STAPLED_NOTARIZATION" \
"$RELEASE_CHECK_SCRIPT" "$APP_PATH" | tee "$CHECK_LOG"

cat > "$SUMMARY_FILE" <<EOF
test-release completed: $TIMESTAMP
project: $PROJECT_PATH
scheme: $SCHEME_NAME
destination: $DESTINATION
build_configuration: $BUILD_CONFIGURATION
app: $APP_PATH
test_log: $TEST_LOG
unit_log: $UNIT_LOG
ui_log: $UI_LOG
build_log: $BUILD_LOG
release_check_log: $CHECK_LOG
EOF

echo "==> Summary written to $SUMMARY_FILE"
