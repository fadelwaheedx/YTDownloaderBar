#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARTIFACT_DIR="${ARTIFACT_DIR:-$ROOT_DIR/artifacts/live-data/drift}"
mkdir -p "$ARTIFACT_DIR"

YTDLP_BIN="${YTDLP_BIN:-$(command -v yt-dlp || true)}"
if [[ -z "$YTDLP_BIN" ]]; then
  echo "yt-dlp binary not found in PATH. Set YTDLP_BIN=/absolute/path/to/yt-dlp" >&2
  exit 1
fi

TIMESTAMP="$(date -u +"%Y%m%dT%H%M%SZ")"
JSON_OUT="$ARTIFACT_DIR/real-url-drift-$TIMESTAMP.json"
REPORT_OUT="$ARTIFACT_DIR/real-url-drift-$TIMESTAMP.md"
LATEST_JSON="$ARTIFACT_DIR/latest-real-url-drift.json"
LATEST_REPORT="$ARTIFACT_DIR/latest-real-url-drift.md"

python3 - "$YTDLP_BIN" "$JSON_OUT" "$REPORT_OUT" "$LATEST_JSON" <<'PY'
import datetime as dt
import json
import pathlib
import subprocess
import sys
from urllib.parse import urlparse

ytdlp_bin = sys.argv[1]
json_out = pathlib.Path(sys.argv[2])
report_out = pathlib.Path(sys.argv[3])
latest_json = pathlib.Path(sys.argv[4])

cases = [
    ("youtube-watch", "https://www.youtube.com/watch?v=jNQXAC9IVRw"),
    ("samplelib-mp4", "https://download.samplelib.com/mp4/sample-5s.mp4"),
    ("vimeo-watch", "https://vimeo.com/76979871"),
    ("dailymotion-watch", "https://www.dailymotion.com/video/x84sh87"),
]

def redact_url(url: str) -> str:
    parsed = urlparse(url)
    return f"{parsed.scheme}://{parsed.netloc}{parsed.path}"

def run_probe(label: str, url: str) -> dict:
    cmd = [
        ytdlp_bin,
        "--dump-single-json",
        "--skip-download",
        "--no-color",
        "--no-warnings",
        "--",
        url,
    ]
    started = dt.datetime.now(dt.timezone.utc)
    try:
        proc = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=180,
            check=False,
        )
    except subprocess.TimeoutExpired as exc:
        return {
            "label": label,
            "url_redacted": redact_url(url),
            "status": "timeout",
            "exit_code": None,
            "duration_seconds": 180,
            "extractor_key": None,
            "domain": urlparse(url).netloc.lower(),
            "is_live": None,
            "playlist_count": None,
            "error": f"timeout after 180s ({exc.__class__.__name__})",
        }

    ended = dt.datetime.now(dt.timezone.utc)
    duration = max(0.0, (ended - started).total_seconds())
    stderr_text = (proc.stderr or "").strip()
    stdout_text = (proc.stdout or "").strip()

    if proc.returncode != 0:
        error_line = next((line for line in stderr_text.splitlines() if line.strip()), "")[:240]
        return {
            "label": label,
            "url_redacted": redact_url(url),
            "status": "fail",
            "exit_code": proc.returncode,
            "duration_seconds": duration,
            "extractor_key": None,
            "domain": urlparse(url).netloc.lower(),
            "is_live": None,
            "playlist_count": None,
            "error": error_line or "non-zero exit with empty stderr",
        }

    payload = None
    for line in reversed(stdout_text.splitlines()):
        line = line.strip()
        if not line:
            continue
        try:
            payload = json.loads(line)
            break
        except Exception:
            continue
    if not isinstance(payload, dict):
        return {
            "label": label,
            "url_redacted": redact_url(url),
            "status": "fail",
            "exit_code": proc.returncode,
            "duration_seconds": duration,
            "extractor_key": None,
            "domain": urlparse(url).netloc.lower(),
            "is_live": None,
            "playlist_count": None,
            "error": "successful exit but JSON payload was not parseable",
        }

    extractor_key = payload.get("extractor_key")
    domain = (
        payload.get("webpage_url_domain")
        or payload.get("webpage_url_basename")
        or urlparse(url).netloc.lower()
    )
    playlist_count = payload.get("playlist_count")
    is_live = payload.get("is_live")
    return {
        "label": label,
        "url_redacted": redact_url(url),
        "status": "pass",
        "exit_code": proc.returncode,
        "duration_seconds": duration,
        "extractor_key": extractor_key,
        "domain": str(domain).lower() if domain else None,
        "is_live": bool(is_live) if isinstance(is_live, bool) else is_live,
        "playlist_count": playlist_count if isinstance(playlist_count, int) else None,
        "error": None,
    }

