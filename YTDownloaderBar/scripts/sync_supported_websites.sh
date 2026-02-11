#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE_URL="https://raw.githubusercontent.com/yt-dlp/yt-dlp/master/supportedsites.md"
OUTPUT_PATH="$ROOT_DIR/docs/supported-websites.txt"
TMP_FILE="$(mktemp)"
trap 'rm -f "$TMP_FILE"' EXIT

curl -fsSL "$SOURCE_URL" -o "$TMP_FILE"

python3 - "$TMP_FILE" "$OUTPUT_PATH" <<'PY'
import re
import sys
from pathlib import Path

source_path = Path(sys.argv[1])
output_path = Path(sys.argv[2])

entries = []
pattern = re.compile(r"^\s*- \*\*(.+?)\*\*(?::\s*(.*))?$")

for line in source_path.read_text(encoding="utf-8").splitlines():
    match = pattern.match(line)
    if not match:
        continue
    name = match.group(1).replace("\u200b", "")
    details = (match.group(2) or "")
    if re.search(r"currently\s+broken", details, flags=re.IGNORECASE):
        name += " (CURRENTLY BROKEN)"
    entries.append(name)

output_path.write_text("\n".join(entries) + "\n", encoding="utf-8")
print(f"wrote {len(entries)} entries to {output_path}")
PY

wc -l "$OUTPUT_PATH"
