#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/core/test_friendly_screens.sh
#
# The home menu puts the useful action first, c2 log marks what is not sent yet, and
# the wait messages are in plain words. Most of it needs a terminal.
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

# =====================  wait messages  ========================================
words() { bash --norc --noprofile -c 'source "$1/lib/core/common.sh"; c2_bootstrap; shift; c2_spinner_message_for "$@"' _ "$ROOT" "$@"; }
ok "plain words" is "$(words git for-each-ref refs/heads)" "Loading branches"
ok "global options are skipped" is "$(words git -c a.b=commit --no-pager -C /x push origin)" "Sending your commits"
ok "unknown git command" is "$(words git frobnicate)" "Working"
ok "git alone" is "$(words git -c)" "Working"

# =====================  outside a project  ====================================
RC=0; OUT="$(cd "$SB" && "$ROOT/c2.sh" status 2>&1 </dev/null)" || RC=$?
ok "outside a project: says where to go" has "$RC $OUT" "cd path/to/your/project"

# =====================  c2 log, redirected  ===================================
run log
ok "redirected log: plain date, no marks" is "$OUT" "$(G log --date=short --format='%h  %ad  %an  %s')"

if [[ "$HAVE_TTY" == true ]]; then
    export LC_ALL=C.UTF-8
    UP=$'\342\206\221'
    # first ENTRY - the menu's entry 1; keys: leave at once
    entries() { tty '0\n'; grep -oE '^ [1-9]\. .*' <<<"${OUT//$'\r'/}" | tr '\n' '|'; }
    entry1() { entries | cut -d'|' -f1; }

    # ------------  home menu  --------------------------------------------------
    ok "clean, no remote: work comes first" is "$(entry1)" " 1. Switch to another branch"
    ok "help and all commands keep their numbers" has "$(entries)" "| 8. All commands| 9. Help|"
    echo x >>"$REPO/README.md"
    ok "changes: save comes first" is "$(entry1)" " 1. Save my work"
    ok "changes: same numbers at the end" has "$(entries)" "| 8. All commands| 9. Help|"
    G commit -qam second
    git init -q --bare "$SB/r.git"
    G remote add origin "$SB/r.git"
    ok "not published: publish comes first" is "$(entry1)" " 1. Publish this branch"
    G push -q -u origin main 2>/dev/null
    ok "all sent: sync comes first" is "$(entry1)" " 1. Sync: get and send commits"
    ok "all sent: same numbers at the end" has "$(entries)" "| 8. All commands| 9. Help|"
    echo y >>"$REPO/README.md"; G commit -qam 'third \n %s'
    ok "to send: says how many" is "$(entry1)" " 1. Sync: send 1 commit"
    G branch -q other origin/main; G switch -q other; echo z >>"$REPO/README.md"; G commit -qam fourth
    G switch -q main; G merge -q other >/dev/null 2>&1 || true
    ok "conflict: solving comes first" is "$(entries)" \
        " 1. Solve the conflicts| 2. Cancel the merge| 3. See what changed| 4. Recent commits| 5. All commands| 6. Help|"
    G add -A
    ok "solved: finishing comes first" is "$(entry1)" " 1. Finish the merge"
    tty '1\n\n0\n'
    ok "finishing from the menu works" is "$(G rev-parse -q --verify MERGE_HEAD || echo finished)" "finished"
    G reset -q --hard HEAD^1
    G cherry-pick other >/dev/null 2>&1 || true
    G add -A
    tty '1\n\n0\n'
    ok "an action with an option works (cherry-pick --continue)" is "$(G rev-parse -q --verify CHERRY_PICK_HEAD || echo finished)" "finished"
    G reset -q --hard HEAD^1

    # ------------  c2 log  -----------------------------------------------------
    tty '' log
    ok "log: the unsent commit is marked, as it is" has "$OUT" "$UP $(G rev-parse --short HEAD)  "
    ok "log: subject with a backslash" has "$OUT" 'third \n %s'
    ok "log: a sent commit is not" has "$OUT" "  $(G rev-parse --short HEAD~1)  "
    ok "log: friendly date" has "$OUT" " ago "
    ok "log: says how to send" has "$OUT" "$UP 1 commit is not sent yet. Send with:  c2 sync"
    tty '' log --graph
    ok "log --graph: marks too" has "$OUT" "$UP $(G rev-parse --short HEAD)"
    G switch -q -c unpub
    tty '' log
    ok "log: a new branch says push" has "$OUT" "Send with:  c2 push"
    G -c user.name=$'ev\033]0;x\007il' commit -q --allow-empty -m $'a\001b\033[2Jc'
    tty '' log
    ok "log: no control characters from commits" lacks "${OUT//$'\033['[0-9;]m/}" $'\033'
    G switch -q main; G push -q origin main 2>/dev/null
    tty '' log
    ok "log: all sent, no marks" lacks "$OUT" "$UP"
    GIT_AUTHOR_DATE="2020-01-01T00:00:00Z" GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" G commit -q --allow-empty -m old
    tty '' log
    ok "log: old dates are short" lacks "$OUT" "month"
fi

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
