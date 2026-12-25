#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/commits/test_commits_readonly.sh
#
# c2 show / c2 commits history. Real c2.sh, isolated config, throwaway repo.
# Read-only; no network.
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
G() { git -C "$REPO" "$@"; }

printf 'one\n' > "$REPO/a.txt"; G add a.txt; G -c user.name='Sam' -c user.email='s@x' commit -q -m "add a feature"
printf 'two\n' > "$REPO/b.txt"; G add b.txt; G commit -q -m "add b thing"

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
nlines() { printf '%s' "$1" | grep -c . || true; }

# =====================  show  ================================================
run show
ok "show exits 0" is "$RC" 0
ok "show (default HEAD) shows the latest commit" has "$OUT" "add b thing"

run show HEAD~1
ok "show REF exits 0" is "$RC" 0
ok "show REF shows that commit" has "$OUT" "add a feature"

run show HEAD --stat
ok "show --stat exits 0" is "$RC" 0
ok "show --stat lists the changed file" has "$OUT" "b.txt"

run show nope-ref
ok "show unknown ref exits 4" is "$RC" 4

# =====================  commits history  =====================================
run commits history
ok "commits history exits 0" is "$RC" 0
ok "history shows subjects" has "$OUT" "add b thing"

run commits history -n 1
ok "history -n 1 exits 0" is "$RC" 0
ok "history -n 1 shows exactly one line" is "$(nlines "$OUT")" "1"

run commits history -n 0
ok "history -n 0 (not positive) exits 2" is "$RC" 2

run commits history nope-ref
ok "history unknown ref exits 4" is "$RC" 4

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
