#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA_PATH="${SPARKLE_TOOLS_DERIVED_DATA_PATH:-/tmp/ytdownloaderbar-sparkle-tools}"
KEYCHAIN_ACCOUNT="${SPARKLE_KEYCHAIN_ACCOUNT:-ytdownloaderbar}"
APPCAST_URL="${SPARKLE_APPCAST_URL:-https://updates.example.com/appcast.xml}"
BUILD_LOG="/tmp/ytdownloaderbar-sparkle-generate-keys.log"
SPARKLE_PROJECT="$(ls -td "$HOME"/Library/Developer/Xcode/DerivedData/*/SourcePackages/checkouts/Sparkle/Sparkle.xcodeproj 2>/dev/null | head -n 1 || true)"
if [[ -z "${SPARKLE_PROJECT}" ]]; then
  echo "Sparkle checkout was not found in DerivedData."
  echo "Run package resolution first:"
  echo "  cd \"${PROJECT_ROOT}\" && xcodebuild -resolvePackageDependencies -project \"YTDownloaderBar.xcodeproj\" -scheme YTDownloaderBar"
  exit 1
fi

echo "Building Sparkle generate_keys tool from:"
echo "  ${SPARKLE_PROJECT}"

xcodebuild \
  -project "${SPARKLE_PROJECT}" \
  -scheme generate_keys \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath "${DERIVED_DATA_PATH}" \
  build >"${BUILD_LOG}" 2>&1

GENERATE_KEYS_TOOL="${DERIVED_DATA_PATH}/Build/Products/Release/generate_keys"
if [[ ! -x "${GENERATE_KEYS_TOOL}" ]]; then
  echo "Failed to locate generate_keys at ${GENERATE_KEYS_TOOL}"
  echo "See build log: ${BUILD_LOG}"
  exit 1
fi

KEY_OUTPUT="$("${GENERATE_KEYS_TOOL}" --account "${KEYCHAIN_ACCOUNT}" -p 2>/dev/null || "${GENERATE_KEYS_TOOL}" --account "${KEYCHAIN_ACCOUNT}")"
PUBLIC_KEY="$(printf "%s\n" "${KEY_OUTPUT}" | sed -n 's/.*<string>\(.*\)<\/string>.*/\1/p' | tail -n 1)"
if [[ -z "${PUBLIC_KEY}" ]]; then
  PUBLIC_KEY="$(printf "%s\n" "${KEY_OUTPUT}" \
    | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' \
    | grep -E '^[A-Za-z0-9+/]{43}=$|^[A-Za-z0-9+/]{44}$' \
    | head -n 1 || true)"
fi

if [[ -z "${PUBLIC_KEY}" ]]; then
  echo "Failed to parse SUPublicEDKey from generate_keys output:"
  printf "%s\n" "${KEY_OUTPUT}"
  exit 1
fi

cat <<EOF
Sparkle EdDSA key is ready.

Keychain account:
  ${KEYCHAIN_ACCOUNT}

SUPublicEDKey:
  ${PUBLIC_KEY}

Use these overrides in your release build:
  SPARKLE_PUBLIC_ED_KEY='${PUBLIC_KEY}'
  SPARKLE_APPCAST_URL='${APPCAST_URL}'

Example:
  cd "${PROJECT_ROOT}" && xcodebuild -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -configuration Release SPARKLE_PUBLIC_ED_KEY='${PUBLIC_KEY}' SPARKLE_APPCAST_URL='${APPCAST_URL}' build

To transfer signing capability to another machine, export private key:
  ${GENERATE_KEYS_TOOL} --account "${KEYCHAIN_ACCOUNT}" -x "\$HOME/.sparkle/${KEYCHAIN_ACCOUNT}.private"

Optional local release env file:
  cp "${PROJECT_ROOT}/.sparkle.env.example" "${PROJECT_ROOT}/.sparkle.env"
  sed -i '' "s#^SPARKLE_APPCAST_URL=.*#SPARKLE_APPCAST_URL='${APPCAST_URL}'#" "${PROJECT_ROOT}/.sparkle.env"
  sed -i '' "s#^SPARKLE_PUBLIC_ED_KEY=.*#SPARKLE_PUBLIC_ED_KEY='${PUBLIC_KEY}'#" "${PROJECT_ROOT}/.sparkle.env"
EOF
