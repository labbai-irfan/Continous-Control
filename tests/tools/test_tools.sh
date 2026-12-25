#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/tools/test_tools.sh
#
# c2 patch, c2 export and c2 note.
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

printf 'one\n' >a.txt; git add a.txt; git commit -qm "add a"
printf 'two\n' >>a.txt; git commit -qam "change a"

# =====================  patch  ================================================
run patch create -2 -o out
ok "patch create -2: two files" is "$RC $(ls out | tr '\n' ' ')" "0 0001-add-a.patch 0002-change-a.patch "
run patch create HEAD~1..HEAD -o range
ok "patch create RANGE" is "$(ls range)" "0001-change-a.patch"
run patch create -o last
ok "patch create: without an upstream the last commit" is "$(ls last)" "0001-change-a.patch"
run --dry-run patch create -1 -o dry
ok "patch create, dry run: no folder" test ! -e dry
run patch create nope
ok "patch create: unknown range exits 4" is "$RC" 4

git branch full
git reset -q --hard HEAD~2
run patch apply out/*.patch
ok "patch apply without a terminal: cancelled" is "$RC $(git rev-list --count HEAD)" "7 1"
run --yes patch apply out/*.patch
ok "patch apply adds the commits" is "$RC $(git log --format=%s | tr '\n' ,)" "0 change a,add a,init,"
run patch apply out/0002* --check
ok "--check: does not fit" is "$RC" 4
git diff HEAD~1 HEAD >plain.diff
git reset -q --hard HEAD~1
run patch apply plain.diff --check
ok "--check: fits, and changes nothing" is "$RC $(git status --porcelain -uno)" "0 "
run --yes patch apply plain.diff
ok "a plain diff changes the files only" is "$RC $(git log -1 --format=%s) $(tail -1 a.txt)" "0 add a two"
run --yes patch apply out/0002*
ok "commits need a clean project" is "$RC" 8
git checkout -q -- a.txt
run --yes patch apply plain.diff out/0002*
ok "diffs and commits are not mixed" is "$RC" 2
printf 'nonsense\n' >bad.diff
run --yes patch apply bad.diff
ok "not a patch: exit 4" is "$RC" 4
run --yes patch apply nofile
ok "no such file: exit 4" is "$RC" 4

printf 'other\n' >a.txt; git commit -qam "other text"
head="$(git rev-parse HEAD)"
run --yes patch apply out/0002*
ok "conflict: stops with exit 8 and says how to go on" has "$RC $OUT" "c2 patch --continue"
run commit -m x
ok "meanwhile other commands point to c2 patch" has "$OUT" "c2 patch --abort"
run patch --abort
ok "abort asks" is "$RC" 7
run --yes patch --abort
ok "abort goes back" is "$RC $(git rev-parse HEAD) $(cat a.txt)" "0 $head other"
run --yes patch apply out/0002*
printf 'solved\n' >a.txt; git add a.txt
run patch --continue
ok "continue after solving" is "$RC $(git log -1 --format=%s)" "0 change a"
run patch --continue
ok "nothing to continue: exit 8" is "$RC" 8
run patch
ok "patch alone: exit 2" is "$RC" 2

# =====================  export  ===============================================
run export app.tar full --prefix app
ok "export" is "$RC $(tar tf app.tar | tr '\n' ' ')" "0 app/ app/README.md app/a.txt "
printf 'mine' >keep.zip
run export keep.zip
ok "export asks before replacing a file" is "$RC $(cat keep.zip)" "7 mine"
run --dry-run export new.zip
ok "export, dry run: no file" test ! -e new.zip
run export app.rar
ok "export: unknown ending exits 2" is "$RC" 2
run export x.zip nope
ok "export: unknown version exits 4" is "$RC" 4

# =====================  note  =================================================
run note
ok "note: none yet" has "$OUT" "has no note"
run note add -m "tested"
ok "note add" is "$RC $(git notes show)" "0 tested"
run note
ok "note shows it" has "$OUT" "tested"
run note add -m "again"
ok "note add: does not replace" is "$RC $(git notes show)" "4 tested"
run --yes note add --force -m "again"
ok "note add --force replaces" is "$(git notes show)" "again"
run note add -m "older" HEAD~1
run note list
ok "note list" is "$(grep -cE 'again|older' <<<"$OUT")" 2
run note remove
ok "note remove asks" is "$RC $(git notes show)" "7 again"
run --yes note remove
ok "note remove" is "$RC $(git notes list | wc -l | tr -d ' ')" "0 1"
run note add
ok "note add without a text exits 2" is "$RC" 2

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
