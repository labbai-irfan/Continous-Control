#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/sync/test_pull.sh
#
# c2 pull against a LOCAL bare remote (no network). Covers: fast-forward with
# --yes; no terminal + no --yes exits 2 and does not pull; --dry-run pulls
# nothing; diverged branches with the default (ff-only) stop at exit 8; --rebase
# integrates a diverged branch; no upstream and unknown remote error correctly.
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
ORIGIN="$SB/origin.git"
WORK="$SB/work"
OTHER="$SB/other"

git init -q --bare "$ORIGIN"
git init -q "$WORK"
git -C "$WORK" remote add origin "$ORIGIN"
printf 'a\n' >"$WORK/a.txt"
git -C "$WORK" add a.txt
git -C "$WORK" commit -qm c1
git -C "$WORK" push -q -u origin main

git clone -q "$ORIGIN" "$OTHER"
printf 'b\n' >"$OTHER/b.txt"
git -C "$OTHER" add b.txt
git -C "$OTHER" commit -qm c2
git -C "$OTHER" push -q origin main
C2COMMIT="$(git -C "$OTHER" rev-parse HEAD)"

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
head_of() { git -C "$1" rev-parse HEAD; }

C1="$(head_of "$WORK")"

# --- no terminal + no --yes: refuse (exit 2), do not pull --------------------
run "$WORK" pull
ok "no --yes: exits 2" is "$RC" 2
ok "no --yes: did not move HEAD" is "$(head_of "$WORK")" "$C1"

# --- dry-run: pull nothing ---------------------------------------------------
run "$WORK" --dry-run --yes pull
ok "dry-run: exits 0" is "$RC" 0
ok "dry-run: did not move HEAD" is "$(head_of "$WORK")" "$C1"

# --- fast-forward with --yes -------------------------------------------------
run "$WORK" --yes pull
ok "ff pull: exits 0" is "$RC" 0
ok "ff pull: HEAD advanced to c2" is "$(head_of "$WORK")" "$C2COMMIT"

# --- diverge, then default (ff-only) stops -----------------------------------
printf 'c\n' >"$OTHER/c_other.txt"       # origin gains c3
git -C "$OTHER" add c_other.txt
git -C "$OTHER" commit -qm c3
git -C "$OTHER" push -q origin main
C3="$(git -C "$OTHER" rev-parse HEAD)"
printf 'local\n' >"$WORK/d_local.txt"    # WORK gains a divergent commit
git -C "$WORK" add d_local.txt
git -C "$WORK" commit -qm c2b
C2B="$(head_of "$WORK")"

run "$WORK" --yes pull
ok "diverged ff-only: exits 8" is "$RC" 8
ok "diverged ff-only: HEAD unchanged" is "$(head_of "$WORK")" "$C2B"

# --- --rebase integrates the divergence (no conflict: different files) --------
run "$WORK" --yes pull --rebase
ok "rebase pull: exits 0" is "$RC" 0
ok "rebase pull: origin c3 is now an ancestor" bash -c "git -C '$WORK' merge-base --is-ancestor '$C3' HEAD"

# --- no upstream configured ---------------------------------------------------
NOUP="$SB/noup"
c2_test_make_repo "$NOUP"
run "$NOUP" --yes pull
ok "no upstream: exits 8" is "$RC" 8

# --- unknown remote -----------------------------------------------------------
run "$WORK" --yes pull nope
ok "unknown remote: exits 4" is "$RC" 4

# --- failures that are not a divergence --------------------------------------
git -C "$WORK" push -q origin main
git -C "$OTHER" pull -q --no-rebase origin main
printf 'new\n' >"$OTHER/a.txt"
git -C "$OTHER" commit -qam c4
git -C "$OTHER" push -q origin main

printf 'mine\n' >"$WORK/a.txt"           # a local edit is in the way
before="$(head_of "$WORK")"
run "$WORK" --yes pull
ok "local edit: exits 5" is "$RC" 5
ok "local edit: not called diverged" bash -c '[[ "$1" != *diverged* && "$1" != *"pull --rebase"* ]]' _ "$ERR"
ok "local edit: HEAD unchanged" is "$(head_of "$WORK")" "$before"
git -C "$WORK" checkout -q -- a.txt

git -C "$WORK" remote set-url origin "$SB/nowhere.git"
run "$WORK" --yes pull
ok "unreachable: exits 5" is "$RC" 5
ok "unreachable: says it could not fetch" bash -c '[[ "$1" == *"Could not fetch"* && "$1" != *diverged* && "$1" != *"pull --rebase"* ]]' _ "$ERR"
git -C "$WORK" remote set-url origin "$ORIGIN"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
