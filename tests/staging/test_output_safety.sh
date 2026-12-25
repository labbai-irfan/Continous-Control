#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/staging/test_output_safety.sh
#
# c2 diff filters control characters in file contents, and Git's own error
# messages do not show the secrets in a remote URL. No network: port 1 is closed.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""
RC=0
c2_test_setup
trap c2_test_teardown EXIT
SB="$C2_TEST_SANDBOX"
REPO="$SB/repo"
c2_test_make_repo "$REPO"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        printf '      %s\n' "${OUT:0:900}" >&2
        _fail=$((_fail + 1))
    fi
}
is() { [[ "$1" == "$2" ]] || { printf '  got:  %q\n  want: %q\n' "$1" "$2" >&2; return 1; }; }
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }
G() { git -C "$REPO" "$@"; }
run() { RC=0; OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?; }
# tty KEYS ARGS... - runs C2 on a terminal and types KEYS (printf format).
tty() {
    local keys="$1"; shift
    RC=0
    # shellcheck disable=SC2059 # the keys are a format on purpose
    OUT="$(cd "$REPO" && printf "$keys" | TERM=xterm timeout 30 script -qec "$ROOT/c2.sh --no-color $*" /dev/null 2>&1)" || RC=$?
}
HAVE_TTY=false
if script -qec true /dev/null >/dev/null 2>&1 </dev/null; then HAVE_TTY=true; else
    echo "SKIP: terminal tests (no util-linux script)"
fi

# =====================  c2 diff  ==============================================
printf 'plain\n\033]0;title\007 \033[2J gone\rback\n' >"$REPO/README.md"
raw() { [[ "$OUT" == *$'\033]0'* || "$OUT" == *$'\033[2J'* || "$OUT" == *$'\007'* || "$OUT" == *$'gone\rback'* ]]; }
run diff --stat
ok "stat works" has "$OUT" "README.md"
run diff README.md
ok "a file name without -- is not a revision" is "$RC" 4
run diff -- README.md
ok "redirected: exit 0" is "$RC" 0
ok "redirected: no control characters" lacks "$(raw && echo raw)" raw
ok "shown once" is "$(grep -c '^diff --git' <<<"$OUT")" 1
ok "redirected: shown as text" has "$OUT" '\x1b]0;title'
ok "one file: does not claim there is nothing" lacks "$OUT" "No changes"
ok "redirected: no colour" lacks "$OUT" $'\033['
if [[ "$HAVE_TTY" == true ]]; then
    export GIT_PAGER=cat
    tty '' diff -- README.md
    ok "terminal: no control characters" lacks "$(raw && echo raw)" raw
    ok "terminal: Git's colours stay" has "$OUT" $'\033[32m'
    export GIT_PAGER="sed 's/^/PAGED /'"
    tty '' diff -- README.md
    ok "terminal: goes through Git's pager" has "$OUT" "PAGED "
    ok "terminal: filtered before the pager" lacks "$(raw && echo raw)" raw
    G config pager.diff false
    tty '' diff -- README.md
    ok "pager.diff=false is honoured" lacks "$OUT" "PAGED "
    G config --unset pager.diff
    export GIT_PAGER="head -n 1"
    seq 1 60000 >"$REPO/README.md"
    tty '' diff -- README.md
    ok "a pager that stops early is no error" is "$RC" 0
    unset GIT_PAGER
fi
G checkout -q -- .

# =====================  secrets in Git's messages  ============================
G remote add origin 'http://127.0.0.1:1/x.git?access_token=SECRETTOKEN'
run --yes push -u origin main
ok "failed push: an error" is "$RC" 5
ok "failed push: Git's message is shown" has "$OUT" "unable to access"
ok "failed push: no token" lacks "$OUT" SECRETTOKEN
run --yes fetch
ok "failed fetch: no token" lacks "$OUT" SECRETTOKEN
G remote set-url origin 'http://user:pa@SECRETTAIL@127.0.0.1:1/x.git'
run --yes push -u origin main
ok "password with @: message shown" has "$OUT" "unable to access"
ok "password with @: nothing of it" lacks "$OUT" SECRETTAIL
run --yes clone 'http://127.0.0.1:1/x.git?access_token=SECRETTOKEN' "$SB/clone"
ok "failed clone: no token" lacks "$OUT" SECRETTOKEN

source_core() { bash -c 'set -o pipefail; source "$1/lib/core/logger.sh"; shift; "$@"' _ "$ROOT" "$@"; }
ok "exit status is kept" is "$(source_core c2_run_redacted bash -c 'exit 42' >/dev/null 2>&1; echo $?)" 42
ok "stdout is not touched" is "$(source_core c2_run_redacted bash -c 'printf "http://a:b@c"; echo err >&2' 2>/dev/null)" "http://a:b@c"
progress() { source_core c2_run_redacted bash -c 'printf "10%%\r" >&2; sleep 1; printf "20%%\rhttp://a:b@c" >&2; printf /x >&2' 2>&1; }
ok "progress and last lines without a newline" is "$(progress)" $'10%\r20%\rhttp://***@c/x'
ok "progress is shown at once" is "$(progress | { IFS= read -r -d $'\r' -t 0.8 x; echo "$x"; })" "10%"

# A real transfer still works and reports what it did.
git init -q --bare "$SB/r.git"
G remote set-url origin "$SB/r.git"
run --yes push -u origin main
ok "push works" is "$RC $(git -C "$SB/r.git" rev-parse main)" "0 $(G rev-parse main)"
if [[ "$HAVE_TTY" == true ]]; then
    tty '' --yes clone "file://$SB/r.git" "$SB/clone2"
    ok "clone on a terminal shows progress" has "$OUT" "Receiving objects"
fi

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
