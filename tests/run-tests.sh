#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/run-tests.sh
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
passed=0
failed=0
skipped=0

while IFS= read -r -d '' f; do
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
done < <(find "$ROOT/tests" -name 'test_*.sh' -print0 | sort -z)

echo "Suites passed: $passed  skipped: $skipped  failed: $failed"
[[ "$failed" -eq 0 ]]
