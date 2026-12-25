#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/recovery/test_undo.sh
#
# c2 undo: every kind of last step, going back and forth, and the cases where
# undoing could lose work. Real c2.sh, isolated config, throwaway repositories.
# ==============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tests/helpers.sh"

_pass=0
_fail=0
OUT=""
RC=0
REPO=""
c2_test_setup
trap c2_test_teardown EXIT
export GIT_EDITOR=true

ok() {
    local name="$1"; shift
    if "$@"; then _pass=$((_pass + 1)); else
        echo "FAIL: $name (rc=$RC)" >&2
        printf '      %s\n' "${OUT:0:500}" >&2
        _fail=$((_fail + 1))
    fi
}
is() { [[ "$1" == "$2" ]] || { echo "  got:  $1" >&2; echo "  want: $2" >&2; return 1; }; }
has() { [[ "$1" == *"$2"* ]]; }
G() { git -C "$REPO" "$@"; }
run() { RC=0; OUT="$(cd "$REPO" && "$ROOT/c2.sh" "$@" 2>&1 </dev/null)" || RC=$?; }
undo() { run --yes undo; }
head_of() { G rev-parse "${1:-HEAD}"; }
commit() { printf '%s\n' "$2" >"$REPO/$1"; G add "$1"; G commit -q -m "$3"; }
# new NAME: a repository with two commits on main
new() {
    REPO="$C2_TEST_SANDBOX/$1"
    git init -q -b main "$REPO"
    commit a one first
    commit a two second
}
# The whole state: position, index and files.
state() { G symbolic-ref -q HEAD || true; head_of; G write-tree; G status --porcelain; (cd "$REPO" && cat -- * 2>/dev/null); }

# =====================  save and commit  =====================================
new save
before="$(head_of)"
echo three >"$REPO/a"; echo n >"$REPO/new"
run save -m work
after="$(state)"
undo
ok "undo a save: exit 0" is "$RC" 0
ok "undo a save: the commit is gone" is "$(head_of)" "$before"
ok "undo a save: the files are kept" is "$(cat "$REPO/a" "$REPO/new")" $'three\nn'
ok "undo a save: ready to save again" is "$(G status --porcelain)" $'M  a\nA  new'
undo
ok "undo twice brings the save back exactly" is "$(state)" "$after"

# A commit of some files, while others have unsaved edits
new partial
echo x >"$REPO/a"; G add a; echo edited-later >"$REPO/a"; echo loose >"$REPO/loose"
G commit -q -m part
after="$(state)"
undo
ok "partial commit: unsaved edits survive" is "$(cat "$REPO/a" "$REPO/loose")" $'edited-later\nloose'
ok "partial commit: the committed version is staged" is "$(G show :a)" x
undo
ok "partial commit: and back" is "$(state)" "$after"

# =====================  amend  ================================================
new amend
old="$(head_of)"
echo more >"$REPO/a"; G add a
run --yes amend -m "second, better"
undo
ok "undo an amend: the old commit is back" is "$RC $(head_of)" "0 $old"
ok "undo an amend: what it added stays staged" is "$(G status --porcelain) $(cat "$REPO/a")" "M  a more"

# =====================  switch  ===============================================
new switch
run branch create topic
undo
ok "undo a switch" is "$RC $(G branch --show-current)" "0 main"
ok "undo a switch: the new branch still exists" G show-ref -q --verify refs/heads/topic
undo
ok "undo a switch twice" is "$(G branch --show-current)" topic
G checkout -q --detach HEAD~1; G switch -q main
at="$(G rev-parse HEAD~1)"
undo
ok "undo a switch away from a bare commit" is "$RC $(head_of) $(G branch --show-current)" "0 $at "
G switch -q topic; G switch -q main; G branch -q -D topic
undo
ok "the previous branch is gone: exit 8" is "$RC $(G branch --show-current)" "8 main"

# =====================  merge, cherry-pick, revert  ===========================
new merge
G switch -q -c side; commit b b side; G switch -q main; commit c c third
before="$(head_of)"
run --yes merge side
echo unsaved >"$REPO/a"
undo
ok "undo a merge" is "$RC $(head_of)" "0 $before"
ok "undo a merge: its files are gone" test ! -e "$REPO/b"
ok "undo a merge: unsaved edits stay" is "$(cat "$REPO/a")" unsaved
G checkout -q -- a
G cherry-pick side >/dev/null 2>&1
undo
ok "undo a cherry-pick" is "$RC $(head_of) $(G status --porcelain)" "0 $before "
G revert --no-edit HEAD >/dev/null 2>&1
undo
ok "undo a revert" is "$RC $(head_of) $(cat "$REPO/c")" "0 $before c"

