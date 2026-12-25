#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_line_endings.sh
#
# Scripts and docs must use LF. A CR byte breaks Bash ("$'\r': command not
# found") and is easy to introduce when editing on Windows before the folder
# is a Git repository (.gitattributes only applies once Git is involved).
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

cr=$'\r'
bad=()

while IFS= read -r -d '' f; do
    if grep -q "$cr" "$f" 2>/dev/null; then
        bad+=("${f#"$ROOT"/}")
    fi
done < <(find "$ROOT" \
    \( -path "$ROOT/.git" -o -path "$ROOT/node_modules" \) -prune -o \
    -type f \( -name '*.sh' -o -name '*.md' -o -name '*.conf' -o -name '*.yml' \
        -o -name '*.txt' -o -path "$ROOT/bin/*" \) -print0)

if ((${#bad[@]} > 0)); then
    echo "FAIL: files with CRLF line endings:" >&2
    printf '  %s\n' "${bad[@]}" >&2
    echo "Fix: sed -i 's/\\r\$//' <file>   (see docs/troubleshooting.md)" >&2
    exit 1
fi

echo "OK: no CRLF line endings"
