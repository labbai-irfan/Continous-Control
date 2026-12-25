#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/git-config/prelude.sh
#
# Shared by the git-config suites. Sourced, never run on its own.
#
#   - c2_test_setup isolates HOME, XDG_CONFIG_HOME and GIT_CONFIG_GLOBAL and
#     sets GIT_CONFIG_NOSYSTEM, so no test can read or write the real Git
#     configuration of the machine running it.
#   - c2_run DIR ARGS...  runs c2.sh from DIR with stdin closed (no terminal,
#     nothing to answer a prompt) and fills OUT (stdout), ERR (stderr), RC.
#   - ok NAME CMD...      records pass/fail of CMD.
# ==============================================================================
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""
ERR=""
RC=0

c2_test_setup
trap c2_test_teardown EXIT

GLOBAL_CFG="$GIT_CONFIG_GLOBAL"
SYSTEM_CFG="$C2_TEST_SANDBOX/system.cfg"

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

has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
is() { [[ "$1" == "$2" ]]; }

# c2_run DIR ARGS... -> OUT, ERR, RC (never fails the caller)
c2_run() {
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

# new_repo NAME -> prints the path of a fresh repository with one commit
new_repo() {
    local dir="$C2_TEST_SANDBOX/$1"
    c2_test_make_repo "$dir"
    printf '%s' "$dir"
}

# new_dir NAME -> prints the path of a fresh directory that is not a repository
new_dir() {
    local dir="$C2_TEST_SANDBOX/$1"
    mkdir -p "$dir"
    printf '%s' "$dir"
}

# local_value REPO KEY / global_value KEY -> raw value Git reports ("" if unset)
local_value() { git -C "$1" config --local --get "$2" 2>/dev/null || true; }
global_value() { git config --global --get "$1" 2>/dev/null || true; }

finish() {
    echo "Passed: $_pass  Failed: $_fail"
    [[ "$_fail" -eq 0 ]]
}
