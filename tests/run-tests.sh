#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/run-tests.sh
#
# Runs every test file. "run-tests.sh 2/6" runs the second of six parts, so that
# CI can run the parts at the same time.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
passed=0
failed=0
skipped=0

part=1
parts=1
if (($# > 0)); then
    if [[ ! "$1" =~ ^([1-9][0-9]?)/([1-9][0-9]?)$ ]] || ((BASH_REMATCH[1] > BASH_REMATCH[2])); then
        echo "Usage: run-tests.sh [PART/PARTS]   for example: run-tests.sh 2/6" >&2
        exit 2
    fi
    part="${BASH_REMATCH[1]}"
    parts="${BASH_REMATCH[2]}"
fi
count=0

while IFS= read -r -d '' f; do
    count=$((count + 1))
    if (((count - 1) % parts != part - 1)); then continue; fi
    if [[ "$f" == *integration* && "${RUN_INTEGRATION:-0}" != 1 ]]; then
        continue
    fi
    if grep -qE '^[[:space:]]*#?[[:space:]]*C2_TEST_SKIP' "$f" 2>/dev/null; then
        echo "SKIP: $f (C2_TEST_SKIP)"
        skipped=$((skipped + 1))
        continue
    fi
    echo "==> $f"
    if bash --norc --noprofile "$f"; then
        passed=$((passed + 1))
    else
        failed=$((failed + 1))
        echo "FAILED: $f" >&2
    fi
done < <(find "$ROOT/tests" -name 'test_*.sh' -print0 | LC_ALL=C sort -z)

echo "Suites passed: $passed  skipped: $skipped  failed: $failed"
[[ "$failed" -eq 0 ]]
