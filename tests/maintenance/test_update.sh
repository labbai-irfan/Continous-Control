#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/maintenance/test_update.sh
#
# c2 update, on throwaway copies of C2 with a local folder as its remote. No network.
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

# The published C2 ($SB/pub) and an installed clone of it ($SB/inst dir).
mkdir "$SB/pub"
(cd "$ROOT" && tar cf - c2.sh bin lib config templates CHANGELOG.md) | (cd "$SB/pub" && tar xf -)
P() { git -C "$SB/pub" "$@"; }
I() { git -C "$SB/inst dir" "$@"; }
git init -q "$SB/pub"; P add -A; P commit -q -m "first version"
git clone -q "$SB/pub" "$SB/inst dir" 2>/dev/null
# Always run from inside an unrelated project, which must stay as it is.
up() { RC=0; OUT="$(cd "$REPO" && bash "$SB/inst dir/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?; }
project="$(G rev-parse HEAD)"
publish() { P add -A; P commit -q -m "$1"; }

up update
ok "up to date" has "$RC $OUT" "C2 is up to date (0.1.0)"
sed -i.bak 's/C2_VERSION="0.1.0"/C2_VERSION="0.2.0"/' "$SB/pub/lib/core/common.sh"; rm "$SB/pub/lib/core/common.sh.bak"
publish $'Better menus\033]0;x\007'
old="$(I rev-parse HEAD)"
up update --check
ok "--check: names the version" has "$RC $OUT" "0.1.0 -> 0.2.0"
ok "--check: lists what is new" has "$OUT" "- Better menus"
ok "--check: no control characters" lacks "$OUT" $'\033'
ok "--check: installs nothing" is "$(I rev-parse HEAD)" "$old"
up update
ok "no terminal: needs --yes" is "$RC $(I rev-parse HEAD)" "2 $old"
up --dry-run --yes update
ok "dry run installs nothing" is "$RC $(I rev-parse HEAD)" "0 $old"
echo "# mine" >>"$SB/inst dir/c2.sh"
up --yes update
ok "changed C2 files: refuses and keeps them" is "$RC $(tail -1 "$SB/inst dir/c2.sh")" "8 # mine"
I checkout -q -- .
if [[ "$HAVE_TTY" == true ]]; then
    ttyup() { OUT="$(cd "$REPO" && printf "$1" | TERM=xterm timeout 30 script -qec "bash '$SB/inst dir/c2.sh' --no-color update" /dev/null 2>&1)" || true; }
    ttyup 'n\n'
    ok "terminal: no means no" is "$(I rev-parse HEAD)" "$old"
fi
export GIT_DIR="$REPO/.git"
up --yes update
unset GIT_DIR
ok "installs" has "$RC $OUT" "0 "
ok "installs: says so" has "$OUT" "C2 is updated to 0.2.0"
ok "installs: the new version runs" is "$(bash "$SB/inst dir/c2.sh" --version)" "C2 0.2.0"
ok "the project is untouched" is "$(G rev-parse HEAD) $(G status --porcelain)" "$project "

good="$(I rev-parse HEAD)"
echo 'exit 1' >"$SB/pub/c2.sh"; publish broken
up --yes update
ok "a version that does not start: goes back" is "$RC $(I rev-parse HEAD) $(I status --porcelain)" "1 $good "
I commit -q --allow-empty -m own
up --yes update
ok "own commits: refuses" is "$RC $(I log -1 --format=%s)" "8 own"
I reset -q --hard "$good"
mv "$SB/pub" "$SB/gone"
up --yes update
ok "remote not reachable: exit 5" is "$RC $(I rev-parse HEAD)" "5 $good"
I checkout -q --detach
up update
ok "no branch: exit 8" is "$RC" 8
I switch -q main; I remote remove origin
up update
ok "no remote: says it is normal" has "$RC $OUT" "Nothing is wrong"
rm -rf "$SB/inst dir/.git"
up update
ok "not a clone: exit 8" has "$RC $OUT" "not installed with git clone"
git init -q "$SB"
up update
ok "inside somebody else's repository: not that one" has "$RC $OUT" "not installed with git clone"
up update myproject
ok "a word after it points to c2 sync" has "$RC $OUT" "c2 sync"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
