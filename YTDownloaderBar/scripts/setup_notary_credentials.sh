#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Store notarization credentials in Keychain using notarytool.

Usage:
  setup_notary_credentials.sh --profile <name> --apple-id <email> --team-id <team-id> [--password <app-specific-password> | --password-env <name>]
  setup_notary_credentials.sh --profile <name> --key <p8-path> --key-id <id> [--issuer <issuer-id>]

Notes:
  - Best practice is to use --profile and then pass only --keychain-profile to release scripts.
  - If no password flag is provided with Apple ID auth, notarytool prompts securely.
  - Prefer --password-env over --password to avoid shell history exposure.

Options:
  --profile <name>      Keychain profile name (required)
  --apple-id <email>    Apple ID for notarization auth
  --team-id <team-id>   Apple Developer Team ID
  --password <value>    App-specific password (optional)
  --password-env <name> Environment variable containing app-specific password (optional)
  --key <path>          App Store Connect API key (.p8)
  --key-id <id>         App Store Connect API key ID
  --issuer <uuid>       API issuer ID (required for Team API keys)
  --keychain <path>     Optional custom keychain path
  --sync                Sync profile via iCloud Keychain
  --no-validate         Skip remote credential validation
  -h, --help            Show this help
USAGE
}

profile=""
apple_id=""
team_id=""
password=""
password_env=""
key_path=""
key_id=""
issuer=""
keychain=""
sync="NO"
validate_flag="--validate"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile)
      profile="$2"
      shift 2
      ;;
    --apple-id)
      apple_id="$2"
      shift 2
      ;;
    --team-id)
      team_id="$2"
      shift 2
      ;;
    --password)
      password="$2"
      shift 2
      ;;
    --password-env)
      password_env="$2"
      shift 2
      ;;
    --key)
      key_path="$2"
      shift 2
      ;;
    --key-id)
      key_id="$2"
      shift 2
      ;;
    --issuer)
      issuer="$2"
      shift 2
      ;;
    --keychain)
      keychain="$2"
      shift 2
      ;;
    --sync)
      sync="YES"
      shift
      ;;
    --no-validate)
      validate_flag="--no-validate"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage
      exit 1
      ;;
  esac
done

if [[ -z "$profile" ]]; then
  echo "Missing --profile" >&2
  usage
  exit 1
fi

use_apple_creds="NO"
if [[ -n "$apple_id" || -n "$team_id" || -n "$password" || -n "$password_env" ]]; then
  use_apple_creds="YES"
fi

use_api_key="NO"
if [[ -n "$key_path" || -n "$key_id" || -n "$issuer" ]]; then
  use_api_key="YES"
fi

if [[ "$use_apple_creds" == "YES" && "$use_api_key" == "YES" ]]; then
  echo "Use Apple ID credentials or API key credentials, not both." >&2
  exit 1
fi

if [[ "$use_apple_creds" == "NO" && "$use_api_key" == "NO" ]]; then
  echo "Provide either Apple ID credentials or API key credentials." >&2
  usage
  exit 1
fi

cmd=(xcrun notarytool store-credentials "$profile" "$validate_flag")
log_cmd=(xcrun notarytool store-credentials "$profile" "$validate_flag")

if [[ "$use_apple_creds" == "YES" ]]; then
  if [[ -z "$apple_id" || -z "$team_id" ]]; then
    echo "Apple ID mode requires --apple-id and --team-id." >&2
    exit 1
  fi
  if [[ -n "$password" && -n "$password_env" ]]; then
    echo "Use either --password or --password-env, not both." >&2
    exit 1
  fi
  cmd+=(--apple-id "$apple_id" --team-id "$team_id")
  log_cmd+=(--apple-id "$apple_id" --team-id "$team_id")
  if [[ -n "$password" ]]; then
    cmd+=(--password "$password")
    log_cmd+=(--password "<redacted:flag>")
  elif [[ -n "$password_env" ]]; then
    if [[ -z "${!password_env:-}" ]]; then
      echo "Environment variable '$password_env' is empty or unset." >&2
      exit 1
    fi
    cmd+=(--password "${!password_env}")
    log_cmd+=(--password "<redacted:env:$password_env>")
  fi
else
  if [[ -z "$key_path" || -z "$key_id" ]]; then
    echo "API key mode requires --key and --key-id." >&2
    exit 1
  fi
  if [[ ! -f "$key_path" ]]; then
    echo "API key file not found: $key_path" >&2
    exit 1
  fi
  cmd+=(--key "$key_path" --key-id "$key_id")
  log_cmd+=(--key "$key_path" --key-id "$key_id")
  if [[ -n "$issuer" ]]; then
    cmd+=(--issuer "$issuer")
    log_cmd+=(--issuer "$issuer")
  fi
fi

if [[ -n "$keychain" && "$sync" == "YES" ]]; then
  echo "Use either --keychain or --sync, not both." >&2
  exit 1
fi

if [[ -n "$keychain" ]]; then
  cmd+=(--keychain "$keychain")
  log_cmd+=(--keychain "$keychain")
fi

if [[ "$sync" == "YES" ]]; then
  cmd+=(--sync)
  log_cmd+=(--sync)
fi

echo "Storing notary credentials in profile: $profile"
printf ' %q' "${log_cmd[@]}"
echo
"${cmd[@]}"

echo "Stored profile '$profile'."
echo "Use it with: --keychain-profile \"$profile\""
