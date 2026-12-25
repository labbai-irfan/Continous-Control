#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/github/test_github.sh
#
# Every c2 github command, and c2 release --draft, with a fake gh (tests/github/fake-gh) and local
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
ok "auth logout without a terminal or --yes: exit 2" is "$RC" 2
ok "auth logout without a terminal: hints --yes" has "$ERR" "c2 --yes github auth logout"
gh2 github auth setup-git
ok "auth setup-git without a terminal or --yes: exit 2" is "$RC" 2
ok "auth setup-git without a terminal: hints --yes" has "$ERR" "c2 --yes github auth setup-git"
ok "neither ran gh" is "$(calls)" ""
interactive 'n\n' auth c2_github_auth logout
ok "auth logout declined: cancelled (7)" is "$RC" 7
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


# =====================  repository  ===========================================
export FAKE_GH_REMOTE=""
REPO="$(new_repo my-app)"
gh2 github repo
ok "bare repo views" is "$RC/$(calls)" "0/prompt= [repo][view]"
gh2 github repo browse
ok "repo browse opens the browser" has "$(calls)" "[repo][view][--web]"
c2_run "$(new_dir plain2)" github repo view o/r
ok "repo view OWNER/REPO works outside a repository" is "$RC" 0
reset; c2_run "$(new_dir plain2)" github repo clone o/r there
ok "repo clone" is "$RC/$(calls)" "0/prompt= [repo][clone][o/r][there]"
for bad in "repo clone" "repo clone nope" "repo view a b" "repo bogus" "repo --push" "repo create --public --private" "repo create a:b"; do
    # shellcheck disable=SC2086 # split on purpose
    gh2 --yes github $bad
    ok "usage error (2), nothing run: $bad" is "$RC/$(calls)" "2/"
done
gh2 github repo create
ok "repo create without --yes or a terminal: exit 2" is "$RC/$(calls)" "2/"
gh2 --dry-run github repo create --push
ok "repo create dry-run runs nothing" is "$RC/$(calls)" "0/"
interactive '\n' repository c2_github_repository create --public
ok "a public repository is not created by just pressing Enter" is "$RC/$(calls)" "7/"
ok "a public repository comes with a warning" has "$OUT" "anyone can see it"
gh2 --yes github repo create
ok "repo create: private, named after the folder" is "$(calls)" \
    "prompt=1 [repo][create][my-app][--private][--source][$(git -C "$REPO" rev-parse --show-toplevel)][--remote][origin]"
ok "repo create without --push pushes nothing" lacks "$OUT$ERR" "Pushed"
FAKE_GH_FAIL="repo create" gh2 --yes github repo create --push
ok "repo create: a failing gh exits 6, nothing pushed" is "$RC" 6
git init -q --bare "$C2_TEST_SANDBOX/new.git"
FAKE_GH_REMOTE="$C2_TEST_SANDBOX/new.git" gh2 --yes github repo create other-name --public --push
ok "repo create --push: exit 0" is "$RC" 0
ok "repo create --public" has "$(calls)" "[other-name][--public]"
ok "repo create --push published the branch" is "$(git -C "$C2_TEST_SANDBOX/new.git" rev-parse main)" "$(git -C "$REPO" rev-parse main)"
gh2 --yes github repo create
ok "repo create when a remote exists: exit 8" is "$RC/$(calls)" "8/"

# =====================  issues  ===============================================
gh2 github issues
ok "bare issues lists" is "$RC/$(calls)" "0/prompt= [issue][list]"
gh2 github issue view '#17'
ok "issues view" has "$(calls)" "[issue][view][17]"
for bad in "issues view" "issues close x" "issues list 3" "issues close 1 --title x" "issues bogus"; do
    # shellcheck disable=SC2086 # split on purpose
    gh2 --yes github $bad
    ok "usage error (2), nothing run: $bad" is "$RC/$(calls)" "2/"
done
gh2 github issues close 17
ok "issues close without --yes or a terminal: exit 2" is "$RC/$(calls)" "2/"
interactive 'n\n' issues c2_github_issues close 17
ok "issues close declined: exit 7" is "$RC/$(calls)" "7/"
gh2 --yes github issues close 17
ok "issues close" is "$RC/$(calls)" "0/prompt=1 [issue][close][17]"
gh2 --yes github issues create
ok "issues create without a title: exit 2" is "$RC/$(calls)" "2/"
gh2 --yes github issues create --title "It's \"broken\"" --body "text"
ok "issues create passes the text unchanged" is "$(calls)" "prompt=1 [issue][create][--title][It's \"broken\"][--body][text]"
interactive 'Typed\n\ny\n' issues c2_github_issues create
ok "issues create asks for the title" has "$(calls)" "[--title][Typed][--body][]"
gh2 --dry-run github issues create --title x
ok "issues create dry-run runs nothing" is "$RC/$(calls)" "0/"

