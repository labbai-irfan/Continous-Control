#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/sync/test_remote_options.sh
#
# The options that Git users know, on the commands that talk to a remote. The remote
# is a folder; no network.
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
c2_test_make_repo "$SB/repo"
cd "$SB/repo"

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        echo "      output: ${OUT:0:400}" >&2
        _fail=$((_fail + 1))
    fi
}
run() {
    RC=0
    OUT="$("$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?
}
is() { [[ "$1" == "$2" ]]; }
has() { [[ "$1" == *"$2"* ]]; }
lacks() { [[ "$1" != *"$2"* ]]; }

git init -q --bare "$SB/o.git"
git remote add origin "$SB/o.git"
R() { git -C "$SB/o.git" "$@"; }
heads() { R for-each-ref --format='%(refname:short)' | tr '\n' ' '; }

git branch extra; git tag -am t v1
run --yes push --all
ok "push --all" is "$RC $(heads)" "0 extra main "
run --yes push origin HEAD --follow-tags
ok "push origin HEAD is the current branch" is "$RC $(heads)" "0 extra main v1 "
run push -n origin --delete extra
ok "push -n --delete: only shown" is "$RC $(heads)" "0 extra main v1 "
run push origin --delete extra
ok "push --delete asks" is "$RC $(heads)" "7 extra main v1 "
run --yes push origin --delete extra
ok "push --delete" is "$RC $(heads)" "0 main v1 "
run --yes push -d v1
ok "push -d deletes a tag too" is "$RC $(heads)" "0 main "
run --yes push -d nope
ok "push -d of nothing exits 5" is "$RC" 5
run --yes push --delete --force main
ok "push --delete with --force exits 2" is "$RC" 2
run --yes push --all origin main
ok "push --all with a branch exits 2" is "$RC" 2

git fetch -q
run branch -u origin/main
ok "branch -u" is "$RC $(git rev-parse --abbrev-ref '@{upstream}')" "0 origin/main"
run branch upstream
ok "branch upstream shows it" has "$OUT" "origin/main"
run branch --unset-upstream
ok "branch --unset-upstream" is "$RC $(git config branch.main.merge)" "0 "
run branch upstream origin/main --branch extra
ok "branch upstream --branch" is "$(git config branch.extra.merge)" "refs/heads/main"
git branch -q -u origin/main

git clone -q "$SB/o.git" "$SB/two"
git -C "$SB/two" commit -q --allow-empty -m remote; git -C "$SB/two" push -q origin main main:gone
run --yes fetch -t -p
ok "fetch -t -p" is "$RC $(git log -1 --format=%s origin/main)" "0 remote"
R branch -D gone >/dev/null
run remote prune
ok "remote prune without a terminal needs --yes" is "$RC" 2
run --yes remote prune
ok "remote prune" is "$RC $(git branch -r | grep -c gone)" "0 0"
printf 'edit\n' >>README.md
run --yes pull -r --autostash
ok "pull -r --autostash" is "$RC $(git log -1 --format=%s) $(tail -1 README.md)" "0 remote edit"
run --yes fetch --depth x
ok "fetch --depth needs a number" is "$RC" 4

run remote -v
ok "remote -v" has "$OUT" "o.git"
run remote rename origin up
ok "remote rename" is "$RC $(git remote)" "0 up"
run --yes remote set-url up https://example.invalid/x.git
ok "remote set-url" is "$RC $(git remote get-url up)" "0 https://example.invalid/x.git"
run --yes remote rm up
ok "remote rm" is "$RC $(git remote)" "0 "

run --yes clone -b main --single-branch "file://$SB/o.git" "$SB/three"
ok "clone -b --single-branch" is "$RC $(git -C "$SB/three" config remote.origin.fetch)" \
    "0 +refs/heads/main:refs/remotes/origin/main"
run git-init "$SB/four" -b trunk
ok "git-init -b" is "$RC $(git -C "$SB/four" symbolic-ref --short HEAD)" "0 trunk"
run worktree add "$SB/five" -b fifth
ok "worktree add -b" is "$RC $(git -C "$SB/five" branch --show-current)" "0 fifth"

run submodule add "$SB/o.git" libs/o
ok "submodule add without a terminal needs --yes" is "$RC" 2
run --dry-run submodule add "$SB/o.git" libs/o
ok "submodule add, dry run" is "$RC $(test -e libs || echo none)" "0 none"
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=protocol.file.allow GIT_CONFIG_VALUE_0=always run --yes submodule add "$SB/o.git" libs/o
ok "submodule add" is "$RC $(git config -f .gitmodules submodule.libs/o.path)" "0 libs/o"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
