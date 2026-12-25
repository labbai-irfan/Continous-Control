#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/history/test_escapes.sh
#
# Escape sequences from repository content (messages, authors, file content)
# never reach the terminal. Real c2.sh, isolated config, throwaway repo.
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

ESC=$'\033'
C1=$'\302\233'
# OSC 52 (clipboard), clear line, and CSI as a C1 character.
EVIL="${ESC}]52;c;ZXZpbA=="$'\007'"${ESC}[2K${C1}2J"
export GIT_SEQUENCE_EDITOR=true

commit() { git -C "$REPO" -c user.name="Eve$EVIL" commit -q "$@"; }
printf 'needle %s é 日本\n' "$EVIL" >"$REPO/a.txt"
git -C "$REPO" add a.txt
commit -m "word subject $EVIL é 日本" -m "body $EVIL"
git -C "$REPO" tag -a v1 -m "tag $EVIL"
git -C "$REPO" branch side
printf 'more\n' >>"$REPO/a.txt"
commit -am "second $EVIL"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        printf '      output: %q\n' "${OUT:0:300}" >&2
        _fail=$((_fail + 1))
    fi
}
run() {
    RC=0
    OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?
}
is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }
# clean MARK: the command showed MARK and no control sequence from the repo.
clean() {
    has "$OUT" "$1" && [[ "$OUT" != *"${ESC}]"* && "$OUT" != *"${ESC}[2K"* &&
        "$OUT" != *$'\007'* && "$OUT" != *"$C1"* ]]
}
check() {
    local mark="$1"; shift
    run "$@"
    ok "$* is safe" clean "$mark"
}

check "second" log
check "é 日本" log -n 5
check "second" log --graph
check "second" reflog
check "word subject" search message word
check "second" search code more
check "word subject" search author Eve
check "word subject" search file a.txt
check "needle" search content needle
check "second" commits history
check "second" commits history --graph
check "second" show
check "word subject" show HEAD~1
check "tag" show v1
check "second" recover
check "tag" tag list

printf 'x\n' >>"$REPO/a.txt"
git -C "$REPO" stash push -q -m "stash $EVIL"
check "stash" stash list
git -C "$REPO" stash drop -q

check "second" --yes rebase interactive -n 1
check "second" --yes cherry-pick --no-commit HEAD
git -C "$REPO" reset -q --hard
git -C "$REPO" switch -q side
check "second" --yes cherry-pick main
check "second" --yes revert HEAD
git -C "$REPO" switch -q main

check "word subject" bisect start main main~2
check "second" bisect log
check "Bisect" --yes bisect reset

# A git failure inside the filter still stops the command.
git -C "$REPO" switch -q -c left main
printf 'left\n' >"$REPO/a.txt"
commit -am left
git -C "$REPO" switch -q -c right main
printf 'right\n' >"$REPO/a.txt"
commit -am right
run --yes cherry-pick left
git -C "$REPO" checkout -q --ours a.txt
git -C "$REPO" add a.txt
run cherry-pick --continue
ok "a failing --continue is reported as a failure" [ "$RC" -ne 0 ]
ok "and claims no success" [ "$(grep -c 'Cherry-pick continued' <<<"$OUT")" -eq 0 ]
git -C "$REPO" cherry-pick --abort
git -C "$REPO" switch -q main

run log
ok "ESC is shown as text" has "$OUT" '\x1b]52'
run log -n 1 no-such
ok "a usage error still exits 2" is "$RC" 2

# Git's exit status survives the filter; a reader that stops early is no error.
run show HEAD:no-such-file
ok "an unknown object still fails" [ "$RC" -ne 0 ]
RC=0
OUT="$(cd "$REPO" && bash --norc --noprofile -c '
    set -Eeuo pipefail
    source "$1/lib/core/common.sh"; c2_bootstrap
    rc=0; c2_git_read_safe plain log no-such-ref >/dev/null 2>&1 || rc=$?
    printf "%s" "$rc"
    c2_run_sanitized sh -c "echo out; echo err >&2; exit 3" 2>/dev/null || printf " %s" "$?"
