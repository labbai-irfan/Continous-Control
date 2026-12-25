#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/sync/test_push.sh
#
# c2 push against LOCAL bare remotes (no network). Covers: normal push with
# --yes; no terminal + no --yes exits 2 and does not push; --dry-run pushes
# nothing; no upstream exits 8; -u sets the upstream and pushes; unknown remote
# exits 4; a non-fast-forward is rejected (exit 5) and never auto-forced;
# --force uses force-with-lease and overwrites after a local rewrite.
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
    local dir="$1"; shift
    RC=0; OUT=""; ERR=""
    local errfile="$SB/stderr.$$"
    OUT="$(cd "$dir" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}
is() { [[ "$1" == "$2" ]]; }
origin_main() { git -C "$1" rev-parse main; }

# --- Block 1: normal push ----------------------------------------------------
ORIGIN="$SB/o1.git"; WORK="$SB/w1"
git init -q --bare "$ORIGIN"
git init -q "$WORK"; git -C "$WORK" remote add origin "$ORIGIN"
printf 'a\n' >"$WORK/a.txt"; git -C "$WORK" add a.txt; git -C "$WORK" commit -qm c1
git -C "$WORK" push -q -u origin main
C1="$(git -C "$WORK" rev-parse HEAD)"
printf 'b\n' >"$WORK/b.txt"; git -C "$WORK" add b.txt; git -C "$WORK" commit -qm c2
C2COMMIT="$(git -C "$WORK" rev-parse HEAD)"

run "$WORK" push
ok "no --yes: exits 2" is "$RC" 2
ok "no --yes: origin unchanged (c1)" is "$(origin_main "$ORIGIN")" "$C1"

run "$WORK" --dry-run --yes push
ok "dry-run: exits 0" is "$RC" 0
ok "dry-run: origin unchanged (c1)" is "$(origin_main "$ORIGIN")" "$C1"

run "$WORK" --yes push
ok "--yes push: exits 0" is "$RC" 0
ok "--yes push: origin advanced to c2" is "$(origin_main "$ORIGIN")" "$C2COMMIT"

run "$WORK" --yes push nope
ok "unknown remote: exits 4" is "$RC" 4

# --- Block 2: non-fast-forward rejection (never auto-forced) ------------------
OTHER="$SB/other"; git clone -q "$ORIGIN" "$OTHER"
printf 'c\n' >"$OTHER/c.txt"; git -C "$OTHER" add c.txt; git -C "$OTHER" commit -qm c3
git -C "$OTHER" push -q origin main
C3="$(origin_main "$ORIGIN")"
printf 'd\n' >"$WORK/d.txt"; git -C "$WORK" add d.txt; git -C "$WORK" commit -qm c2b
run "$WORK" --yes push
ok "non-ff: rejected with exit 5" is "$RC" 5
ok "non-ff: origin not overwritten (still c3)" is "$(origin_main "$ORIGIN")" "$C3"

# --- Block 3: no upstream -----------------------------------------------------
NOUP="$SB/noup"; c2_test_make_repo "$NOUP"
run "$NOUP" --yes push
ok "no upstream: exits 8" is "$RC" 8

# --- Block 4: -u sets the upstream and pushes --------------------------------
SUO="$SB/su.git"; SU="$SB/su"
git init -q --bare "$SUO"
git init -q "$SU"; git -C "$SU" remote add origin "$SUO"
printf 'x\n' >"$SU/x.txt"; git -C "$SU" add x.txt; git -C "$SU" commit -qm s1
SU1="$(git -C "$SU" rev-parse HEAD)"
run "$SU" --yes push -u
ok "-u push: exits 0" is "$RC" 0
ok "-u push: origin received the commit" is "$(origin_main "$SUO")" "$SU1"
ok "-u push: upstream is now set" is "$(git -C "$SU" rev-parse --abbrev-ref '@{upstream}' 2>/dev/null)" "origin/main"

# --- Block 5: --force uses force-with-lease and overwrites a rewrite ----------
FO="$SB/fo.git"; WF="$SB/wf"
git init -q --bare "$FO"
git init -q "$WF"; git -C "$WF" remote add origin "$FO"
printf 'p\n' >"$WF/p.txt"; git -C "$WF" add p.txt; git -C "$WF" commit -qm f1
git -C "$WF" push -q -u origin main
git -C "$WF" commit -q --amend -m f1prime           # rewrite the pushed commit
FPRIME="$(git -C "$WF" rev-parse HEAD)"
F1ORIG="$(origin_main "$FO")"                        # origin before any force
# A force push must NOT proceed without authorization (no --yes, no terminal).
run "$WF" push --force
ok "--force without --yes: refuses (exit 7)" is "$RC" 7
ok "--force without --yes: origin NOT overwritten" is "$(origin_main "$FO")" "$F1ORIG"
run "$WF" --yes push --force
ok "--force: exits 0" is "$RC" 0
ok "--force: origin overwritten to the rewritten commit" is "$(origin_main "$FO")" "$FPRIME"

# --- Block 6: upstream name differs from the current branch -------------------
DO="$SB/do.git"; DW="$SB/dw"
git init -q --bare "$DO"
git init -q "$DW"; git -C "$DW" remote add origin "$DO"
printf '1\n' >"$DW/f"; git -C "$DW" add f; git -C "$DW" commit -qm base
git -C "$DW" push -q -u origin main
git -C "$DW" push -q origin main:topic
git -C "$DW" fetch -q
BASE="$(git -C "$DW" rev-parse main)"
# a local branch with the upstream's name must not be the one that is pushed
git -C "$DW" branch --no-track topic main
git -C "$DW" switch -q -c work --track origin/topic
printf '2\n' >"$DW/f"; git -C "$DW" commit -qam work
run "$DW" --yes push
ok "different upstream name: exits 0" is "$RC" 0
ok "different upstream name: the CURRENT branch was pushed" is "$(git -C "$DO" rev-parse topic)" "$(git -C "$DW" rev-parse work)"
# tracking a protected branch: refuse, never push onto it or claim success
git -C "$DW" switch -q -c feat --track origin/main
printf '3\n' >"$DW/f"; git -C "$DW" commit -qam feat
run "$DW" --yes push
ok "tracks protected branch: exits 8" is "$RC" 8
ok "tracks protected branch: remote main unchanged" is "$(origin_main "$DO")" "$BASE"
run "$DW" --yes push -u origin feat
ok "suggested command works: exits 0" is "$RC" 0
ok "suggested command: feat published" is "$(git -C "$DO" rev-parse feat)" "$(git -C "$DW" rev-parse feat)"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
