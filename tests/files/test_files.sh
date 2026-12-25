#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/files/test_files.sh
#
# c2 move, c2 remove and c2 clean.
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

mkdir dir
printf 'a\n' >a.txt; printf 'b\n' >b.txt; printf 'c\n' >dir/c.txt; printf '*.log\n' >.gitignore
git add .; git commit -qm files

# =====================  move  =================================================
run move a.txt "new name.txt"
ok "move renames and stages" is "$RC $(git status --porcelain)" '0 R  a.txt -> "new name.txt"'
run mv "new name.txt" b.txt dir
ok "mv several files to a folder" is "$RC $(ls dir | tr '\n' ,)" "0 b.txt,c.txt,new name.txt,"
git reset -q --hard
run move a.txt b.txt
ok "move does not overwrite" is "$RC $(cat b.txt)" "4 b"
run move -f a.txt b.txt
ok "move --force asks" is "$RC $(cat b.txt)" "7 b"
run --yes move -f a.txt b.txt
ok "move --force overwrites" is "$RC $(cat b.txt)" "0 a"
git reset -q --hard
run --dry-run move a.txt z.txt
ok "move, dry run: nothing moved" test -e a.txt
run move a.txt
ok "move with one name exits 2" is "$RC" 2

# =====================  remove  ===============================================
run remove a.txt
ok "remove asks" is "$RC $(cat a.txt)" "7 a"
run --yes remove a.txt
ok "remove deletes and stages" is "$RC $(git status --porcelain)" "0 D  a.txt"
git reset -q --hard
run --yes rm --keep a.txt
ok "rm --keep keeps the file" is "$RC $(cat a.txt) $(git ls-files a.txt)" "0 a "
git reset -q --hard
run --yes rm dir
ok "rm of a folder needs -r" is "$RC" 4
run --yes rm -rf dir
ok "rm -rf (joined options)" test ! -e dir
git reset -q --hard
printf 'edit\n' >>a.txt
run --yes rm a.txt
ok "rm refuses unsaved changes" is "$RC $(tail -1 a.txt)" "4 edit"
run --dry-run rm -f a.txt
ok "rm, dry run: nothing deleted" test -e a.txt
git reset -q --hard

# =====================  clean  ================================================
fill() { mkdir -p build; printf n >new.txt; printf n >build/out; printf n >x.log; printf n >.env; }
fill
run clean
ok "clean asks" is "$RC $(cat new.txt)" "7 n"
ok "clean lists first" has "$OUT" "new.txt"
ok "clean leaves folders and ignored files alone" lacks "$OUT" "build"
run --yes clean -nd
ok "clean -n only shows, also with --yes" is "$RC $(cat new.txt)" "0 n"
run --yes clean -e .env
ok "clean -e keeps a file" is "$RC $(cat .env) $(test -e new.txt || echo gone)" "0 n gone"
run --yes clean -fdx
ok "clean -fdx (joined options) deletes everything untracked" is "$(git status --porcelain --ignored)" ""
fill
run --yes clean -X
ok "clean -X deletes ignored files only" is "$(test -e x.log || echo gone) $(cat new.txt)" "gone n"
run clean -x -X
ok "clean -x -X exits 2" is "$RC" 2
run --yes clean -d
run clean
ok "clean: nothing to do" is "$RC" 0
run --yes clean -- ../outside
ok "clean outside the project fails" is "$RC" 5

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
