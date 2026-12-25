#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/sync/test_fetch.sh
#
# c2 fetch against a LOCAL bare remote (no network). Real c2.sh, isolated
# HOME/git config, throwaway repos (tests/helpers.sh). Proves: --yes updates the
# remote-tracking ref; no terminal + no --yes exits 2 and does NOT fetch;
# --dry-run fetches nothing; unknown remote and no-remotes error correctly.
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
C1="$(git -C "$WORK" rev-parse HEAD)"

# A second clone advances origin/main to a new commit.
git clone -q "$ORIGIN" "$OTHER"
printf 'b\n' >>"$OTHER/a.txt"
git -C "$OTHER" add a.txt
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
tracked() { git -C "$WORK" rev-parse refs/remotes/origin/main; }

# sanity: before any fetch, WORK still sees the old commit
ok "precondition: remote-tracking ref is stale (C1)" is "$(tracked)" "$C1"

# --- no terminal + no --yes: refuse (exit 2), do NOT contact the remote ------
run "$WORK" fetch
ok "no --yes, no terminal: exits 2" is "$RC" 2
ok "no --yes: did not fetch (ref still C1)" is "$(tracked)" "$C1"

# --- dry-run (global flags before the command): fetch nothing ----------------
run "$WORK" --dry-run --yes fetch
ok "dry-run: exits 0" is "$RC" 0
ok "dry-run: did not fetch (ref still C1)" is "$(tracked)" "$C1"

# --- real fetch with --yes: remote-tracking ref advances to C2 ---------------
run "$WORK" --yes fetch
ok "--yes fetch: exits 0" is "$RC" 0
ok "--yes fetch: remote-tracking ref now C2" is "$(tracked)" "$C2COMMIT"

# --- unknown remote -----------------------------------------------------------
run "$WORK" --yes fetch nope
ok "unknown remote: exits 4" is "$RC" 4

# --- no remotes configured ----------------------------------------------------
NR="$SB/norem"
c2_test_make_repo "$NR"
run "$NR" --yes fetch
ok "no remotes: exits 8" is "$RC" 8

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
