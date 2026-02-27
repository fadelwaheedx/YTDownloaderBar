#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0

if ! command -v rg >/dev/null 2>&1; then
  echo "FAIL: ripgrep (rg) is required. Install with: brew install ripgrep"
  exit 1
fi

pass() { echo "PASS: $1"; }
fail_check() { echo "FAIL: $1"; fail=1; }

password_hits="$(
  rg -n \
    -g '*.{md,sh,yml,yaml,toml,json}' \
    -g '!scripts/setup_notary_credentials.sh' \
    -g '!scripts/check_notary_credential_hygiene.sh' \
    -g '!build/**' \
    -g '!xcresults/**' \
    -P '(--password-env\b|--password\b)' "$ROOT_DIR" \
    | rg -v -P '(?i)\b(do\s+not|never)\s+pass\b|unsupported option' \
    || true
)"
if [[ -n "$password_hits" ]]; then
  echo "$password_hits"
  fail_check "forbid executable credential flags (--password/--password-env) outside denylist messages"
else
  pass "forbid executable credential flags (--password/--password-env) outside denylist messages"
fi

if rg -n \
  -g '*.{md,sh,yml,yaml,toml,json}' \
  -g '!scripts/check_notary_credential_hygiene.sh' \
  -P 'notarytool\s+submit.*--password\b' "$ROOT_DIR" >/dev/null; then
  fail_check "forbid notarytool submit with --password"
else
  pass "forbid notarytool submit with --password"
fi

if rg -n -P 'cmd\+\=\(--password\b|log_cmd\+\=\(--password\b|password="\$2"|password_env="\$2"' \
  "$ROOT_DIR/scripts/setup_notary_credentials.sh" >/dev/null; then
  fail_check "forbid executable password flow in setup_notary_credentials.sh"
else
  pass "forbid executable password flow in setup_notary_credentials.sh"
fi

if rg -n \
  -g '*.{md,sh,yml,yaml,toml,json}' \
  -g '!scripts/check_notary_credential_hygiene.sh' \
  -P 'KEYCHAIN_PASSWORD=.*find-generic-password.*-w' "$ROOT_DIR" >/dev/null; then
  fail_check "forbid keychain secret capture into shell vars"
else
  pass "forbid keychain secret capture into shell vars"
fi

exit "$fail"
