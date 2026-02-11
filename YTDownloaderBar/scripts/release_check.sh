#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: release_check.sh /path/to/MyApp.app

Environment:
  DISTRIBUTION_CHANNEL=direct|app-store (default: direct)
  REQUIRE_APP_SANDBOX=0|1           (default: auto by channel)
  REQUIRE_STAPLED_NOTARIZATION=0|1  (default: 0)
USAGE
}

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  usage
  exit 0
fi

if [[ $# -ne 1 ]]; then
  usage >&2
  exit 1
fi

APP_PATH=$1
DISTRIBUTION_CHANNEL="${DISTRIBUTION_CHANNEL:-direct}"
REQUIRE_STAPLED_NOTARIZATION="${REQUIRE_STAPLED_NOTARIZATION:-0}"
REQUIRE_APP_SANDBOX="${REQUIRE_APP_SANDBOX:-}"

if [[ -z "$REQUIRE_APP_SANDBOX" ]]; then
  if [[ "$DISTRIBUTION_CHANNEL" == "app-store" ]]; then
    REQUIRE_APP_SANDBOX=1
  else
    REQUIRE_APP_SANDBOX=0
  fi
fi

if [[ ! -d "$APP_PATH" || ${APP_PATH##*.} != "app" ]]; then
  echo "[FAIL] App bundle not found: $APP_PATH"
  exit 1
fi

INFO_PLIST="$APP_PATH/Contents/Info.plist"
if [[ ! -f "$INFO_PLIST" ]]; then
  echo "[FAIL] Missing Info.plist: $INFO_PLIST"
  exit 1
fi

failures=0

pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1"; failures=$((failures + 1)); }

plist_read() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$INFO_PLIST" 2>/dev/null || true
}

CF_BUNDLE_EXECUTABLE=$(plist_read CFBundleExecutable)
if [[ -z "$CF_BUNDLE_EXECUTABLE" ]]; then
  fail "CFBundleExecutable is missing in Info.plist"
else
  pass "Found CFBundleExecutable: $CF_BUNDLE_EXECUTABLE"
fi

BINARY_PATH="$APP_PATH/Contents/MacOS/$CF_BUNDLE_EXECUTABLE"
if [[ ! -f "$BINARY_PATH" ]]; then
  fail "Executable not found at $BINARY_PATH"
fi

if codesign --verify --deep --strict --verbose=2 "$APP_PATH" >/dev/null 2>&1; then
  pass "Code signature verification passed"
else
  fail "Code signature verification failed"
fi

CODESIGN_DETAILS=$(codesign -dvv "$APP_PATH" 2>&1 || true)
if [[ "$CODESIGN_DETAILS" == *"TeamIdentifier="* ]]; then
  pass "TeamIdentifier present"
else
  fail "TeamIdentifier not found in signature metadata"
fi

if [[ "$CODESIGN_DETAILS" == *"flags="*runtime* ]]; then
  pass "Hardened runtime flag detected"
else
  fail "Hardened runtime flag not detected"
fi

ENTITLEMENTS_OUTPUT=$(codesign -d --entitlements :- "$APP_PATH" 2>/dev/null || true)
if [[ -n "$ENTITLEMENTS_OUTPUT" ]]; then
  pass "Entitlements are present"
else
  fail "Entitlements not found or could not be read"
fi

if [[ "$REQUIRE_APP_SANDBOX" == "1" ]]; then
  if [[ "$ENTITLEMENTS_OUTPUT" == *"com.apple.security.app-sandbox"*"<true/>"* ]]; then
    pass "App Sandbox entitlement is enabled"
  else
    fail "App Sandbox entitlement required but not detected as true"
  fi
else
  pass "App Sandbox entitlement check skipped for direct distribution profile"
fi

if [[ -f "$BINARY_PATH" ]]; then
  ARCHS=$(lipo -archs "$BINARY_PATH" 2>/dev/null || true)
  if [[ -z "$ARCHS" ]]; then
    fail "Unable to read binary architectures"
  else
    pass "Binary architectures: $ARCHS"
    if [[ "$ARCHS" == *"arm64"* && "$ARCHS" == *"x86_64"* ]]; then
      pass "Universal binary check passed (arm64 + x86_64)"
    else
      fail "Universal binary check failed (expected arm64 and x86_64)"
    fi
  fi
fi

LSUI_ELEMENT=$(plist_read LSUIElement)
if [[ "$LSUI_ELEMENT" == "true" || "$LSUI_ELEMENT" == "1" ]]; then
  pass "LSUIElement is set to: $LSUI_ELEMENT"
else
  fail "LSUIElement must be true for menu bar agent behavior"
fi

if [[ "$REQUIRE_STAPLED_NOTARIZATION" == "1" ]]; then
  if xcrun stapler validate "$APP_PATH" >/dev/null 2>&1; then
    pass "Stapled notarization ticket is valid"
  else
    fail "Stapled notarization ticket missing or invalid"
  fi

  if xcrun notarytool --help >/dev/null 2>&1; then
    pass "notarytool is available"
  else
    fail "notarytool is unavailable on this machine"
  fi
else
  pass "Notarization ticket validation skipped (REQUIRE_STAPLED_NOTARIZATION=0)"
fi

echo ""
echo "Summary: failures=$failures warnings=0"

if (( failures > 0 )); then
  exit 1
fi

exit 0
