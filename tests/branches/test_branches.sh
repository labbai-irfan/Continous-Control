#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/branches/test_branches.sh
#
# c2 branch list / create / switch. Real c2.sh, isolated config, throwaway repo.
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
git -C "$REPO" branch dev           # a second branch to list / switch to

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
cur() { git -C "$REPO" rev-parse --abbrev-ref HEAD; }
exists() { git -C "$REPO" show-ref --verify --quiet "refs/heads/$1"; }
absent() { ! git -C "$REPO" show-ref --verify --quiet "refs/heads/$1"; }

# --- list (and the bare-group default) ---------------------------------------
run branch list
ok "list exits 0" is "$RC" 0
ok "list shows main" has "$OUT" "main"
ok "list shows dev" has "$OUT" "dev"
ok "list marks the current branch" has "$OUT" "* main"
run branch
ok "bare 'c2 branch' defaults to list (exit 0)" is "$RC" 0

# What there is to send or get, in words.
LR="$SB/list"; c2_test_make_repo "$LR"; git init -q --bare "$SB/list.git"
L() { git -C "$LR" "$@"; }
list() { OUT="$(cd "$LR" && "$ROOT/c2.sh" branch list "$@" 2>&1 </dev/null)"; }
list
ok "no remote: nothing about publishing" is "${OUT##*$'\n'}" "* main"
L remote add origin "$SB/list.git"; L push -q -u origin main 2>/dev/null
list
ok "in sync: no note" is "${OUT##*$'\n'}" "* main -> origin/main"
L branch -q new; L push -q origin main:refs/heads/old 2>/dev/null; L fetch -q; L branch -q old origin/old
L push -q origin :old 2>/dev/null; L fetch -q --prune
L branch -q behind origin/main; L commit -q --allow-empty -m 1; L push -q origin main 2>/dev/null
L commit -q --allow-empty -m 2; L commit -q --allow-empty -m 3
list
ok "to send" has "$OUT" "* main -> origin/main  (2 commits to send)"
ok "to get" has "$OUT" "behind -> origin/main  (1 commit to get)"
ok "not published" has "$OUT" "new  (not published yet)"
ok "gone" has "$OUT" "old -> origin/old  (no longer on the remote)"
L switch -q behind; L commit -q --allow-empty -m 4
list
ok "both" has "$OUT" "* behind -> origin/main  (1 commit to send, 1 commit to get)"
list --remote
ok "remote branches have no note" is "$([[ "$OUT" == *"origin/main"* && "$OUT" != *"("* ]] && echo yes)" yes

# --- create (and switch to it) -----------------------------------------------
run --yes branch create feature/x
ok "create exits 0" is "$RC" 0
ok "create made the branch" exists "feature/x"
ok "create switched to it" is "$(cur)" "feature/x"

run branch create feature/x
ok "create existing branch exits 4" is "$RC" 4

run branch create exp --no-switch
ok "create --no-switch exits 0" is "$RC" 0
ok "create --no-switch made the branch" exists "exp"
ok "create --no-switch stayed on the current branch" is "$(cur)" "feature/x"

run branch create "foo..bar"
ok "invalid branch name is rejected (non-zero)" bash -c '[[ "$1" != 0 ]]' _ "$RC"
ok "invalid branch name was not created" bash -c '! git -C "'"$REPO"'" show-ref --verify --quiet refs/heads/foo..bar'

run --dry-run --yes branch create zzz
ok "dry-run create exits 0" is "$RC" 0
ok "dry-run create made no branch" bash -c '! git -C "'"$REPO"'" show-ref --verify --quiet refs/heads/zzz'

# --- switch ------------------------------------------------------------------
run switch main
ok "switch main exits 0" is "$RC" 0
ok "switch moved HEAD to main" is "$(cur)" "main"

run switch does-not-exist
ok "switch to a missing branch fails (exit 5)" is "$RC" 5

run switch
ok "switch with no name and no terminal exits 2" is "$RC" 2

# --- compare ------------------------------------------------------------------
run branch compare feature/x
ok "compare exits 0" is "$RC" 0
ok "compare shows a header" has "$OUT" "Compare"
run branch compare no-such-branch
ok "compare unknown branch exits 4" is "$RC" 4

# --- rename -------------------------------------------------------------------
run branch rename exp exp2
ok "rename exits 0" is "$RC" 0
ok "rename: new name exists" exists "exp2"
ok "rename: old name gone" absent "exp"
run branch rename exp2 dev
ok "rename to an existing name exits 4" is "$RC" 4

# --- delete -------------------------------------------------------------------
# without --yes (no terminal): the destructive confirm is declined
run branch delete feature/x
ok "delete without --yes: cancelled (exit 7)" is "$RC" 7
ok "delete without --yes: branch still there" exists "feature/x"
# with --yes on a merged branch: deleted
run --yes branch delete feature/x
ok "delete merged with --yes: exit 0" is "$RC" 0
ok "delete merged: branch gone" absent "feature/x"
# cannot delete the current branch
run --yes branch delete main
ok "delete current branch: exit 8" is "$RC" 8
# missing branch
run --yes branch delete no-such-branch
ok "delete missing branch: exit 4" is "$RC" 4
# unmerged branch: safe delete refuses, --force deletes
git -C "$REPO" switch -q -c wip main
printf 'z\n' >"$REPO/z.txt"; git -C "$REPO" add z.txt; git -C "$REPO" commit -qm wipc
git -C "$REPO" switch -q main
run --yes branch delete wip
ok "delete unmerged without --force: exit 8" is "$RC" 8
ok "delete unmerged: branch preserved" exists "wip"
run --yes branch delete wip --force
ok "delete unmerged with --force: exit 0" is "$RC" 0
ok "delete unmerged --force: branch gone" absent "wip"

# --- cleanup ------------------------------------------------------------------
git -C "$REPO" switch -q main
git -C "$REPO" branch merged-a           # merged into main (no new commits)
git -C "$REPO" branch merged-b
git -C "$REPO" switch -q -c keepwip main
printf 'w\n' >"$REPO/w.txt"; git -C "$REPO" add w.txt; git -C "$REPO" commit -qm keepc
git -C "$REPO" switch -q main
# without --yes: the bulk confirm is declined
run branch cleanup --base main
ok "cleanup without --yes: cancelled (exit 7)" is "$RC" 7
ok "cleanup without --yes: merged branch still there" exists "merged-a"
# dry-run deletes nothing
run --dry-run --yes branch cleanup --base main
ok "cleanup dry-run: exit 0" is "$RC" 0
ok "cleanup dry-run: merged branch still there" exists "merged-a"
# real cleanup
run --yes branch cleanup --base main
ok "cleanup: exit 0" is "$RC" 0
ok "cleanup: merged-a deleted" absent "merged-a"
ok "cleanup: merged-b deleted" absent "merged-b"
ok "cleanup: unmerged branch preserved" exists "keepwip"
ok "cleanup: base branch preserved" exists "main"
# unknown base
run --yes branch cleanup --base no-such-base
ok "cleanup unknown base: exit 4" is "$RC" 4

# merged into the base but not into the current branch
git -C "$REPO" switch -q -c basedev main
printf 'b\n' >"$REPO/b.txt"; git -C "$REPO" add b.txt; git -C "$REPO" commit -qm basec
git -C "$REPO" branch in-base-1
git -C "$REPO" branch in-base-2
git -C "$REPO" switch -q main
run --yes branch cleanup --base basedev
ok "cleanup --base other: exit 0" is "$RC" 0
ok "cleanup --base other: first deleted" absent "in-base-1"
ok "cleanup --base other: second deleted" absent "in-base-2"
ok "cleanup --base other: base preserved" exists "basedev"
ok "cleanup --base other: unmerged preserved" exists "keepwip"

# --- a branch checked out in another worktree --------------------------------
git -C "$REPO" switch -q main
git -C "$REPO" branch wt-a
git -C "$REPO" branch wt-b-held
git -C "$REPO" branch wt-c
git -C "$REPO" worktree add -q "$SB/other tree" wt-b-held
run --yes branch delete wt-b-held
ok "delete in-worktree branch: exit 8" is "$RC" 8
ok "delete in-worktree branch: names the worktree" has "$ERR" "other tree"
ok "delete in-worktree branch: no talk of unmerged commits" bash -c '[[ "$1" != *"not merged"* && "$1" != *"--force"* ]]' _ "$ERR"
run --yes branch delete wt-b-held --force
ok "force delete in-worktree branch: exit 8" is "$RC" 8
run --yes branch cleanup --base main
ok "cleanup with a worktree: exit 0" is "$RC" 0
ok "cleanup with a worktree: says it skipped" has "$OUT$ERR" "Skipping 'wt-b-held'"
ok "cleanup with a worktree: kept the held branch" exists "wt-b-held"
ok "cleanup with a worktree: earlier branch deleted" absent "wt-a"
ok "cleanup with a worktree: later branch deleted" absent "wt-c"

# a rebase in another worktree holds a branch without listing it
git -C "$REPO" branch wt-d
git -C "$SB/other tree" commit -q --allow-empty -m held
GIT_SEQUENCE_EDITOR="sed -i.bak 's/^pick/edit/'" git -C "$SB/other tree" rebase -q -i HEAD~1 >/dev/null 2>&1
git -C "$REPO" branch -f wt-e main
git -C "$REPO" merge -q wt-b-held
run --yes branch cleanup --base main
ok "cleanup during a rebase elsewhere: exit 5" is "$RC" 5
ok "cleanup during a rebase elsewhere: later branches deleted" absent "wt-e"
ok "cleanup during a rebase elsewhere: held branch kept" exists "wt-b-held"
run --yes branch delete wt-b-held
ok "delete during a rebase elsewhere: exit 5, not 'unmerged'" bash -c '[[ "$1" == 5 && "$2" != *"not merged"* ]]' _ "$RC" "$ERR"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
