#!/usr/bin/env bash
# ==============================================================================
# C2 - tests/commits/test_commits.sh
# c2 commit and c2 save (both call c2_commits_commit)
#
# Temporary repositories and an isolated Git configuration only (prelude.sh).
# ==============================================================================
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/../git-config/prelude.sh"

count() { git -C "$1" rev-list --count HEAD 2>/dev/null || echo 0; }
subject() { git -C "$1" log -1 --format=%s 2>/dev/null || true; }

# A repository with one commit and one new file, .c2/config already created so
# `save` does not run the init workflow.
dirty_repo() {
    local repo=""
    repo="$(new_repo "$1")"
    "$ROOT/c2.sh" init --path "$repo" --yes --no-setup >/dev/null 2>&1 </dev/null || true
    git -C "$repo" add -A >/dev/null 2>&1
    git -C "$repo" commit -q -m "baseline" >/dev/null 2>&1 || true
    printf 'change\n' >"$repo/file.txt"
    printf '%s' "$repo"
}

test_commit_creates_one_commit() {
    local repo="" before=""
    repo="$(dirty_repo commit-one)"
    before="$(count "$repo")"
    git -C "$repo" add file.txt
    c2_run "$repo" commit -m "Add file"
    ok "commit: exit 0" is "$RC" 0
    ok "commit: exactly one new commit" is "$(count "$repo")" "$((before + 1))"
    ok "commit: message stored" is "$(subject "$repo")" "Add file"
    ok "commit: reports success" has "$OUT$ERR" "Committed"
}

test_commit_requires_message_without_terminal() {
    local repo="" before=""
    repo="$(dirty_repo commit-nomsg)"
    git -C "$repo" add file.txt
    before="$(count "$repo")"
    c2_run "$repo" commit
    ok "commit without -m and no terminal: exit 2" is "$RC" 2
    ok "commit without -m: no commit" is "$(count "$repo")" "$before"
    c2_run "$repo" commit -m ""
    ok "commit with empty message: exit 2" is "$RC" 2
    c2_run "$repo" commit -m "   "
    ok "commit with blank message: exit 2" is "$RC" 2
    c2_run "$repo" commit -m
    ok "commit with -m and no value: exit 2" is "$RC" 2
    ok "usage errors create no commit" is "$(count "$repo")" "$before"
}

test_commit_nothing_staged() {
    local repo="" before=""
    repo="$(dirty_repo commit-empty)"
    before="$(count "$repo")"
    c2_run "$repo" commit -m "nothing"
    ok "commit with nothing staged: exit 8" is "$RC" 8
    ok "nothing staged: explains how to stage" has "$ERR" "c2 stage"
    ok "nothing staged: no commit" is "$(count "$repo")" "$before"
    ok "commit never stages by itself" is "$(git -C "$repo" diff --cached --name-only)" ""
}

test_commit_all() {
    local repo="" before=""
    repo="$(dirty_repo commit-all)"
    before="$(count "$repo")"
    c2_run "$repo" commit --all -m "Everything"
    ok "commit --all: exit 0" is "$RC" 0
    ok "commit --all: one commit" is "$(count "$repo")" "$((before + 1))"
    ok "commit --all: file committed" is "$(git -C "$repo" show --name-only --format= HEAD)" "file.txt"
}

test_commit_dry_run() {
    local repo="" before=""
    repo="$(dirty_repo commit-dry)"
    git -C "$repo" add file.txt
    before="$(count "$repo")"
    c2_run "$repo" --dry-run commit -m "preview"
    ok "dry-run commit: exit 0" is "$RC" 0
    ok "dry-run commit prints the command" has "$OUT" "[dry-run]"
    ok "dry-run commit creates nothing" is "$(count "$repo")" "$before"
    c2_run "$repo" --dry-run commit --all -m "preview"
    ok "dry-run commit --all: exit 0" is "$RC" 0
    ok "dry-run commit --all stages nothing" is "$(git -C "$repo" diff --cached --name-only)" "file.txt"
}

test_commit_hook_failure_propagates() {
    local repo="" before=""
    repo="$(dirty_repo commit-hook)"
    git -C "$repo" add file.txt
    before="$(count "$repo")"
    mkdir -p "$repo/.git/hooks"
    printf '#!/bin/sh\necho "hook says no" >&2\nexit 1\n' >"$repo/.git/hooks/pre-commit"
    chmod +x "$repo/.git/hooks/pre-commit"
    c2_run "$repo" commit -m "blocked by hook"
    ok "failing hook: exit 5" is "$RC" 5
    ok "failing hook: no commit" is "$(count "$repo")" "$before"
    ok "failing hook: success is not reported" lacks "$OUT$ERR" "Committed"
    ok "failing hook: staged changes are kept" is "$(git -C "$repo" diff --cached --name-only)" "file.txt"
}

test_commit_conventional() {
    local repo="" before=""
    repo="$(dirty_repo commit-conv)"
    git -C "$repo" add file.txt
    before="$(count "$repo")"
    export C2_CONVENTIONAL_COMMITS=true
    c2_run "$repo" commit -m "not conventional"
    ok "conventional: bad message exit 2" is "$RC" 2
    ok "conventional: bad message no commit" is "$(count "$repo")" "$before"
    c2_run "$repo" commit -m "fix(auth): handle expired tokens"
    unset C2_CONVENTIONAL_COMMITS
    ok "conventional: good message commits" is "$(count "$repo")" "$((before + 1))"
}

