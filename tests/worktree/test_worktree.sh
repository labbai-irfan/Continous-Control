#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/worktree/test_worktree.sh
#
# c2 worktree list / create / remove / prune. Real c2.sh, isolated config,
# throwaway repo. Worktrees live in the sandbox. Local only.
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
G() { git -C "$REPO" "$@"; }
# a second branch to check out in a worktree
G branch other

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

# =====================  list  ================================================
run worktree list
ok "list exits 0" is "$RC" 0
ok "list shows the main worktree" has "$OUT" "repo"
run worktree
ok "bare 'c2 worktree' defaults to list (exit 0)" is "$RC" 0

# =====================  create  ==============================================
run worktree create
ok "create without a path exits 2" is "$RC" 2

run --dry-run worktree create "$SB/wt-dry" other
ok "create dry-run exits 0" is "$RC" 0
ok "create dry-run made no folder" bash -c '[[ ! -e "'"$SB"'/wt-dry" ]]'

run worktree create "$SB/wt2" other
ok "create (existing branch) exits 0" is "$RC" 0
ok "create made the folder" bash -c '[[ -d "'"$SB"'/wt2" ]]'

run worktree create "$SB/wt-new" --new-branch feat main
ok "create --new-branch exits 0" is "$RC" 0
ok "create --new-branch made the folder" bash -c '[[ -d "'"$SB"'/wt-new" ]]'
ok "create --new-branch created the branch" bash -c 'git -C "'"$REPO"'" show-ref --verify --quiet refs/heads/feat'

run worktree create "$SB/wt2" other
ok "create at an existing path exits 4" is "$RC" 4

run worktree create "$SB/wt-x" no-such-branch
ok "create with unknown branch exits 4" is "$RC" 4

run worktree create "$SB/wt-y" --new-branch feat
ok "create --new-branch with an existing name exits 4" is "$RC" 4

# a branch already checked out elsewhere cannot be checked out again
run worktree create "$SB/wt-main" main
ok "create a branch already checked out exits 5" is "$RC" 5

run worktree list
ok "list shows a new worktree" has "$OUT" "wt2"

# =====================  remove  ==============================================
run worktree remove "$SB/wt2"
ok "remove without --yes: cancelled (7)" is "$RC" 7
ok "remove without --yes: folder still there" bash -c '[[ -d "'"$SB"'/wt2" ]]'

run --yes worktree remove "$SB/wt2"
ok "remove with --yes exits 0" is "$RC" 0
ok "remove deleted the folder" bash -c '[[ ! -d "'"$SB"'/wt2" ]]'

run --yes worktree remove "$SB/not-a-worktree"
ok "remove a non-worktree exits 4" is "$RC" 4

# =====================  prune  ===============================================
# delete a worktree folder by hand, then prune its record
rm -rf "$SB/wt-new"
run --yes worktree prune
ok "prune exits 0" is "$RC" 0
ok "prune reports the removed record" has "$OUT$ERR" "wt-new"

run --yes worktree prune
ok "prune again exits 0" is "$RC" 0
ok "prune (clean) says nothing to prune" has "$OUT$ERR" "Nothing to prune"

echo "Passed: $_pass  Failed: $_fail"
[[ "$_fail" -eq 0 ]]
