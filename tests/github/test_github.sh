#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/github/test_github.sh
#
# c2 github auth / pull-request with a fake gh (tests/github/fake-gh) and local
# bare remotes. Never contacts GitHub and never sees the real login.
# ==============================================================================
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../git-config/prelude.sh"

mkdir "$C2_TEST_SANDBOX/bin"
cp "$ROOT/tests/github/fake-gh" "$C2_TEST_SANDBOX/bin/gh"
chmod +x "$C2_TEST_SANDBOX/bin/gh"
export PATH="$C2_TEST_SANDBOX/bin:$PATH"
export FAKE_GH_LOG="$C2_TEST_SANDBOX/gh.log" FAKE_GH_AUTH=yes FAKE_GH_FAIL=""
unset GH_TOKEN GITHUB_TOKEN

calls() { grep -v '\[auth\]\[status\]' "$FAKE_GH_LOG" || true; } # without login checks
reset() { : >"$FAKE_GH_LOG"; }
gh2() { reset; c2_run "$REPO" "$@"; }
# $1 = typed answers, $2.. = module function and arguments, terminal stubbed
interactive() {
    local input="$1"; shift
    reset; RC=0; ERR=""
    OUT="$(printf '%b' "$input" | ROOT="$ROOT" REPO="$REPO" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"
        c2_bootstrap
        c2_load_module github "$1"; shift
        c2_is_interactive() { return 0; }
        cd "$REPO"
        "$@"' _ "$@" 2>&1)" || RC=$?
}
REPO="$(new_repo main-repo)"
reset

# =====================  gh missing, disabled, not logged in  ==================
# A PATH with the tools C2 needs but no gh.
mkdir "$C2_TEST_SANDBOX/nogh"
for tool in bash env git dirname readlink awk sed grep sort tr cut rm cat date head wc basename uname mktemp; do
    if p="$(command -v "$tool")"; then ln -s "$p" "$C2_TEST_SANDBOX/nogh/$tool"; fi
done
if PATH="$C2_TEST_SANDBOX/nogh" bash -c "git --version" >/dev/null 2>&1; then
    for cmd in "github auth" "pr list"; do
        # shellcheck disable=SC2086 # split on purpose
        PATH="$C2_TEST_SANDBOX/nogh" c2_run "$REPO" $cmd
        ok "gh missing: exit 3: $cmd" is "$RC" 3
        ok "gh missing: says how to install: $cmd" has "$ERR" "cli.github.com"
    done
else
    echo "SKIP: cannot build a PATH without gh on this system" >&2
fi
C2_GITHUB_ENABLED=false gh2 pr list
ok "GITHUB_ENABLED=false: exit 6" is "$RC" 6
FAKE_GH_AUTH=no gh2 pr list
ok "not logged in: exit 6" is "$RC" 6
ok "not logged in: names the login command" has "$ERR" "c2 github auth login"
ok "not logged in: nothing else was run" is "$(calls)" ""

# =====================  auth  =================================================
gh2 github auth
ok "auth shows the status: exit 0" is "$RC" 0
ok "auth shows the status: account" has "$OUT" "tester"
ok "auth never asks gh for the token" lacks "$(<"$FAKE_GH_LOG")" "token"
FAKE_GH_AUTH=no gh2 github auth status
ok "auth status when logged out: exit 6" is "$RC" 6
gh2 github auth login
ok "auth login without a terminal: exit 2" is "$RC" 2
gh2 github auth logout
ok "auth logout without --yes: cancelled (7)" is "$RC" 7
gh2 github auth setup-git
ok "auth setup-git without --yes: cancelled (7)" is "$RC" 7
gh2 --dry-run github auth logout
ok "auth logout dry-run: exit 0" is "$RC" 0
gh2 github auth bogus
ok "auth unknown action: exit 2" is "$RC" 2
gh2 github auth status extra
ok "auth extra argument: exit 2" is "$RC" 2
gh2 --yes github auth logout
ok "auth logout with --yes runs gh" has "$(calls)" "[auth][logout]"
interactive '' auth c2_github_auth login
ok "auth login on a terminal runs gh's own flow" has "$(calls)" "[auth][login]"
FAKE_GH_FAIL="auth logout" gh2 --yes github auth logout
ok "auth: a failing gh exits 6" is "$RC" 6
ok "auth: a failing gh is not reported as success" lacks "$OUT$ERR" "Logged out"