test_commit_routing_and_help() {
    local repo=""
    repo="$(new_repo commit-route)"
    c2_run "$repo" commit --help
    ok "commit --help: exit 0" is "$RC" 0
    ok "commit --help has usage" has "$OUT" "c2 commit [-m MSG]"
    c2_run "$repo" commit --bogus
    ok "commit unknown option: exit 2" is "$RC" 2
    c2_run "$C2_TEST_SANDBOX" commit -m x
    ok "commit outside a repository: exit 8" is "$RC" 8
}

test_commit_unborn_repository() {
    local repo="$C2_TEST_SANDBOX/commit-unborn"
    git init -q "$repo"
    printf 'a\n' >"$repo/a.txt"
    git -C "$repo" add a.txt
    c2_run "$repo" commit -m "first"
    ok "first commit in an empty repository: exit 0" is "$RC" 0
    ok "first commit created" is "$(count "$repo")" 1
}

test_save_creates_one_commit() {
    local repo="" before=""
    repo="$(dirty_repo save-one)"
    before="$(count "$repo")"
    c2_run "$repo" save -m "Saved work"
    ok "save -m without a terminal: exit 0" is "$RC" 0
    ok "save: exactly one new commit" is "$(count "$repo")" "$((before + 1))"
    ok "save: message stored" is "$(subject "$repo")" "Saved work"
    ok "save: stages everything without a terminal (documented)" is "$(git -C "$repo" status --porcelain)" ""
}

test_save_documented_flags() {
    local repo="" before=""
    repo="$(dirty_repo save-yes)"
    before="$(count "$repo")"
    c2_run "$repo" save --yes -m "automated save"
    ok "save --yes -m (documented form): exit 0" is "$RC" 0
    ok "save --yes: one commit" is "$(count "$repo")" "$((before + 1))"
}

test_save_requires_message_and_dry_run() {
    local repo="" before=""
    repo="$(dirty_repo save-nomsg)"
    before="$(count "$repo")"
    c2_run "$repo" save
    ok "save without -m and no terminal: exit 2" is "$RC" 2
    ok "save without message: no commit" is "$(count "$repo")" "$before"

    c2_run "$repo" --dry-run save -m "preview"
    ok "dry-run save: exit 0" is "$RC" 0
    ok "dry-run save: no commit" is "$(count "$repo")" "$before"
    ok "dry-run save: nothing staged" is "$(git -C "$repo" diff --cached --name-only)" ""
}

test_save_clean_tree() {
    local repo="" before=""
    repo="$(dirty_repo save-clean)"
    git -C "$repo" add -A
    git -C "$repo" commit -q -m "tidy"
    before="$(count "$repo")"
    c2_run "$repo" save -m "nothing to save"
    ok "save on a clean tree: exit 0" is "$RC" 0
    ok "save on a clean tree: says so" has "$OUT$ERR" "Nothing to save"
    ok "save on a clean tree: no commit" is "$(count "$repo")" "$before"
}

test_save_hook_failure_propagates() {
    local repo="" before=""
    repo="$(dirty_repo save-hook)"
    before="$(count "$repo")"
    mkdir -p "$repo/.git/hooks"
    printf '#!/bin/sh\nexit 1\n' >"$repo/.git/hooks/pre-commit"
    chmod +x "$repo/.git/hooks/pre-commit"
    c2_run "$repo" save -m "blocked"
    ok "save with a failing hook: exit 5" is "$RC" 5
    ok "save with a failing hook: no commit" is "$(count "$repo")" "$before"
    ok "save with a failing hook: no success message" lacks "$OUT$ERR" "Committed"
}

test_one_commit_implementation() {
    local hits=""
    hits="$(grep -rln --include='*.sh' -E '^[^#]*c2_git(_try)? (-C [^ ]+ )?commit ' "$ROOT/lib" 2>/dev/null |
        grep -v 'lib/commits/commit.sh' || true)"
    ok "no other module runs git commit" is "$hits" ""
    ok "save has no declare -F fallback" test "$(grep -c 'declare -F c2_commits_commit' "$ROOT/lib/workflows/save.sh" || true)" -eq 0
    ok "save calls c2_commits_commit" test "$(grep -c 'c2_commits_commit -m' "$ROOT/lib/workflows/save.sh")" -ge 1
}

test_commit_cancel_without_message_input() {
    local repo="" before="" rc=0 out=""
    repo="$(dirty_repo commit-cancel)"
    git -C "$repo" add file.txt
    before="$(count "$repo")"
    # Terminal checks stubbed so the prompt runs; empty input = cancel.
    out="$(printf '\n' | ROOT="$ROOT" REPO="$repo" bash --norc --noprofile -c '
        source "$ROOT/lib/core/common.sh"
        c2_bootstrap
        c2_load_module commits commit
        c2_is_interactive() { return 0; }
        cd "$REPO"
        c2_commits_commit
    ' 2>&1)" || rc=$?
    OUT="$out"
    ERR=""
    RC="$rc"
    ok "empty message at the prompt cancels (exit 7)" is "$rc" 7
    ok "cancelled prompt creates no commit" is "$(count "$repo")" "$before"
}

test_real_git_config_untouched() {
    ok "tests ran against the sandbox global config" is "$GIT_CONFIG_GLOBAL" "$GLOBAL_CFG"
    ok "the sandbox global config lives inside the sandbox" has "$GLOBAL_CFG" "$C2_TEST_SANDBOX"
}

test_commit_creates_one_commit
test_commit_requires_message_without_terminal
test_commit_nothing_staged
test_commit_all
test_commit_dry_run
test_commit_hook_failure_propagates
test_commit_conventional
test_commit_routing_and_help
test_commit_unborn_repository
test_save_creates_one_commit
test_save_documented_flags
test_save_requires_message_and_dry_run
test_save_clean_tree
test_save_hook_failure_propagates
test_one_commit_implementation
test_commit_cancel_without_message_input
test_real_git_config_untouched

finish
