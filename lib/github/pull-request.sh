#!/usr/bin/env bash
# ==============================================================================
# C2 — github group
# File: lib/github/pull-request.sh
#
# USER COMMAND
#   c2 github pull-request  (see --help for flags)
#
# PLAIN ENGLISH
#   GitHub.com features via gh CLI (PRs, issues, Actions). Command: pull-request.
#
# GROUP CONTEXT
#   GitHub.com features via gh CLI (PRs, issues, Actions).
#
# ROUTER CONTRACT
#   Function: c2_github_pull_request "$@"
#   Help:     c2_github_pull_request_help
#   Loaded by: c2_load_module github pull-request
#
# DEPENDENCIES
#   Git; lib/core/*; support libraries per lib/LIBRARY.md when needed.
#
# DANGER
#   See BLUEPRINT.md section 5 (danger level).
#
# FULL FLOW (implement in c2_github_pull_request)
#   1. Parse flags and positional args (-- ends option parsing; paths after).
#   2. c2_require_repo (+ c2_require_branch / c2_require_no_operation as needed).
#   3. If nothing to do -> c2_info and return 0.
#   4. CLI args present -> run without menus; else interactive guide if TTY.
#   5. Use c2_git / c2_git_try for mutations; c2_git_read for output.
#   6. Destructive steps -> c2_confirm / c2_confirm_destructive / c2_confirm_force.
#   7. Print plain-language summary and suggested next command.
#   Details: BLUEPRINT.md section 5 — github / pull-request.
#
# INTERACTIVE UX (recommended for non-coders)
#   - Default: c2 sync / c2 workflow sync for "stay up to date".
#   - Advanced: fetch, pull, push separately (this module).
#   - Use c2_menu; multi-pick: lib/core/picker.sh; domain lists: see lib/LIBRARY.md (e.g. changes/files.sh).
#
# EDGE CASES
#   - Non-TTY without args: E_USAGE with hints (--yes, paths, --all).
#   - --dry-run: c2_git prints [dry-run], no changes.
#   - Merge/rebase in progress: c2_require_no_operation.
#   - No upstream: suggest c2 push --set-upstream or c2 workflow save.
#
# IMPLEMENTATION STATUS
#   PLANNED, NOT IMPLEMENTED. Only the help text exists; this action is not on
#   the router allow-list, so c2 refuses to run it until it is built.
#
# RELATED COMMANDS
#   c2 --help github   |   c2 workflow sync   |   c2 status
#
# MANUAL TESTS
#   Playground repo; c2 --dry-run github
#   See tests/github/ when available.
# ==============================================================================
#
# Implementation notes:
#   - Library guard below — never execute this file directly.
#   - Use only lib/core helpers (MODULE-GUIDE.md).
#
# ------------------------------------------------------------------------------
# c2_github_pull_request
#   See FULL FLOW in the header above.
# ------------------------------------------------------------------------------
#
# ------------------------------------------------------------------------------
# c2_github_pull_request_help
#   Router calls this for -h / --help.
# ------------------------------------------------------------------------------
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

# ==============================================================================
# HELP  (shown by: c2 ... --help)
# ==============================================================================

c2_github_pull_request_help() {
    cat <<'HELP'
Usage:
  c2 github pr [list | status]
  c2 github pr create [--base B] [--title T] [--body TEXT] [--draft] [--fill]
  c2 github pr view [N]
  c2 github pr checkout <N>

Work with pull requests. "pull-request" and "pr" both work.

Options:
  --base B     Branch to merge into (default: DEFAULT_BASE_BRANCH)
  --title T    Pull request title
  --body TEXT  Pull request description
  --draft      Open as a draft
  --fill       Use commit messages for title and description
  -h, --help   Show this help

Examples:
  c2 github pr
  c2 github pr create --fill --draft
  c2 github pr view 42
  c2 github pr checkout 42

Warnings:
  Requires gh. create offers to push your branch first and asks before
  opening the pull request.
HELP
}