version_proc = subprocess.run(
    [ytdlp_bin, "--version"],
    capture_output=True,
    text=True,
    check=False,
)
ytdlp_version = (version_proc.stdout or "").strip().splitlines()[0] if version_proc.stdout else "unknown"

results = [run_probe(label, url) for label, url in cases]
now_utc = dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")

previous = None
if latest_json.exists():
    try:
        previous = json.loads(latest_json.read_text())
    except Exception:
        previous = None

previous_by_label = {}
if isinstance(previous, dict):
    for row in previous.get("results", []):
        if isinstance(row, dict) and row.get("label"):
            previous_by_label[row["label"]] = row

drift = []
for row in results:
    prior = previous_by_label.get(row["label"])
    if not prior:
        drift.append({"label": row["label"], "change": "new-case", "previous": None, "current": row})
        continue
    if prior.get("status") != row.get("status"):
        drift.append(
            {
                "label": row["label"],
                "change": "status-change",
                "previous_status": prior.get("status"),
                "current_status": row.get("status"),
            }
        )
    if prior.get("extractor_key") != row.get("extractor_key"):
        drift.append(
            {
                "label": row["label"],
                "change": "extractor-change",
                "previous_extractor": prior.get("extractor_key"),
                "current_extractor": row.get("extractor_key"),
            }
        )
    if prior.get("domain") != row.get("domain"):
        drift.append(
            {
                "label": row["label"],
                "change": "domain-change",
                "previous_domain": prior.get("domain"),
                "current_domain": row.get("domain"),
            }
        )

failed = [row for row in results if row["status"] != "pass"]
decision = "PASS" if not failed and not drift else "WAIVED"
decision_reason = "all probes passed with no extractor/domain drift" if decision == "PASS" else "failures or drift detected; release sign-off required"

payload = {
    "timestamp_utc": now_utc,
    "yt_dlp_bin": ytdlp_bin,
    "yt_dlp_version": ytdlp_version,
    "decision": decision,
    "decision_reason": decision_reason,
    "results": results,
    "drift": drift,
}
json_out.write_text(json.dumps(payload, indent=2, sort_keys=True) + "\n")

lines = []
lines.append(f"# Real-URL Drift Lane ({now_utc})")
lines.append("")
lines.append(f"- yt-dlp binary: `{ytdlp_bin}`")
lines.append(f"- yt-dlp version: `{ytdlp_version}`")
lines.append(f"- Decision: **{decision}**")
lines.append(f"- Reason: {decision_reason}")
lines.append("")
lines.append("## Probe Results")
lines.append("")
lines.append("| Label | URL (redacted) | Status | Extractor | Domain | Duration (s) | Error |")
lines.append("|---|---|---|---|---|---:|---|")
for row in results:
    lines.append(
        "| {label} | `{url}` | {status} | `{extractor}` | `{domain}` | {duration:.2f} | {error} |".format(
            label=row["label"],
            url=row["url_redacted"],
            status=row["status"].upper(),
            extractor=row.get("extractor_key") or "-",
            domain=row.get("domain") or "-",
            duration=row["duration_seconds"],
            error=(row.get("error") or "-").replace("|", "\\|"),
        )
    )
lines.append("")
lines.append("## Drift Delta")
lines.append("")
if drift:
    for entry in drift:
        lines.append(f"- `{entry['label']}`: `{entry['change']}` -> `{json.dumps(entry, sort_keys=True)}`")
else:
    lines.append("- No extractor/domain/status drift compared to previous recorded lane.")
lines.append("")
lines.append("## Closure Decision")
lines.append("")
lines.append(
    f"- PASS/WAIVED decision for release gate: **{decision}** (artifact JSON: `{json_out}`)"
)
report_out.write_text("\n".join(lines) + "\n")
PY

cp "$JSON_OUT" "$LATEST_JSON"
cp "$REPORT_OUT" "$LATEST_REPORT"

echo "Real-URL drift lane complete."
echo "JSON artifact: $JSON_OUT"
echo "Report artifact: $REPORT_OUT"