' _ "$ROOT" 2>&1)" || RC=$?
ok "git's and the command's exit status are kept" is "$OUT" $'128out\n 3'

for i in $(seq 1 300); do printf 'commit refs/heads/many\ncommitter T <t@example.com> %s +0000\ndata 200\n%0200d\n' "$((1700000000 + i))" "$i"; done |
    git -C "$REPO" fast-import --quiet
git -C "$REPO" switch -q many
RC=0
OUT="$(cd "$REPO" && set -o pipefail && "$ROOT/c2.sh" log -n 300 2>&1 </dev/null | head -n 1)" || RC=$?
ok "log | head works" is "$RC" 0
ok "log | head prints no error" [ "$(printf '%s\n' "$OUT" | grep -c ERROR)" -eq 0 ]

# The filter's write fails with an ordinary error where SIGPIPE is ignored.
pipe_status() {
    bash --norc --noprofile -c 'source "$1/lib/core/common.sh"; c2_bootstrap; _c2_git_pipe_status "$2" "$3"' _ "$ROOT" "$@"
}
RC=0; (set -o pipefail; pipe_status 0 1 | cat) || RC=$?
ok "a filter whose reader stopped is no error" is "$RC" 0
RC=0; pipe_status 141 4 >"$SB/out" || RC=$?
ok "a filter that cannot write a file is an error" is "$RC" 4
RC=0; (set -o pipefail; pipe_status 128 0 | cat) || RC=$?
ok "git's own error comes first" is "$RC" 128

ok "the filter adds nothing to a plain line" is \
    "$(bash --norc --noprofile -c 'source "$1/lib/core/common.sh"; printf "a\nb\n" | c2_sanitize_stream' _ "$ROOT" | od -An -c | tr -d ' ')" 'a\nb\n'

# Text that C2 prints itself: the same in every language setting.
for l in C C.UTF-8; do
    OUT="$(LC_ALL=$l bash --norc --noprofile -c 'source "$1/lib/core/common.sh"; c2_bootstrap
        c2_display_escape "$2"; printf "%s|" "$C2_DISPLAY_OUT"; c2_json_escape "$2"' _ "$ROOT" $'é\302\233\e\n\177à' 2>/dev/null)"
    ok "control characters are escaped ($l)" is "$OUT" 'é\x9b\x1b\n\x7fà|é\u009b\u001b\n\u007fà'
done

# Colours, on a terminal only (needs util-linux script).
if [[ "$(script --version 2>/dev/null)" == *util-linux* ]]; then
    git -C "$REPO" switch -q main
    tty_run() {
        RC=0
        OUT="$(cd "$REPO" && TERM=xterm script -qec "$ROOT/c2.sh $*" /dev/null </dev/null 2>&1)" || RC=$?
    }
    tty_run show
    ok "show keeps Git's diff colours" has "$OUT" "${ESC}[32m+"
    ok "show on a terminal is safe" clean "second"
    tty_run log --graph
    ok "log --graph on a terminal is safe" clean "second"
fi

# The commands that list incoming commits or repeat a subject.
REPO="$SB/lists"
c2_test_make_repo "$REPO"
echo base >"$REPO/base.txt"
git -C "$REPO" add base.txt
commit -m base
git -C "$REPO" branch -M main
git -C "$REPO" switch -q -c topic
printf 'key = AKIA%s\n' ABCDEFGHIJKLMNOP >"$REPO/k.txt"
git -C "$REPO" add k.txt
commit -m "topic $EVIL"
check topic branch compare topic main
check topic --dry-run rebase main
check topic security secrets --history
check topic --yes amend -m "topic again $EVIL"
git -C "$REPO" switch -q main
check topic --dry-run merge topic
echo more >"$REPO/more.txt"
git -C "$REPO" add more.txt
check typed commit -m "typed $EVIL"

echo "passed: $_pass  failed: $_fail"
[[ "$_fail" -eq 0 ]]
