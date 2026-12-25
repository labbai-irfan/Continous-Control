#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/recovery/test_recovery.sh
#
# c2 recover / reset. Real c2.sh, isolated config, throwaway repo. Local only.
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
head_sha() { G rev-parse HEAD; }
branch_exists() { G show-ref --verify --quiet "refs/heads/$1"; }

# Build a little history: base (from make_repo) + two more commits.
printf 'one\n' > "$REPO/a.txt"; G add a.txt; G commit -q -m "commit one"
c1="$(head_sha)"
printf 'two\n' > "$REPO/b.txt"; G add b.txt; G commit -q -m "commit two"
c2sha="$(head_sha)"

# =====================  recover (listing)  ===================================
run recover
ok "recover (list) exits 0" is "$RC" 0
ok "recover lists reflog" has "$OUT$ERR" "HEAD@{0}"

# =====================  reset --hard then recover the lost commit  ===========
run reset --hard "$c1"
ok "reset --hard without typed yes: cancelled (exit 7)" is "$RC" 7
ok "reset --hard cancelled kept HEAD" is "$(head_sha)" "$c2sha"

run --dry-run --yes reset --hard "$c1"
ok "reset --hard dry-run exits 0" is "$RC" 0
ok "reset --hard dry-run kept HEAD" is "$(head_sha)" "$c2sha"
ok "reset prints an undo command" has "$OUT$ERR" "git reset --hard"

run --yes reset --hard "$c1"
ok "reset --hard --yes exits 0" is "$RC" 0
ok "reset --hard moved HEAD back" is "$(head_sha)" "$c1"
ok "reset --hard removed the second file" bash -c '[[ ! -e "'"$REPO"'/b.txt" ]]'

# the dropped commit is now dangling and recoverable
run recover "$c2sha" rescued
ok "recover <sha> exits 0" is "$RC" 0
ok "recover created the branch" branch_exists "rescued"
ok "recovered branch points at the lost commit" is "$(G rev-parse rescued)" "$c2sha"

run recover "$c2sha" rescued
ok "recover to an existing branch exits 4" is "$RC" 4
run recover deadbeefdeadbeef newbr
ok "recover unknown sha exits 4" is "$RC" 4

# =====================  reset --soft / --mixed  ==============================
G switch -q rescued   # now at c2sha with a.txt + b.txt
printf 'three\n' > "$REPO/c.txt"; G add c.txt; G commit -q -m "commit three"
c3="$(head_sha)"

run --yes reset --soft HEAD~1
ok "reset --soft exits 0" is "$RC" 0
ok "reset --soft moved HEAD" is "$(head_sha)" "$c2sha"
ok "reset --soft kept the change staged" has "$(G diff --cached --name-only)" "c.txt"

# back to c3, test --mixed
G reset -q --hard "$c3"
run --yes reset --mixed HEAD~1
ok "reset --mixed exits 0" is "$RC" 0
ok "reset --mixed moved HEAD" is "$(head_sha)" "$c2sha"
ok "reset --mixed left the change unstaged" bash -c '[[ -z "$(git -C "'"$REPO"'" diff --cached --name-only)" && -e "'"$REPO"'/c.txt" ]]'

# =====================  bad usage  ===========================================
run reset nope-target
ok "reset unknown target exits 4" is "$RC" 4
run reset --soft --hard HEAD
ok "reset with two modes exits 2" is "$RC" 2

# =====================  cherry-pick  =========================================
# clean, known state on 'rescued'
G reset -q --hard HEAD; G clean -fdq
G switch -q -c donor rescued
printf 'picked\n' > "$REPO/p.txt"; G add p.txt; G commit -q -m "add p"
psha="$(G rev-parse HEAD)"
G switch -q rescued

run cherry-pick --continue
ok "cherry-pick --continue with nothing in progress exits 8" is "$RC" 8
run cherry-pick
ok "cherry-pick without a commit exits 2" is "$RC" 2
run cherry-pick deadbeefdeadbeef
ok "cherry-pick unknown commit exits 4" is "$RC" 4

run --dry-run cherry-pick "$psha"
ok "cherry-pick dry-run exits 0" is "$RC" 0
ok "cherry-pick dry-run applied nothing" bash -c '[[ ! -e "'"$REPO"'/p.txt" ]]'

run cherry-pick "$psha"
ok "cherry-pick exits 0" is "$RC" 0
ok "cherry-pick brought the commit's file" bash -c '[[ -e "'"$REPO"'/p.txt" ]]'

# conflicting cherry-pick -> stop -> abort
G switch -q -c donor2 rescued
printf 'donor2\n' > "$REPO/a.txt"; G commit -q -am "donor2 edits a"
d2="$(G rev-parse HEAD)"
G switch -q rescued
printf 'mine\n' > "$REPO/a.txt"; G commit -q -am "rescued edits a"

run cherry-pick "$d2"
ok "conflicting cherry-pick exits 8" is "$RC" 8
ok "conflict points to --continue" has "$OUT$ERR" "c2 cherry-pick --continue"
ok "a cherry-pick is in progress" bash -c 'git -C "'"$REPO"'" rev-parse -q --verify CHERRY_PICK_HEAD >/dev/null 2>&1'

run cherry-pick --abort
ok "cherry-pick --abort without --yes: cancelled (7)" is "$RC" 7
run --yes cherry-pick --abort
ok "cherry-pick --abort with --yes exits 0" is "$RC" 0
ok "abort ended the cherry-pick" bash -c '! git -C "'"$REPO"'" rev-parse -q --verify CHERRY_PICK_HEAD >/dev/null 2>&1'
ok "abort restored the file" bash -c '[[ "$(cat "'"$REPO"'/a.txt")" == "mine" ]]'

# =====================  revert  ==============================================
G reset -q --hard HEAD; G clean -fdq
G switch -q -c revtest rescued
printf 'REV\n' > "$REPO/r.txt"; G add r.txt; G commit -q -m "add r"

run revert HEAD
ok "revert exits 0" is "$RC" 0
ok "revert undid the change" bash -c '[[ ! -e "'"$REPO"'/r.txt" ]]'
ok "revert created a new commit" has "$(G log -1 --format=%s)" "Revert"

run revert bogus-ref
ok "revert unknown commit exits 4" is "$RC" 4
run revert
ok "revert without a commit exits 2" is "$RC" 2
run revert HEAD --mainline 0
ok "revert --mainline 0 (not positive) exits 2" is "$RC" 2
run revert --continue
ok "revert --continue with nothing in progress exits 8" is "$RC" 8

pre_revert="$(head_sha)"
run --dry-run revert HEAD
ok "revert dry-run exits 0" is "$RC" 0
ok "revert dry-run created no commit" is "$(head_sha)" "$pre_revert"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
