#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/merge/test_conflict_guide.sh
#
# c2 merge conflicts goes through each conflicted file: keep mine, keep theirs, edit.
# The guide needs a terminal (util-linux script); without one those tests are skipped.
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

# A repository on main where every file clashes with the branch "feature".
# both.txt also has a clean change at the other end on each side.
ODD="ü *.txt"
if [[ "$C2_TEST_WINDOWS" == true ]]; then ODD="ü [a].txt"; fi # no * in a name
commit() { G add -A; G commit -q -m "$1"; }
ten() { printf '%s\n' "$1" 2 3 4 5 "$2" 7 8 9 "$3"; }
setup() {
    rm -rf "$REPO"
    git init -q "$REPO"
    ten top middle end >"$REPO/both.txt"
    printf 'a\0b' >"$REPO/pic.bin"
    echo base >"$REPO/gone.txt"
    mkdir "$REPO/a dir"; echo base >"$REPO/a dir/$ODD"
    commit base
    G switch -q -c feature
    ten top THEIRS end-theirs >"$REPO/both.txt"
    [[ "$1" == one ]] || {
        printf 'a\0theirs' >"$REPO/pic.bin"
        echo theirs >"$REPO/gone.txt"
        echo theirs >"$REPO/a dir/$ODD"
        echo theirs >"$REPO/new.txt"
    }
    commit theirs
    G switch -q main
    ten top-mine MINE end >"$REPO/both.txt"
    [[ "$1" == one ]] || {
        printf 'a\0mine' >"$REPO/pic.bin"
        G rm -q gone.txt
        echo mine >"$REPO/a dir/$ODD"
        echo mine >"$REPO/new.txt"
    }
    commit mine
}
unmerged() { G diff --name-only --diff-filter=U | wc -l | tr -d ' '; }
operation() { [[ -e "$REPO/.git/MERGE_HEAD" || -d "$REPO/.git/rebase-merge" || -e "$REPO/.git/CHERRY_PICK_HEAD" || -e "$REPO/.git/REVERT_HEAD" ]] && echo open || echo none; }
MINE="$(ten top-mine MINE end-theirs)"     # my place, their clean change
THEIRS="$(ten top-mine THEIRS end-theirs)" # their place, my clean change
export GIT_PAGER=cat

# =====================  the list  =============================================
setup all
G merge -q feature >/dev/null 2>&1 || true
run merge conflicts
ok "list: exit 0" is "$RC" 0
ok "list: all five files" is "$(unmerged)" 5
ok "list: blocks" has "$OUT" "1 conflict block(s)"
ok "list: deleted on one side" has "$OUT" "changed on one side, deleted on the other"
ok "list: binary" has "$OUT" "the two versions cannot be mixed"
ok "list: odd name as it is" has "$OUT" "a dir/$ODD"
ok "list: next step" has "$OUT" "c2 merge continue"
RC=0; OUT="$(cd "$REPO/a dir" && "$ROOT/c2.sh" merge conflicts 2>&1 </dev/null)" || RC=$?
ok "from a subfolder: blocks are counted" is "$(grep -c '1 conflict block' <<<"$OUT")" 3
run merge conflicts --list --tool
ok "--list with --tool: exit 2" is "$RC" 2
run save -m x
ok "save names the guide" has "$OUT" "c2 merge conflicts"
run status
ok "status names the guide" has "$OUT" "c2 merge conflicts"

