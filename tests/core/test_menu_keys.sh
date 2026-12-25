#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_menu_keys.sh
#
# Arrow keys and typed numbers in c2_menu, on a real terminal.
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

cat >"$SB/menu.sh" <<'MENU'
set -o pipefail
source "$ROOT/lib/core/colors.sh"
source "$ROOT/lib/core/ui.sh"
C_HEADING="" C_RESET="" C_BOLD="" C_MUTED="" C_WARNING="" C2_MENU_ZERO=Back
c2_rule() { echo ----; }
[[ -z "${SIZE:-}" ]] || stty $SIZE
before="$(stty -g)"
c2_menu choice "Pick" one two three
echo "CHOICE=$choice"
[[ "$(stty -g)" == "$before" ]] && echo TTY=same
MENU
export ROOT
menu() {
    # shellcheck disable=SC2059
    OUT="$(printf "$1" | TERM="${2:-xterm}" timeout 20 script -qec "bash $SB/menu.sh" /dev/null 2>&1)" || true
}
picks() {
    local name="$1" keys="$2" want="$3"
    menu "$keys"
    ok "$name" has "$OUT" "CHOICE=$want"
}
if [[ "$HAVE_TTY" == true ]]; then
    D='\033[B' U='\033[A'
    picks "typed number" '2\n' 2
    picks "typed 0" '0\n' 0
    picks "leading zero" '03\n' 3
    picks "down" "$D\n" 1
    ok "the terminal is as before" has "$OUT" TTY=same
    ok "the marked line is drawn" has "$OUT" ">1. one"
    picks "down down" "$D$D\n" 2
    picks "down, up over the top, up" "$D$U$U\n" 3
    picks "up first: the last line (0)" "$U\n" 0
    picks "wraps to the first" "$D$D$D$D$D\n" 1
    picks "application-mode arrows" '\033OB\033OB\n' 2
    picks "a number after an arrow replaces it" "$D$D"'3\n' 3
    picks "backspace" '1\1773\n' 3
    picks "other keys are ignored" "\033[C\033[5~\033[1;5D$D\n" 1
    picks "Enter alone chooses nothing" '\n2\n' 2
    ok "Enter alone: says so" has "$OUT" "Invalid choice"
    picks "invalid, then arrows" "9\n$D$D\n" 2
    picks "end of input" '\004' 0
    menu '2\n' dumb
    ok "simple terminal: numbers" has "$OUT" "CHOICE=2"
    ok "simple terminal: no arrow hint" lacks "$OUT" "arrow"
    SIZE="rows 4 cols 80" picks "small window: arrows still work" "$D$D\n" 2
    ok "small window: list is not redrawn" lacks "$OUT" ">2."
    # The real home menu.
    tty "$U\n"
    ok "home menu: up and Enter leaves" is "$RC" 0
fi
OUT="$(printf '2\n' | bash "$SB/menu.sh" 2>&1)"
ok "piped input" has "$OUT" "CHOICE=2"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