# An edit in a file that the undo must change: Git refuses, nothing is lost
G merge -q --no-edit side >/dev/null 2>&1
merged="$(head_of)"
echo mine >"$REPO/b"
undo
ok "an edit in the way: exit 5" is "$RC $(head_of)" "5 $merged"
ok "an edit in the way: kept" is "$(cat "$REPO/b")" mine
G checkout -q -- b
echo staged >"$REPO/a"; G add a; echo later >"$REPO/a"
undo
ok "staged changes that could be lost: exit 8" is "$RC $(head_of) $(G show :a) $(cat "$REPO/a")" "8 $merged staged later"

# =====================  rebase  ===============================================
new rebase
G switch -q -c topic HEAD~1; commit t1 1 t1; commit t2 2 t2
before="$(head_of)"
run --yes rebase main
ok "(the rebase worked)" is "$RC $(G rev-parse HEAD~2)" "0 $(G rev-parse main)"
undo
ok "undo a rebase of two commits" is "$RC $(head_of) $(G branch --show-current)" "0 $before topic"

# =====================  reset  ================================================
for mode in --soft --mixed --hard; do
    new "reset$mode"
    commit added yes third
    before="$(state)"
    G reset -q "$mode" HEAD~2
    undo
    ok "undo reset $mode" is "$RC $(state)" "0 $before"
done
new reset-edited
commit added yes third
G reset -q --hard HEAD~1
echo precious >"$REPO/a"
undo
ok "undo reset --hard keeps edits made since" is "$RC $(cat "$REPO/a" "$REPO/added")" $'0 precious\nyes'
G reset -q --hard HEAD~1; G reset -q --hard HEAD~1
echo precious >"$REPO/a"; at="$(head_of)"
undo
ok "undo reset --hard refuses to overwrite an edit" is "$RC $(cat "$REPO/a") $(head_of)" "5 precious $at"

# =====================  remotes  ==============================================
new remote
git init -q --bare "$C2_TEST_SANDBOX/r.git"
G remote add origin "$C2_TEST_SANDBOX/r.git"
G push -q -u origin main
at="$(head_of)"
undo
ok "a published commit: exit 8" is "$RC $(head_of)" "8 $at"
ok "a published commit: suggests revert" has "$OUT" "c2 revert"
git clone -q "$C2_TEST_SANDBOX/r.git" "$C2_TEST_SANDBOX/other"
git -C "$C2_TEST_SANDBOX/other" commit -q --allow-empty -m theirs
git -C "$C2_TEST_SANDBOX/other" push -q
run --yes pull
ok "(the pull worked)" is "$(G log -1 --format=%s)" theirs
undo
ok "undo a pull that only moved the branch" is "$RC $(head_of)" "0 $at"

# =====================  asking, refusing  =====================================
new ask
at="$(head_of)"
run undo
ok "no terminal and no --yes: exit 2, nothing done" is "$RC $(head_of)" "2 $at"
run --dry-run undo
ok "--dry-run shows the command and does nothing" is "$RC $(head_of)" "0 $at"
ok "--dry-run names the step" has "$OUT" "Commit: second"
run undo extra
ok "an argument: exit 2" is "$RC" 2
run undo --help
ok "help" has "$OUT" "c2 undo"
REPO="$C2_TEST_SANDBOX/first"; git init -q -b main "$REPO"
undo
ok "no commits: exit 8" is "$RC" 8
commit a one first
undo
ok "the first commit: exit 8" is "$RC $(G rev-list --count HEAD)" "8 1"
new conflict
G switch -q -c side HEAD~1; commit a other side; G switch -q main
G merge side >/dev/null 2>&1 || true
undo
ok "an unfinished merge: exit 8 and says how" is "$RC $([[ "$OUT" == *"c2 merge abort"* ]] && echo yes)" "8 yes"
new evil
printf 'x\n' >"$REPO/a"; G commit -q -am $'title \033]0;pwn\007'
run --dry-run undo
ok "control characters in a message are not printed" is "$RC $([[ "$OUT" == *$'\033]'* ]] && echo raw)" "0 "

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
