#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/merge/test_merge.sh
#
# c2 merge / merge conflicts / merge continue / merge abort. Real c2.sh,
# isolated config, throwaway repo. Local only; no network.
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
in_merge() { G rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1; }

# =====================  clean / fast-forward  ================================
# feature is ahead of main by one non-conflicting commit
G switch -q -c feature
printf 'feature\n' > "$REPO/feature.txt"; G add feature.txt; G commit -q -m "add feature"
G switch -q main

run merge nope
ok "merge unknown branch exits 4" is "$RC" 4
run merge main
ok "merge current branch into itself exits 2" is "$RC" 2

run merge feature
ok "fast-forward merge exits 0" is "$RC" 0
ok "fast-forward merge brought the file" bash -c '[[ -e "'"$REPO"'/feature.txt" ]]'

run merge feature
ok "nothing to merge exits 0" is "$RC" 0
ok "nothing to merge says so" has "$OUT$ERR" "Nothing to merge"

# =====================  --ff-only that cannot fast-forward  ==================
G switch -q -c divergent main
printf 'd\n' > "$REPO/d.txt"; G add d.txt; G commit -q -m "divergent commit"
G switch -q main
printf 'm\n' > "$REPO/m.txt"; G add m.txt; G commit -q -m "main commit"
run merge divergent --ff-only
ok "merge --ff-only non-ff exits 5" is "$RC" 5
ok "merge --ff-only non-ff left no merge in progress" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1'

# dry-run changes nothing
run --dry-run merge divergent
ok "merge dry-run exits 0" is "$RC" 0
ok "merge dry-run started no merge" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1'

# =====================  conflict -> conflicts -> continue  ===================
printf 'base\n' > "$REPO/c.txt"; G add c.txt; G commit -q -m "add c base"
G switch -q -c confl main
printf 'theirs\n' > "$REPO/c.txt"; G commit -q -am "confl edits c"
G switch -q main
printf 'ours\n' > "$REPO/c.txt"; G commit -q -am "main edits c"

run merge confl
ok "conflicting merge exits 8" is "$RC" 8
ok "conflicting merge points to 'c2 merge conflicts'" has "$OUT$ERR" "c2 merge conflicts"
ok "a merge is now in progress" in_merge

run merge conflicts
ok "conflicts exits 0" is "$RC" 0
ok "conflicts lists the file" has "$OUT" "c.txt"

run merge continue
ok "continue with unresolved conflicts exits 8" is "$RC" 8

# resolve + stage, then continue
printf 'resolved\n' > "$REPO/c.txt"; G add c.txt
run merge continue
ok "continue after resolving exits 0" is "$RC" 0
ok "continue completed the merge" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1'

# =====================  abort  ===============================================
run merge continue
ok "continue with no merge exits 8" is "$RC" 8
run merge abort
ok "abort with no merge exits 8" is "$RC" 8

# start a fresh conflict to abort
G switch -q -c confl2 main
printf 'x2\n' > "$REPO/c.txt"; G commit -q -am "confl2 edits c"
G switch -q main
printf 'y2\n' > "$REPO/c.txt"; G commit -q -am "main2 edits c"
run merge confl2
ok "second conflicting merge exits 8" is "$RC" 8
ok "second merge in progress" in_merge

run merge abort
ok "abort without --yes: cancelled (exit 7)" is "$RC" 7
ok "abort without --yes: still merging" in_merge

run --yes merge abort
ok "abort with --yes exits 0" is "$RC" 0
ok "abort ended the merge" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1'
ok "abort restored the file" bash -c '[[ "$(cat "'"$REPO"'/c.txt")" == "y2" ]]'

# conflicts when clean
run merge conflicts
ok "conflicts with none exits 0" is "$RC" 0
ok "conflicts with none says so" has "$OUT$ERR" "No conflicted files"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