# =====================  actions  ==============================================
gh2 github actions
ok "bare actions lists 10 runs" is "$RC/$(calls)" "0/prompt= [run][list][--limit][10]"
gh2 github actions list --limit 3
ok "actions list --limit" has "$(calls)" "[--limit][3]"
gh2 github actions view 123 --log
ok "actions view --log" has "$(calls)" "[run][view][123][--log]"
gh2 github actions watch 123
ok "actions watch" has "$(calls)" "[run][watch][123]"
gh2 github actions workflows
ok "actions workflows" has "$(calls)" "[workflow][list]"
gh2 github actions rerun 123
ok "actions rerun without --yes or a terminal: exit 2" is "$RC/$(calls)" "2/"
gh2 --yes github actions rerun 123
ok "actions rerun" is "$RC/$(calls)" "0/prompt=1 [run][rerun][123]"
for bad in "actions view" "actions view abc" "actions list --limit 0" "actions list --log" "actions watch 1 --limit 2" "actions bogus"; do
    # shellcheck disable=SC2086 # split on purpose
    gh2 github $bad
    ok "usage error (2), nothing run: $bad" is "$RC/$(calls)" "2/"
done

# =====================  releases  =============================================
gh2 github releases
ok "bare releases lists" is "$RC/$(calls)" "0/prompt= [release][list]"
gh2 github release view v1.0.0
ok "releases view" has "$(calls)" "[release][view][v1.0.0]"
for bad in "releases create" "releases view" "releases create bad..tag" "releases list --draft" "releases bogus"; do
    # shellcheck disable=SC2086 # split on purpose
    gh2 --yes github $bad
    ok "usage error (2), nothing run: $bad" is "$RC/$(calls)" "2/"
done
gh2 github releases create v1.0.0
ok "releases create without --yes or a terminal: exit 2" is "$RC/$(calls)" "2/"
interactive '\n' releases c2_github_releases create v1.0.0
ok "a release is not published by just pressing Enter" is "$RC/$(calls)" "7/"
gh2 --yes github releases create v1.0.0
ok "releases create never lets gh invent the tag" is "$(calls)" \
    "prompt=1 [release][create][v1.0.0][--verify-tag][--title][v1.0.0][--notes][]"
gh2 --yes github releases create v1.0.0 --generate-notes --draft --prerelease
ok "releases create options" has "$(calls)" "[--generate-notes][--draft][--prerelease]"

# =====================  c2 release and GitHub  ================================
tag_there() { git -C "$C2_TEST_SANDBOX/new.git" rev-parse -q --verify "refs/tags/$1" >/dev/null && echo yes || echo no; }
gh2 --yes release v0.1.0
ok "--yes release publishes the tag but no GitHub release" is "$RC/$(tag_there v0.1.0)/$(calls)" "0/yes/"
gh2 --yes release v0.2.0 --draft
ok "--draft creates a draft release" is "$RC/$(tag_there v0.2.0)" "0/yes"
ok "--draft: generated notes, draft" has "$(calls)" "[release][create][v0.2.0][--verify-tag][--title][v0.2.0][--generate-notes][--draft]"
FAKE_GH_AUTH=no gh2 --yes release v0.3.0 --draft
ok "--draft when logged out: exit 6 before tagging" is "$RC/$(git -C "$REPO" tag -l v0.3.0)" "6/"
FAKE_GH_FAIL="release create" gh2 --yes release v0.4.0 --draft
ok "--draft: gh fails: exit 6, tag stays published" is "$RC/$(tag_there v0.4.0)" "6/yes"
ok "--draft: gh fails: says how to retry" has "$ERR" "c2 github releases create v0.4.0 --generate-notes --draft"
gh2 --dry-run release v0.5.0 --draft
ok "--draft dry-run: no tag, no call" is "$RC/$(git -C "$REPO" tag -l v0.5.0)/$(calls)" "0//"
# a GitHub address that git redirects to the local repository, so no network
git -C "$REPO" config "url.$C2_TEST_SANDBOX/new.git.insteadOf" "https://github.com/o/r.git"
git -C "$REPO" remote set-url origin "https://github.com/o/r.git"
run_release() { # typed answers, version
    reset; RC=0; ERR=""
    OUT="$(printf '%b' "$1" | ROOT="$ROOT" REPO="$REPO" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"; c2_bootstrap
        c2_load_module workflows release
        c2_is_interactive() { return 0; }
        cd "$REPO"; c2_workflows_release "$1"' _ "$2" 2>&1)" || RC=$?
}
run_release 'y\n\n' v0.6.0
ok "terminal: Enter does not publish a GitHub release" is "$RC/$(calls)" "0/"
run_release 'y\ny\n' v0.7.0
ok "terminal: yes publishes it" has "$(calls)" "[release][create][v0.7.0][--verify-tag]"
mkdir -p "$C2_TEST_SANDBOX/github"
git init -q --bare "$C2_TEST_SANDBOX/github/r.git"
git -C "$REPO" remote set-url origin "$C2_TEST_SANDBOX/github/r.git"
run_release 'y\ny\n' v0.8.0
ok "terminal: not offered for a remote that only has 'github' in its path" is "$RC/$(calls)" "0/"

finish
