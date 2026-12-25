#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/history/test_today.sh
#
# c2 today: your commits since midnight on all branches, unsent marks, next steps.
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

export LC_ALL=C.UTF-8
UP=$'\342\206\221'
run today
ok "today's commit is listed" has "$RC $OUT" "$(G rev-parse --short HEAD)  init"
ok "no remote: no marks" lacks "$OUT" "$UP"
GIT_COMMITTER_DATE="$(($(date +%s) - 172800)) +0000" G commit -q --allow-empty -m "two days ago"
G -c user.email=else@example.com commit -q --allow-empty -m "somebody else"
G -c user.email=xc2-test@example.com commit -q --allow-empty -m "longer address"
run today
ok "older commits are left out" lacks "$OUT" "two days ago"
ok "other people's commits are left out" lacks "$OUT" "somebody else"
ok "only the exact address counts" lacks "$OUT" "longer address"

G commit -q --allow-empty -m "sent one"
git init -q --bare "$SB/r.git"
G remote add origin "$SB/r.git"; G push -q -u origin main 2>/dev/null
G commit -q --allow-empty -m $'mine\033]0;x\007'
G switch -q -c side; G commit -q --allow-empty -m "on side"; G switch -q main
echo x >"$REPO/new.txt"
run today
ok "unsent commit is marked" has "$OUT" "$UP $(G rev-parse --short HEAD)  mine"
ok "sent commit is not" has "$OUT" "  $(G rev-parse --short HEAD~1)  sent one"
ok "control characters are not printed" lacks "$OUT" $'\033'
ok "another branch is named" has "$OUT" "on side  (side)"
ok "a commit is listed once" is "$(grep -c '  mine' <<<"$OUT")" 1
ok "starts with the status line" is "${OUT%%$'\n'*}" "On main  ·  1 change to save  ·  1 commit to send"
ok "ends with what to do next" has "$OUT" "c2 save  "
before="$(G rev-parse HEAD; G status --porcelain)"
run today
ok "changes nothing" is "$(G rev-parse HEAD; G status --porcelain)" "$before"

git init -q "$SB/empty"
RC=0; OUT="$(cd "$SB/empty" && "$ROOT/c2.sh" today 2>&1 </dev/null)" || RC=$?
ok "no commits yet" is "$RC $([[ "$OUT" == *"Nothing saved yet today."* && "$OUT" != *fatal* ]] && echo yes)" "0 yes"
RC=0; OUT="$(cd "$SB" && "$ROOT/c2.sh" today 2>&1 </dev/null)" || RC=$?
ok "outside a project: exit 8" is "$RC" 8
run today extra
ok "extra word: exit 2" is "$RC" 2

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
