#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/maintenance/test_maintenance.sh
#
# c2 maintenance gc / fsck / prune / repository-size. Real c2.sh, isolated
# config, throwaway repo. Local only.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""
ERR=""
RC=0

c2_test_setup
trap c2_test_teardown EXIT
SB="$C2_TEST_SANDBOX"
REPO="$SB/repo"
c2_test_make_repo "$REPO"
# a little history so there are objects to look at
printf 'data\n' > "$REPO/big.txt"; git -C "$REPO" add big.txt; git -C "$REPO" commit -q -m "add big"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        echo "      stdout: ${OUT:0:300}" >&2
        echo "      stderr: ${ERR:0:300}" >&2
        _fail=$((_fail + 1))
    fi
}
run() {
    RC=0; OUT=""; ERR=""
    local errfile="$SB/stderr.$$"
    OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}
is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }

# =====================  fsck  ================================================
run maintenance fsck
ok "fsck exits 0" is "$RC" 0
ok "fsck reports healthy" has "$OUT$ERR" "No problems found"
run maintenance fsck --full
ok "fsck --full exits 0" is "$RC" 0
run maintenance fsck bogus
ok "fsck unexpected arg exits 2" is "$RC" 2

# =====================  repository-size  =====================================
run maintenance repository-size
ok "repository-size exits 0" is "$RC" 0
ok "repository-size shows on-disk size" has "$OUT$ERR" "On-disk size"
ok "repository-size lists largest files" has "$OUT$ERR" "Largest files"
run maintenance repository-size -n 3
ok "repository-size -n exits 0" is "$RC" 0
run maintenance repository-size -n 0
ok "repository-size -n 0 exits 2" is "$RC" 2

# bare group defaults to repository-size
run maintenance
ok "bare 'c2 maintenance' defaults to repository-size (exit 0)" is "$RC" 0

# =====================  gc  ==================================================
run maintenance gc
ok "plain gc exits 0 (no confirm needed)" is "$RC" 0
ok "plain gc reports compaction" has "$OUT$ERR" "compacted"

run maintenance gc --aggressive
ok "gc --aggressive without --yes: cancelled (7)" is "$RC" 7
run --dry-run maintenance gc --aggressive
ok "gc --aggressive dry-run exits 0" is "$RC" 0
run --yes maintenance gc --aggressive
ok "gc --aggressive with --yes exits 0" is "$RC" 0
run --yes maintenance gc --prune-now
ok "gc --prune-now with --yes exits 0" is "$RC" 0

# =====================  prune  ===============================================
run maintenance prune
ok "prune without --yes: cancelled (7)" is "$RC" 7
run --dry-run maintenance prune
ok "prune dry-run exits 0" is "$RC" 0
run --yes maintenance prune
ok "prune with --yes exits 0" is "$RC" 0

run maintenance prune --reflog
ok "prune --reflog without typed-yes: cancelled (7)" is "$RC" 7
run --yes maintenance prune --reflog
ok "prune --reflog with --yes exits 0" is "$RC" 0

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
