#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/github/test_cli.sh
#
# c2 github cli, with a fake gh. No network.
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

mkdir "$SB/bin"; cp "$ROOT/tests/github/fake-gh" "$SB/bin/gh"; chmod +x "$SB/bin/gh"
export PATH="$SB/bin:$PATH" FAKE_GH_LOG="$SB/log" FAKE_GH_AUTH=yes FAKE_GH_REMOTE="" FAKE_GH_FAIL=""
: >"$FAKE_GH_LOG"

kinds="$(bash --norc --noprofile -c '
    source "$1/lib/core/common.sh"; c2_bootstrap; c2_load_module github cli
    while IFS= read -r line; do eval "set -- ${line#* }"; echo "$(_c2_github_cli_kind "$@") ${line#* }"; done' _ "$ROOT" <<<"$(
cat <<'LIST' | tee "$SB/want"
read pr list
read search repos x
read status
run repo clone a/b
run browse
read pr create --help
change issue create --title --help
change issue create --body --help
change pr create
change -R a/b pr list
change my-extension list
delete repo delete a/b
delete release delete-asset v1 x
read api repos/a/b
read api repos/a/b -X GET -f a=b
change api repos/a/b -f a=b
change api -X PATCH repos/a/b
delete api -X DELETE repos/a/b
delete api -iX DELETE repos/a/b
delete api -iXDELETE repos/a/b
delete api --method=delete repos/a/b
read api graphql -f query="{ viewer { login } }"
change api graphql -f query="mutation { x }"
change api graphql -F query=@file
LIST
)")"
while IFS= read -r want <&3 && IFS= read -r line <&4; do
    ok "judges: $want (got: $line)" is "$line" "$want"
done 3<"$SB/want" 4<<<"$kinds"
ok "judged every line" is "$(wc -l <<<"$kinds" | tr -d ' ')" "$(wc -l <"$SB/want" | tr -d ' ')"

run github cli label list --limit "5 5"
ok "arguments are unchanged" has "$(cat "$FAKE_GH_LOG")" "[label][list][--limit][5 5]"
: >"$FAKE_GH_LOG"
run gh cli label create bug
ok "a change without a terminal is cancelled" is "$RC $(grep -c label "$FAKE_GH_LOG")" "7 0"
run --yes gh cli label create bug
ok "--yes runs it" is "$RC $(grep -c label "$FAKE_GH_LOG")" "0 1"
: >"$FAKE_GH_LOG"
run --dry-run gh cli repo clone a/b
ok "dry run: only shown" is "$RC $(cat "$FAKE_GH_LOG")" "0 "
FAKE_GH_FAIL="label list" run gh cli label list
ok "gh's own exit code" is "$RC" 1
run gh cli
ok "no arguments: help" has "$OUT" "c2 github cli <gh command>"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
