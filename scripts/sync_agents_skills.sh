#!/usr/bin/env bash
set -euo pipefail

workspace_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
agents_file=${1:-"$workspace_root/AGENTS.md"}
skills_root=${2:-"${CODEX_HOME:-$HOME/.codex}/skills"}

start_marker='<!-- SKILLS-AUTO:START -->'
end_marker='<!-- SKILLS-AUTO:END -->'

if [[ ! -f "$agents_file" ]]; then
  echo "AGENTS file not found: $agents_file" >&2
  exit 1
fi

if [[ ! -d "$skills_root" ]]; then
  echo "Skills root not found: $skills_root" >&2
  exit 1
fi

if ! grep -Fq "$start_marker" "$agents_file"; then
  echo "Missing start marker in $agents_file: $start_marker" >&2
  exit 1
fi

if ! grep -Fq "$end_marker" "$agents_file"; then
  echo "Missing end marker in $agents_file: $end_marker" >&2
  exit 1
fi

tmp_list=$(mktemp)
tmp_out=$(mktemp)

cleanup() {
  rm -f "$tmp_list" "$tmp_out"
}
trap cleanup EXIT

while IFS= read -r skill_md; do
  name=$(sed -n 's/^name:[[:space:]]*//p' "$skill_md" | head -n1 | sed 's/^"//; s/"$//')
  description=$(sed -n 's/^description:[[:space:]]*//p' "$skill_md" | head -n1 | sed 's/^"//; s/"$//')

  if [[ -z "$name" || -z "$description" ]]; then
    continue
  fi

  printf -- '- %s: %s (file: %s)\n' "$name" "$description" "$skill_md" >> "$tmp_list"
done < <(find "$skills_root" -type f -name 'SKILL.md' | sort)

awk -v start="$start_marker" -v end="$end_marker" -v list_file="$tmp_list" '
$0 == start {
  print
  while ((getline line < list_file) > 0) {
    print line
  }
  in_block = 1
  next
}
$0 == end {
  in_block = 0
  print
  next
}
!in_block {
  print
}
' "$agents_file" > "$tmp_out"

mv "$tmp_out" "$agents_file"
echo "Updated skills list in $agents_file"
