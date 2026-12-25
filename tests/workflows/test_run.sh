#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/workflows/test_run.sh
#
# The v1 user-defined workflow engine: c2 run NAME. Real c2.sh, isolated
# HOME/XDG and a throwaway repo (tests/helpers.sh). Workflow steps spawn child
# c2.sh processes, which inherit the same isolated environment.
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

REPO="$C2_TEST_SANDBOX/repo"
c2_test_make_repo "$REPO"
mkdir -p "$REPO/.c2/workflows"
printf 'status\ndiff --stat\n' >"$REPO/.c2/workflows/review"
printf '# uses an operation never allowed in a workflow\npush origin main\n' >"$REPO/.c2/workflows/bad"
printf 'status\ndiff --totally-bogus-option\n' >"$REPO/.c2/workflows/failing"
mkdir -p "$XDG_CONFIG_HOME/c2/workflows"
printf 'info\n' >"$XDG_CONFIG_HOME/c2/workflows/ginfo"

ok() {
    local name="$1"
    shift
    if "$@"; then
        _pass=$((_pass + 1))
    else
        echo "FAIL: $name (rc=$RC)" >&2
        echo "      stdout: ${OUT:0:300}" >&2
        echo "      stderr: ${ERR:0:300}" >&2
        _fail=$((_fail + 1))
    fi
}

run() {
    RC=0; OUT=""; ERR=""
    local errfile="$C2_TEST_SANDBOX/stderr.$$"
    OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}

is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1$2" == *"$3"* ]]; } # has OUT ERR needle

# --- run a valid read-only workflow ------------------------------------------
run run review
ok "run review exits 0" is "$RC" 0
ok "run review reports it finished" has "$OUT" "$ERR" "finished"

# --- list available workflows (project + global) -----------------------------
run run
ok "run (no name) exits 0" is "$RC" 0
ok "list shows the project workflow" has "$OUT" "$ERR" "review"
ok "list shows the global workflow" has "$OUT" "$ERR" "ginfo"

# --- a global-only workflow runs ---------------------------------------------
run run ginfo
ok "global workflow runs (exit 0)" is "$RC" 0

# --- unknown workflow ---------------------------------------------------------
run run does-not-exist
ok "unknown workflow exits 2" is "$RC" 2

# --- disallowed operation is rejected before anything runs -------------------
run run bad
ok "disallowed op exits 4 (validation)" is "$RC" 4
ok "names the offending op" has "$OUT" "$ERR" "push"

# --- dry-run prints the plan and runs nothing --------------------------------
run --dry-run run review
ok "dry-run exits 0" is "$RC" 0
ok "dry-run prints a step plan" has "$OUT" "$ERR" "[dry-run]"
ok "dry-run says nothing was run" has "$OUT" "$ERR" "Nothing was run"

# --- a failing step stops the sequence with guidance -------------------------
run run failing
ok "failing step propagates a non-zero exit" is "$RC" 2
ok "reports which step stopped it" has "$OUT" "$ERR" "stopped at step 2"

# --- project definition beats a same-named global one ------------------------
printf 'status\n' >"$REPO/.c2/workflows/dup"
printf 'commit -m nope\n' >"$XDG_CONFIG_HOME/c2/workflows/dup"
run run dup
ok "project workflow wins over global (runs the allowed one, exit 0)" is "$RC" 0

# --- mutating workflows are authorized once (prompt, or --yes) ---------------
ncommits() { git -C "$REPO" rev-list --count HEAD; }
printf 'stage --all\ncommit -m snapshot\n' >"$REPO/.c2/workflows/wip"
printf 'change\n' >>"$REPO/README.md"

before="$(ncommits)"
run run wip
ok "mutating workflow without --yes (no TTY) exits 2" is "$RC" 2
ok "mutating workflow refused: no commit made" is "$(ncommits)" "$before"
ok "refusal mentions --yes" has "$OUT" "$ERR" "--yes"

run --dry-run run wip
ok "mutating dry-run exits 0" is "$RC" 0
ok "mutating dry-run makes no commit" is "$(ncommits)" "$before"

run --yes run wip
ok "mutating workflow with --yes exits 0" is "$RC" 0
ok "mutating workflow made one commit" is "$(ncommits)" "$((before + 1))"

# all steps are validated before any runs: a disallowed step is caught even
# when an earlier changing step would otherwise run.
printf 'stage --all\npush origin main\n' >"$REPO/.c2/workflows/vmix"
printf 'more\n' >>"$REPO/README.md"
before="$(ncommits)"
run --yes run vmix
ok "a disallowed later step fails validation (exit 4)" is "$RC" 4
ok "validation failure ran nothing (no commit)" is "$(ncommits)" "$before"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
