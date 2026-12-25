#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/staging/test_restore.sh
#
# c2 restore is the destructive command in the staging group. These tests pin
# its safety contract: a decline (or EOF) discards nothing and exits 7, dry-run
# changes nothing, --yes performs exactly the requested discard and nothing
# else, bad input returns the documented exit codes, and odd filenames are safe.
#
# Runs the real c2.sh with stdin closed (</dev/null), so a destructive prompt
# sees EOF and is treated as "no". Every repo is a throwaway in the sandbox.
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

ok() {
    local name="$1"
    shift
    if "$@"; then
        _pass=$((_pass + 1))
    else
        echo "FAIL: $name" >&2
        echo "      rc=$RC" >&2
        echo "      stdout: ${OUT:0:400}" >&2
        echo "      stderr: ${ERR:0:400}" >&2
        _fail=$((_fail + 1))
    fi
}

# run DIR ARGS... -> OUT, ERR, RC (stdin closed; never fails the caller)
run() {
    local dir="$1"
    shift
    RC=0
    OUT=""
    ERR=""
    local errfile="$C2_TEST_SANDBOX/stderr.$$"
    OUT="$(cd "$dir" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}

is() { [[ "$1" == "$2" ]]; }

# A repo with one commit and a tracked file carrying an uncommitted edit.
dirty_repo() {
    local dir="$C2_TEST_SANDBOX/$1"
    c2_test_make_repo "$dir"
    printf 'original\n' >"$dir/tracked.txt"
    git -C "$dir" add tracked.txt
    git -C "$dir" commit -m "add tracked" >/dev/null 2>&1
    printf 'edited\n' >"$dir/tracked.txt"
    printf '%s' "$dir"
}

file_is() { # path expected-content
    [[ "$(cat "$1" 2>/dev/null)" == "$2" ]]
}

# --- decline (EOF on destructive prompt) discards nothing, exits 7 -----------
r="$(dirty_repo decline)"
run "$r" restore --all
ok "decline: exits E_CANCELLED (7)" is "$RC" 7
ok "decline: the edit is NOT discarded" file_is "$r/tracked.txt" "edited"

# --- dry-run changes nothing, exits 0 ----------------------------------------
r="$(dirty_repo dryrun)"
run "$r" -n restore --all
ok "dry-run: exits 0" is "$RC" 0
ok "dry-run: the edit is NOT discarded" file_is "$r/tracked.txt" "edited"

# --- --yes performs the discard and only the discard -------------------------
r="$(dirty_repo yes)"
printf 'untouched\n' >"$r/other.txt" # untracked: restore (no --untracked) must leave it
run "$r" -y restore --all
ok "--yes: exits 0" is "$RC" 0
ok "--yes: tracked edit was discarded (back to committed content)" \
    file_is "$r/tracked.txt" "original"
ok "--yes: untracked file was left alone" file_is "$r/other.txt" "untouched"

# --- unknown option -> E_USAGE (2) -------------------------------------------
r="$(dirty_repo badopt)"
run "$r" restore --definitely-not-an-option
ok "unknown option: exits E_USAGE (2)" is "$RC" 2
ok "unknown option: changed nothing" file_is "$r/tracked.txt" "edited"

# --- bad --source ref -> E_VALIDATION (4), before any prompt -----------------
r="$(dirty_repo badsource)"
run "$r" restore --all --source no-such-ref-xyz
ok "bad --source: exits E_VALIDATION (4)" is "$RC" 4
ok "bad --source: changed nothing" file_is "$r/tracked.txt" "edited"

# --- --include-staged without any commit -> E_REPO_STATE (8) -----------------
r="$C2_TEST_SANDBOX/unborn"
git init "$r" >/dev/null 2>&1
printf 'staged\n' >"$r/new.txt"
git -C "$r" add new.txt
run "$r" restore --all --include-staged
ok "--include-staged without commits: exits E_REPO_STATE (8)" is "$RC" 8

# --- filename with a space: discard one file, leave a sibling untouched ------
r="$(dirty_repo spaces)"
printf 'base a\n' >"$r/weird name.txt"
printf 'base b\n' >"$r/sibling.txt"
git -C "$r" add "weird name.txt" "sibling.txt"
git -C "$r" commit -m "add two" >/dev/null 2>&1
printf 'change a\n' >"$r/weird name.txt"
printf 'change b\n' >"$r/sibling.txt"
run "$r" -y restore "weird name.txt"
ok "spaced path: exits 0" is "$RC" 0
ok "spaced path: target restored" file_is "$r/weird name.txt" "base a"
ok "spaced path: sibling left as edited" file_is "$r/sibling.txt" "change b"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
