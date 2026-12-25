#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/commits/test_identity.sh
#
# c2 save and c2 commit when Git does not know the name and email, and messages that
# name the C2 command instead of the Git one.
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

# No name or email anywhere; useConfigOnly keeps Git from guessing on any computer.
forget() {
    git config --global --unset-all user.name || true
    git config --global --unset-all user.email || true
    G config --unset-all user.name || true
    G config --unset-all user.email || true
}
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL EMAIL
git config --global user.useConfigOnly true
glob() { git config --global --get "user.$1" || true; }
author() { G log -1 --format='%an <%ae>'; }

forget
echo 1 >"$REPO/f"
run save -m x
ok "no terminal: exit 2" is "$RC" 2
ok "no terminal: nothing staged" is "$(G status --porcelain)" "?? f"
ok "no terminal: says how" has "$OUT" "c2 --yes git-config set --global user.email"
# The commands it prints work.
run --yes git-config set --global user.name "Printed Name"
run --yes git-config set --global user.email printed@example.com
run save -m x
ok "after the printed commands: saved" is "$RC $(author)" "0 Printed Name <printed@example.com>"
forget
export GIT_AUTHOR_NAME=E GIT_AUTHOR_EMAIL=e@x GIT_COMMITTER_NAME=E GIT_COMMITTER_EMAIL=e@x
echo 2 >"$REPO/f"
run save -m env
ok "names in the environment are enough" is "$RC $(author)" "0 E <e@x>"
unset GIT_AUTHOR_NAME GIT_AUTHOR_EMAIL GIT_COMMITTER_NAME GIT_COMMITTER_EMAIL
echo 3 >"$REPO/f"
run --dry-run save -m x
ok "dry run does not ask" is "$RC" 0

if [[ "$HAVE_TTY" == true ]]; then
    before="$(G rev-parse HEAD)"
    tty '\n' save -m x
    ok "no answer: cancelled, nothing changed" is "$RC $(G rev-parse HEAD) $(glob name)" "7 $before "
    tty 'Ada <L>\nAda Lovelace\nnope\nada@example.com\ny\n1\n' save -m x
    ok "asks, checks the answers, saves" is "$RC $(author)" "0 Ada Lovelace <ada@example.com>"
    ok "stored for all projects" is "$(glob name) $(glob email)" "Ada Lovelace ada@example.com"
    echo 4 >"$REPO/f"
    tty '1\n' save -m x
    ok "not asked a second time" lacks "$OUT" "Your name"
    forget
    git config --global user.name Kept
    echo 5 >"$REPO/f"; G add f
    tty 'here@example.com\nn\n' commit -m x
    ok "commit: asks only for what is missing" is "$RC $(author)" "0 Kept <here@example.com>"
    ok "no to all projects: stored in this one only" is "[$(glob email)] $(G config --local user.email)" "[] here@example.com"
fi

# =====================  messages name C2 commands  ============================
git config --global user.name T; git config --global user.email t@x
run fetch --all
ok "fetch without a remote" has "$OUT" "c2 remote add origin <url>"
echo a >"$REPO/f"; G commit -qam a; echo b >"$REPO/f"; G commit -qam b
G revert --no-edit HEAD~1 >/dev/null 2>&1 || true
run save -m x
ok "unfinished revert" has "$OUT" "c2 revert --continue"
run status --long
ok "status --long" has "$OUT" "3. Finish:  c2 revert --continue   (or cancel: c2 revert --abort)"
G revert --abort
git init -q --bare "$SB/r.git"; G remote add origin "$SB/r.git"
run --yes pull
ok "pull without an upstream" has "$OUT" "c2 push -u origin main"
G push -q -u origin main 2>/dev/null
git clone -q "$SB/r.git" "$SB/o" 2>/dev/null
echo theirs >"$SB/o/f"; git -C "$SB/o" commit -qam t; git -C "$SB/o" push -q 2>/dev/null
echo mine >"$REPO/f"; G commit -qam m
run --yes pull --merge
ok "pull stopped by a conflict" has "$OUT" "Cancel:  c2 merge abort"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
