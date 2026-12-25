#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_redaction.sh
#
# Credentials never reach the screen or LOG_FILE; the log file is private.
# All secrets are fake; no network (the only remote is a local path).
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""

c2_test_setup
trap c2_test_teardown EXIT
SB="$C2_TEST_SANDBOX"
REPO="$SB/repo"
c2_test_make_repo "$REPO"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name" >&2
        echo "      output: ${OUT:0:400}" >&2
        _fail=$((_fail + 1))
    fi
}
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }

# lib CODE: run CODE in a fresh shell with the core loaded; OUT = all output.
lib() {
    OUT="$(cd "$REPO" && bash --norc --noprofile -c '
        set -euo pipefail
        source "$1/lib/core/common.sh"
        c2_bootstrap
        eval "$2"' _ "$ROOT" "$1" 2>&1)" || true
}

lib "c2_redact 'https://u:pa@FAKEPW4@h/'"
ok "password containing @ is fully masked" lacks "$OUT" "FAKEPW4"
ok "the host is kept" has "$OUT" "https://***@h/"

lib "c2_redact 'see https://h/x?access_token=FAKEQUERY&page=2#id_token=FAKEFRAG end'"
ok "query secret is masked" lacks "$OUT" "FAKEQUERY"
ok "fragment secret is masked" lacks "$OUT" "FAKEFRAG"
ok "harmless parameters are kept" has "$OUT" "&page=2"

lib "c2_format_cmd git push 'https://u:two FAKEWORDS@h/x'"
ok "password with a space is masked in a command" lacks "$OUT" "FAKEWORDS"

lib "c2_git push 'https://u:pa@FAKEPW4@h/x?access_token=FAKEQUERY' ':::bad'"
# Git's own messages come first and are not C2's to rewrite.
OUT="ERROR:${OUT#*ERROR:}"
ok "a failing git command reports itself" has "$OUT" "Command: git push"
ok "failing git command: password hidden" lacks "$OUT" "FAKEPW4"
ok "failing git command: query token hidden" lacks "$OUT" "FAKEQUERY"

lib "c2_run_or_die false 'https://u:FAKEPW@h/x'"
ok "c2_run_or_die hides the password" lacks "$OUT" "FAKEPW"

lib "DRY_RUN=true; c2_run git push 'https://u:FAKEPW@h/x'
     c2_run_quiet git push 'https://h/x?token=FAKEQUERY'
     c2_command_run_with_env A=1 -- git fetch 'https://u:FAKEENV@h/x'"
ok "dry-run still shows the command" has "$OUT" "[dry-run] would run: git push 'https://***@h/x'"
ok "dry-run c2_run hides the password" lacks "$OUT" "FAKEPW"
ok "dry-run c2_run_quiet hides the token" lacks "$OUT" "FAKEQUERY"
ok "dry-run with env hides the password" lacks "$OUT" "FAKEENV"

lib "c2_run printf '%s' 'https://u:FAKEPW@h/x'"
ok "the executed command is unchanged" has "$OUT" "https://u:FAKEPW@h/x"

LOG="$SB/c2.log"
lib "umask 022; LOG_FILE='$LOG'; c2_run true 'https://u:pa@FAKEPW4@h/?access_token=FAKEQUERY'"
logged="$(cat "$LOG")"
ok "the command is logged" has "$logged" "CMD"
ok "log: password hidden" lacks "$logged" "FAKEPW4"
ok "log: query token hidden" lacks "$logged" "FAKEQUERY"
ok "a new log file is 0600" has "$(ls -l "$LOG")" "-rw-------"

: >"$SB/old.log"
chmod 644 "$SB/old.log"
lib "LOG_FILE='$SB/old.log'; c2_info hello"
ok "an existing log file keeps its mode" has "$(ls -l "$SB/old.log")" "-rw-r--r--"

echo "passed: $_pass  failed: $_fail"
[[ "$_fail" -eq 0 ]]
