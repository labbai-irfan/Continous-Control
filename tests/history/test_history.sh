#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/history/test_history.sh
#
# c2 log / reflog / search. Real c2.sh, isolated config, throwaway repo.
# Read-only; no network.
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
REPO="$SB/repo"
c2_test_make_repo "$REPO"

# A few commits with distinct messages, authors, files.
printf 'login code\n' > "$REPO/app.js"
git -C "$REPO" add app.js
git -C "$REPO" -c user.name='Sam' -c user.email='sam@example.com' commit -q -m "add login"
printf 'login code\nTODO fix\n' > "$REPO/app.js"
git -C "$REPO" -c user.name='Dana' -c user.email='dana@example.com' commit -q -am "fix a bug"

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
    RC=0; OUT=""; ERR=""
    local errfile="$SB/stderr.$$"
    OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>"$errfile" </dev/null)" || RC=$?
    ERR="$(<"$errfile")"
    rm -f "$errfile"
}
is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }
nlines() { printf '%s' "$1" | grep -c . || true; }

# =====================  log  =================================================
run log
ok "log exits 0" is "$RC" 0
ok "log shows a subject" has "$OUT" "add login"

run log -n 1
ok "log -n 1 exits 0" is "$RC" 0
ok "log -n 1 shows exactly one commit" is "$(nlines "$OUT")" "1"

run log --author Sam
ok "log --author exits 0" is "$RC" 0
ok "log --author filters to Sam" has "$OUT" "add login"
ok "log --author excludes others" bash -c '[[ "$1" != *"fix a bug"* ]]' _ "$OUT"

run log -- app.js
ok "log -- path exits 0" is "$RC" 0
ok "log -- path shows the file's history" has "$OUT" "add login"

run log -n 0
ok "log -n 0 (not positive) exits 2" is "$RC" 2
run log no-such-thing
ok "log with an unknown word exits 2" is "$RC" 2
ok "log with an unknown word explains paths" has "$ERR" "c2 log -- <path>"
run log -2 --oneline
ok "log -2 --oneline: two short lines" is "$(nlines "$OUT") $(head -1 <<<"$OUT" | cut -d' ' -f2-)" "2 fix a bug"
run log main~1 --name-only -1
ok "log REF starts there" has "$OUT" "add login"
ok "log --name-only lists files" has "$OUT" "app.js"
run log main~1..main
ok "log takes a range" is "$(nlines "$OUT")" 1
run log --grep login
ok "log --grep" is "$(nlines "$OUT")" 1
run log --reverse --oneline
ok "log --reverse" has "$(head -1 <<<"$OUT")" "init"
run log --until 2001-01-01
ok "log --until" is "$RC$OUT" 0
run reflog -1
ok "reflog -1" is "$RC $(grep -c 'HEAD@{' <<<"$OUT")" "0 1"
run commits history -1
ok "commits history -1" is "$(nlines "$OUT")" 1
run blame app.js -L 2,2
ok "blame names the author of a line" has "$OUT" "Dana"
ok "blame -L shows only that line" is "$(nlines "$OUT")" 1
run blame HEAD~1 app.js
ok "blame takes Git's order too" has "$OUT" "Sam"
run blame nofile
ok "blame of an unknown file exits 4" is "$RC" 4
run contributors --email
ok "contributors counts" has "$OUT" "Sam <sam@example.com>"
run contributors main~1..main
ok "contributors of a range" is "$RC $(grep -c Dana <<<"$OUT") $(grep -c Sam <<<"$OUT")" "0 1 0"
run contributors nope
ok "contributors of an unknown range exits 4" is "$RC" 4

# =====================  reflog  ==============================================
run reflog
ok "reflog exits 0" is "$RC" 0
ok "reflog shows HEAD positions" has "$OUT" "HEAD@{0}"
run reflog -n 1
ok "reflog -n 1 exits 0" is "$RC" 0
run reflog no-such-ref
ok "reflog unknown ref exits 4" is "$RC" 4

# =====================  search  ==============================================
run search message login
ok "search message exits 0" is "$RC" 0
ok "search message finds the commit" has "$OUT" "add login"

run search message nonexistent-xyz
ok "search message no match exits 0" is "$RC" 0
ok "search message no match says so" has "$OUT$ERR" "No matches"

run search code login
ok "search code exits 0" is "$RC" 0
ok "search code finds the adding commit" has "$OUT" "add login"

run search content TODO
ok "search content exits 0" is "$RC" 0
ok "search content finds the line" has "$OUT" "TODO"

run search content nonexistent-xyz
ok "search content no match exits 0" is "$RC" 0
ok "search content no match says so" has "$OUT$ERR" "No matches"

run search file app.js
ok "search file exits 0" is "$RC" 0
ok "search file shows history" has "$OUT" "add login"

run search author Sam
ok "search author exits 0" is "$RC" 0
ok "search author finds Sam's commit" has "$OUT" "add login"

run search bogus "x"
ok "search unknown mode exits 2" is "$RC" 2
run search message
ok "search without text exits 2" is "$RC" 2
run search
ok "search without mode exits 2" is "$RC" 2

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
