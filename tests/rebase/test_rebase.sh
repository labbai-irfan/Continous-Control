#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/rebase/test_rebase.sh
#
# c2 rebase / rebase continue / skip / abort. Real c2.sh, isolated config,
# throwaway repo. Local only (published path uses a local bare remote).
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
in_rebase() { [[ -d "$REPO/.git/rebase-merge" || -d "$REPO/.git/rebase-apply" ]]; }
not_in_rebase() { [[ ! -d "$REPO/.git/rebase-merge" && ! -d "$REPO/.git/rebase-apply" ]]; }

# =====================  clean rebase  ========================================
G switch -q -c feature main
printf 'f1\n' > "$REPO/f1.txt"; G add f1.txt; G commit -q -m "f1"
G switch -q main
printf 'm1\n' > "$REPO/m1.txt"; G add m1.txt; G commit -q -m "m1"
G switch -q feature

run rebase
ok "rebase without an upstream exits 2" is "$RC" 2
run rebase nope-upstream
ok "rebase unknown upstream exits 4" is "$RC" 4

run --dry-run rebase main
ok "rebase dry-run exits 0" is "$RC" 0
ok "rebase dry-run did not rebase" bash -c '[[ ! -e "'"$REPO"'/m1.txt" ]]'

feature_before="$(G rev-parse HEAD)"
run rebase main
ok "rebase without --yes or a terminal: cancelled (7)" is "$RC" 7
ok "rebase cancelled left the branch unchanged" is "$(G rev-parse HEAD)" "$feature_before"

run --yes rebase main
ok "clean rebase exits 0" is "$RC" 0
ok "rebase brought the upstream commit" bash -c '[[ -e "'"$REPO"'/m1.txt" ]]'
ok "rebase kept the branch's own commit" bash -c '[[ -e "'"$REPO"'/f1.txt" ]]'

# =====================  nothing to rebase  ===================================
G switch -q -c samebase main
run rebase main
ok "nothing to rebase exits 0" is "$RC" 0
ok "nothing to rebase says so" has "$OUT$ERR" "Nothing to rebase"

# =====================  merely behind  =======================================
G switch -q -c behind main~1
run --yes rebase main
ok "a branch that is only behind moves forward" is "$RC/$(G rev-parse HEAD)" "0/$(G rev-parse main)"

# =====================  conflict -> abort / continue  ========================
G switch -q -c cfeat main
printf 'theirs\n' > "$REPO/conflict.txt"; G add conflict.txt; G commit -q -m "cfeat edits conflict"
G switch -q main
printf 'ours\n' > "$REPO/conflict.txt"; G add conflict.txt; G commit -q -m "main edits conflict"
G switch -q cfeat

run --yes rebase main
ok "conflicting rebase exits 8" is "$RC" 8
ok "conflict points to continue" has "$OUT$ERR" "c2 rebase continue"
ok "a rebase is in progress" in_rebase

run rebase abort
ok "rebase abort without --yes: cancelled (7)" is "$RC" 7
ok "rebase abort without --yes: still in progress" in_rebase
run --yes rebase abort
ok "rebase abort with --yes exits 0" is "$RC" 0
ok "abort ended the rebase" not_in_rebase

# no-op state commands
run rebase continue
ok "continue with no rebase exits 8" is "$RC" 8
run rebase skip
ok "skip with no rebase exits 8" is "$RC" 8
run rebase abort
ok "abort with no rebase exits 8" is "$RC" 8

# continue after resolving
run --yes rebase main
ok "re-trigger conflict exits 8" is "$RC" 8
printf 'resolved\n' > "$REPO/conflict.txt"; G add conflict.txt
run rebase continue
ok "rebase continue after resolving exits 0" is "$RC" 0
ok "rebase continue finished the rebase" not_in_rebase

# =====================  skip  ================================================
G switch -q main
printf 'S\n' > "$REPO/s.txt"; G add s.txt; G commit -q -m "main adds s"
G switch -q -c cskip main~1
printf 'C\n' > "$REPO/s.txt"; G add s.txt; G commit -q -m "cskip adds s"
G switch -q cskip
run --yes rebase main
ok "skip-scenario conflict exits 8" is "$RC" 8
run --yes rebase skip
ok "rebase skip with --yes exits 0" is "$RC" 0
ok "skip dropped the commit (upstream content wins)" bash -c '[[ "$(cat "'"$REPO"'/s.txt")" == "S" ]]'

# =====================  published branch (typed yes)  ========================
git init --bare -q "$SB/pub.git"
G remote add origin "$SB/pub.git"
G switch -q -c pub main
printf 'p\n' > "$REPO/p.txt"; G add p.txt; G commit -q -m "pub commit"
G push -q -u origin pub
G switch -q main
printf 'mm\n' > "$REPO/mm.txt"; G add mm.txt; G commit -q -m "main advance"
G switch -q pub

pub_before="$(G rev-parse HEAD)"
run rebase main
ok "published rebase without --yes: cancelled (7)" is "$RC" 7
ok "published rebase cancelled left the branch unchanged" is "$(G rev-parse HEAD)" "$pub_before"
run --yes rebase main
ok "published rebase with --yes exits 0" is "$RC" 0
ok "published rebase mentions push --force" has "$OUT$ERR" "push --force"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
