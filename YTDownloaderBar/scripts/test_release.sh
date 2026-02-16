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
REQUIRE_SPARKLE_RELEASE_KEYS="${REQUIRE_SPARKLE_RELEASE_KEYS:-0}"
SPARKLE_ENV_FILE="${SPARKLE_ENV_FILE:-$ROOT_DIR/.sparkle.env}"
SPARKLE_APPCAST_URL="${SPARKLE_APPCAST_URL:-}"
SPARKLE_PUBLIC_ED_KEY="${SPARKLE_PUBLIC_ED_KEY:-}"
XCODE_SPARKLE_ARGS=()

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

load_sparkle_release_configuration() {
  if [[ -f "$SPARKLE_ENV_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$SPARKLE_ENV_FILE"
  fi

  if [[ "$BUILD_CONFIGURATION" == "Release" ]]; then
    if [[ -z "${SPARKLE_APPCAST_URL:-}" && -z "${SPARKLE_PUBLIC_ED_KEY:-}" ]]; then
      if [[ "$REQUIRE_SPARKLE_RELEASE_KEYS" == "1" ]]; then
        cat <<EOF >&2
Release configuration requires Sparkle update signing configuration.
Set both SPARKLE_APPCAST_URL and SPARKLE_PUBLIC_ED_KEY, or provide:
  $SPARKLE_ENV_FILE

Template:
  cp "$ROOT_DIR/.sparkle.env.example" "$ROOT_DIR/.sparkle.env"
EOF
        exit 1
      fi
      echo "Warning: running Release checks without Sparkle app update keys (app updates disabled in this build)." >&2
    elif [[ -z "${SPARKLE_APPCAST_URL:-}" || -z "${SPARKLE_PUBLIC_ED_KEY:-}" ]]; then
      echo "SPARKLE_APPCAST_URL and SPARKLE_PUBLIC_ED_KEY must be provided together." >&2
      exit 1
    fi

    if [[ -n "${SPARKLE_APPCAST_URL:-}" && ! "$SPARKLE_APPCAST_URL" =~ ^https:// ]]; then
      echo "SPARKLE_APPCAST_URL must start with https:// for release builds." >&2
      exit 1
    fi

    if [[ -n "${SPARKLE_PUBLIC_ED_KEY:-}" ]] && ! python3 - "$SPARKLE_PUBLIC_ED_KEY" <<'PY'
import base64, sys
key = sys.argv[1].strip()
try:
    raw = base64.b64decode(key, validate=True)
except Exception:
    sys.exit(1)
sys.exit(0 if len(raw) == 32 else 1)
PY
    then
      echo "SPARKLE_PUBLIC_ED_KEY must be valid base64 Ed25519 public key (32 bytes)." >&2
      exit 1
    fi
  fi

  if [[ -n "${SPARKLE_APPCAST_URL:-}" ]]; then
    XCODE_SPARKLE_ARGS+=("SPARKLE_APPCAST_URL=$SPARKLE_APPCAST_URL")
  fi
  if [[ -n "${SPARKLE_PUBLIC_ED_KEY:-}" ]]; then
    XCODE_SPARKLE_ARGS+=("SPARKLE_PUBLIC_ED_KEY=$SPARKLE_PUBLIC_ED_KEY")
  fi
}

load_sparkle_release_configuration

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
  if [[ "$UI_RETRY_ON_TIMEOUT" -eq 1 ]]; then
    if grep -Eq "Timed out while enabling automation mode|Failed to initialize for UI testing|Failed to activate application .*Running Background" "$UI_LOG"; then
      echo "==> UI lane hit known startup/activation flake; retrying once"
    else
      echo "==> UI lane failed; retrying once before aborting"
    fi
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
  "${XCODE_SPARKLE_ARGS[@]}" \
  | tee "$BUILD_LOG"

echo "==> Resolving built app path"
BUILD_SETTINGS="$(xcodebuild \
  -project "$PROJECT_PATH" \
  -scheme "$SCHEME_NAME" \
  -configuration "$BUILD_CONFIGURATION" \
  -destination "$DESTINATION" \
  "${XCODE_SPARKLE_ARGS[@]}" \
  -showBuildSettings)"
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
distribution_channel: $DISTRIBUTION_CHANNEL
require_stapled_notarization: $REQUIRE_STAPLED_NOTARIZATION
sparkle_appcast_url: ${SPARKLE_APPCAST_URL:-unset}
sparkle_public_ed_key_set: $([[ -n "${SPARKLE_PUBLIC_ED_KEY:-}" ]] && echo "yes" || echo "no")
app: $APP_PATH
test_log: $TEST_LOG
unit_log: $UNIT_LOG
ui_log: $UI_LOG
build_log: $BUILD_LOG
release_check_log: $CHECK_LOG
EOF

echo "==> Summary written to $SUMMARY_FILE"