# =====================  pr list / status / view / checkout  ===================
gh2 pr
ok "bare c2 pr lists" is "$RC/$(calls)" "0/prompt= [pr][list]"
gh2 github pull-request status
ok "pull-request status" has "$(calls)" "[pr][status]"
gh2 pr view
ok "pr view without a number" is "$(calls)" "prompt= [pr][view]"
gh2 pr view '#42'
ok "pr view accepts #42" has "$(calls)" "[pr][view][42]"
gh2 pr checkout 7
ok "pr checkout runs gh" has "$(calls)" "[pr][checkout][7]"
gh2 --dry-run pr checkout 7
ok "pr checkout dry-run runs nothing" is "$RC/$(calls)" "0/"
FAKE_GH_FAIL="pr list" gh2 pr list
ok "pr list: a failing gh exits 6" is "$RC" 6
for bad in "pr checkout" "pr checkout abc" "pr view 1 2" "pr list 5" "pr bogus" "pr list --draft" "pr create --title" "pr --bogus"; do
    # shellcheck disable=SC2086 # split on purpose
    gh2 $bad
    ok "usage error (2), nothing run: $bad" is "$RC/$(calls)" "2/"
done
c2_run "$(new_dir plain)" pr list
ok "pr outside a repository: exit 8" is "$RC" 8

# =====================  pr create  ============================================
REMOTE="$C2_TEST_SANDBOX/r.git"
git init -q --bare "$REMOTE"
REPO="$(new_repo pr-repo)"
g() { git -C "$REPO" "$@"; }
on_remote() { git -C "$REMOTE" rev-parse -q --verify "refs/heads/$1" || true; }
g remote add origin "$REMOTE"
g push -q -u origin main

gh2 --yes pr create --fill
ok "create on the base branch: exit 8" is "$RC" 8
g switch -q -c work --track origin/main
gh2 --yes pr create --fill
ok "create without new commits: exit 8" is "$RC" 8
printf 'x\n' >"$REPO/x"; g add x; g commit -q -m "add x"

gh2 pr create --fill
ok "create without --yes or a terminal: exit 2" is "$RC" 2
gh2 --yes pr create
ok "create without a title: exit 2" is "$RC" 2
gh2 --yes pr create --title "  "
ok "create with a blank title: exit 2" is "$RC" 2
FAKE_GH_AUTH=no gh2 --yes pr create --fill
ok "create when logged out: exit 6" is "$RC" 6
gh2 --dry-run pr create --fill
ok "create dry-run: exit 0" is "$RC" 0
ok "create dry-run shows the command" has "$OUT$ERR" "gh pr create --base main --fill"
ok "none of these pushed or called gh" is "$(on_remote work)/$(calls)" "/"
interactive 'My title\n\nn\n' pull-request c2_github_pull_request create
ok "declining the push: exit 7" is "$RC" 7
ok "declining the push: nothing pushed or created" is "$(on_remote work)/$(calls)" "/"
interactive 'My title\nSome text\ny\nn\n' pull-request c2_github_pull_request create
ok "declining the pull request: exit 7" is "$RC" 7
ok "declining the pull request: pushed, not created" is "$(on_remote work)/$(calls)" "$(g rev-parse work)/"
ok "the branch now has its own upstream" is "$(g rev-parse --abbrev-ref '@{upstream}')" "origin/work"
interactive 'My title\nSome text\ny\n' pull-request c2_github_pull_request create
ok "already pushed: asks once, then creates" is "$RC/$(calls)" \
    "0/prompt=1 [pr][create][--base][main][--title][My title][--body][Some text]"

printf 'y\n' >"$REPO/x"; g commit -q -am "more"
gh2 --yes pr create --title 'a "b" $(c)' --draft --base dev
ok "new commits are pushed first" is "$(on_remote work)" "$(g rev-parse work)"
ok "options reach gh unchanged" is "$(calls)" 'prompt=1 [pr][create][--base][dev][--title][a "b" $(c)][--body][][--draft]'
gh2 --yes pr create --fill
ok "--fill leaves title and body to gh" is "$(calls)" "prompt=1 [pr][create][--base][main][--fill]"
printf 'dirty\n' >"$REPO/x"
gh2 --yes pr create --fill
ok "uncommitted changes are pointed out" has "$OUT$ERR" "uncommitted changes"
g checkout -q x
FAKE_GH_FAIL="pr create" gh2 --yes pr create --fill
ok "create: a failing gh exits 6" is "$RC" 6
ok "create: a failing gh is not reported as success" lacks "$OUT$ERR" "Pull request opened"

g commit -q --amend -m "rewritten"
gh2 --yes pr create --fill
ok "rejected push: exit 5, no pull request" is "$RC/$(calls)" "5/"
g remote rename origin other
g branch --unset-upstream
gh2 --yes pr create --fill
ok "no such remote: exit 8" is "$RC" 8

finish