if [[ "$HAVE_TTY" == true ]]; then
    tty '' merge conflicts --list
    ok "--list on a terminal asks nothing" lacks "$OUT" "Select an option"
    tty '' --dry-run merge conflicts
    ok "dry run asks nothing" lacks "$OUT" "Select an option"

    # ------------  all files, mine, then finish  -------------------------------
    tty '1\n1\n1\n1\n1\ny\n' merge conflicts
    ok "mine: all solved and merged" is "$RC $(unmerged) $(operation)" "0 0 none"
    ok "mine: my place, and their clean change" is "$(<"$REPO/both.txt")" "$MINE"
    ok "mine: binary" is "$(tr '\0' 0 <"$REPO/pic.bin")" a0mine
    ok "mine: I deleted it, so it is gone" is "$(ls "$REPO")" $'a dir\nboth.txt\nnew.txt\npic.bin'
    ok "mine: odd name" is "$(<"$REPO/a dir/$ODD")" mine
    ok "nothing left over" is "$(G status --porcelain)" ""

    # ------------  theirs  -----------------------------------------------------
    setup all
    G merge -q feature >/dev/null 2>&1 || true
    tty '2\n2\n2\n2\n2\nn\n' merge conflicts
    ok "theirs: solved, not finished" is "$RC $(unmerged) $(operation)" "0 0 open"
    ok "theirs: their place, and my clean change" is "$(<"$REPO/both.txt")" "$THEIRS"
    ok "theirs: file I deleted is back" is "$(<"$REPO/gone.txt")" theirs
    ok "theirs: new on both sides" is "$(<"$REPO/new.txt")" theirs
    ok "names the last step" has "$OUT" "c2 merge continue"
    G checkout -m -- both.txt 2>/dev/null
    ok "a solved conflict can be brought back" is "$(unmerged)" 1

    # ------------  show, skip, stop, edit  --------------------------------------
    setup one
    G merge -q feature >/dev/null 2>&1 || true
    before="$(<"$REPO/both.txt")"
    tty '4\n5\n' merge conflicts
    ok "show: both versions" has "$OUT" "MINE"
    ok "show: names the file" has "$OUT" "a/both.txt"
    ok "skip: nothing changed" is "$(unmerged) $(<"$REPO/both.txt")" "1 $before"
    tty '0\n' merge conflicts
    ok "stop: nothing changed" is "$RC $(unmerged)" "0 1"
    export GIT_EDITOR=true
    tty '3\n0\n' merge conflicts
    ok "edit: marks left, not solved" has "$(unmerged) $OUT" "still has 1 conflict block"
    export GIT_EDITOR=false
    tty '3\n0\n' merge conflicts
    ok "edit: the editor failed, not solved" has "$(unmerged) $OUT" "not marked as solved"
    export GIT_EDITOR="sed -i.bak -e '/^[<=>]\\{7\\}/d'"
    tty '3\ny\ny\n' merge conflicts
    ok "edit: solved and merged" is "$RC $(operation)" "0 none"
    ok "edit: the result is committed" has "$(G show HEAD:both.txt)" $'MINE\nTHEIRS'
    unset GIT_EDITOR

    # ------------  work already done by hand is not lost  -----------------------
    setup one
    G merge -q feature >/dev/null 2>&1 || true
    ten a b by-hand >"$REPO/both.txt"
    tty '1\n\n0\n' merge conflicts
    ok "edited by hand: asks, Enter keeps it" is "$(unmerged) $(<"$REPO/both.txt")" "1 $(ten a b by-hand)"
    tty '4\ny\ny\n' merge conflicts
    ok "edited by hand: use it as it is" is "$(operation) $(G show HEAD:both.txt)" "none $(ten a b by-hand)"

    # ------------  line endings and the executable bit  -------------------------
    setup one
    G config core.autocrlf true
    G switch -q feature; G update-index --chmod=+x both.txt; G commit -q -m x; G checkout -q -f; G switch -q main
    G merge -q feature >/dev/null 2>&1 || true
    tty '1\nn\n' merge conflicts
    ok "autocrlf: CRLF on disk, LF in Git" is "$(grep -c $'\r' "$REPO/both.txt") $(G show :both.txt | grep -c $'\r')" "10 0"
    ok "their chmod +x stays" is "$(G ls-files -s both.txt | cut -d' ' -f1)" 100755

    # ------------  rebase: mine is still mine  ----------------------------------
    setup one
    G rebase feature >/dev/null 2>&1 || true
    tty '1\ny\n' merge conflicts
    ok "rebase: finished" is "$RC $(operation)" "0 none"
    ok "rebase: mine is my commit" is "$(<"$REPO/both.txt")" "$MINE"
    setup one
    G rebase feature >/dev/null 2>&1 || true
    tty '2\nn\n' merge conflicts
    ok "rebase: theirs is the other branch" is "$(<"$REPO/both.txt")" "$THEIRS"

    # ------------  cherry-pick, revert, stash  ----------------------------------
    setup one
    G cherry-pick feature >/dev/null 2>&1 || true
    tty '2\ny\n' merge conflicts
    ok "cherry-pick: finished with theirs" is "$(operation) $(<"$REPO/both.txt")" "none $THEIRS"
    setup one
    ten top-mine LATER end >"$REPO/both.txt"; commit later
    G revert --no-edit HEAD~1 >/dev/null 2>&1 || true
    tty '1\nn\n' merge conflicts
    ok "revert: keep the file" has "$OUT $(<"$REPO/both.txt")" "LATER"
    setup one
    ten top STASHED end >"$REPO/both.txt"; G stash -q
    ten top COMMITTED end >"$REPO/both.txt"; commit c
    G stash apply >/dev/null 2>&1 || true
    tty '2\n' merge conflicts
    ok "stash: the stashed version" is "$(unmerged) $(sed -n 6p "$REPO/both.txt")" "0 STASHED"
    ok "stash: next is c2 save" has "$OUT" "c2 save"
fi

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
