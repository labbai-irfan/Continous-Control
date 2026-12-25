#!/usr/bin/env bash
# ==============================================================================
# C2 — repository | status
# File: lib/repository/status.sh
#
# USER COMMAND
#   c2 status [--long | -s | --short | --json]   (also: c2 repository status)
#
# THIS FILE ONLY STEERS: options, order of work, exit status, help.
#   1. Parse options.                 3. Print text, short or JSON.
#   2. Collect (read-only).
#
# FILES
#   lib/repository/status.sh   this file
#   lib/status/collect.sh      checks the work tree, adds root, HEAD, operations,
#                              upstream relation
#   lib/status/render.sh       prints the result store (text, short, JSON)
#   lib/changes/files.sh       the shared parser of `git status -z --branch`
#                              (also used by stage, unstage, restore, diff)
#
# READ-ONLY: no write, no fetch, no network, no `.c2/config`, no bootstrap.
# Informational output goes to STDOUT; errors go to stderr (c2_die).
#
# EXIT STATUS
#   0 printed (dirty, conflicts, detached and no upstream are states, not errors)
#   2 bad arguments   5 Git cannot read the status
#   8 not a repository, or a bare repository
# ==============================================================================

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module status collect
c2_load_module status render

_C2_STATUS_MODE="default"

c2_repository_status_help() {
    cat <<'HELP'
Usage:
  c2 status [--short | --long | --json]

Show where the repository stands: the branch (or the commit when HEAD is
detached), the upstream and how far ahead or behind it is, any merge, rebase,
cherry-pick, revert, am or bisect in progress, and the changed files.

Options:
  -s, --short  One line per path, like "git status --short": the first
               column is the staged state, the second the unstaged state
  --long       The summary plus the root, the full commit and the complete
               "git status" output
  --json       The same facts as JSON on stdout (for scripts)
  -h, --help   Show this help

Examples:
  c2 status
  c2 status --short
  c2 status --json

Counts (a path can be both staged and unstaged, so they do not add up):
  Staged     paths with a change in the index
  Unstaged   tracked paths with a change in the working tree
  Untracked  new paths Git does not track
  Conflicts  paths with an unresolved merge conflict (counted only here)

Warnings:
  None (read-only). Nothing is fetched, so ahead/behind use the upstream as
  last fetched. File names with control characters are shown escaped (\n, \t);
  --json has them exactly.
HELP
}

# ==============================================================================
# SMALL HELPERS
# ==============================================================================

_c2_status_set_mode() {
    local new="${1:-default}" flag="${2:-}"
    if [[ "$_C2_STATUS_MODE" != "default" && "$_C2_STATUS_MODE" != "$new" ]]; then
        c2_die "$E_USAGE" "Options --short, --long and --json cannot be combined: $flag" \
            "Run: c2 status --help"
    fi
    _C2_STATUS_MODE="$new"
}

# ==============================================================================
# COMMAND
# ==============================================================================

c2_repository_status() {
    _C2_STATUS_MODE="default"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help)
                c2_repository_status_help
                return 0
                ;;
            --long)
                _c2_status_set_mode long "$1"
                shift
                ;;
            -s | --short)
                _c2_status_set_mode short "$1"
                shift
                ;;
            --json)
                _c2_status_set_mode json "$1"
                shift
                ;;
            --)
                shift
                if [[ $# -gt 0 ]]; then
                    c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 status --help"
                fi
                ;;
            -*)
                c2_die_unknown_option "$1" "c2 status --help"
                ;;
            *)
                c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 status --help"
                ;;
        esac
    done

    c2_status_collect

    case "$_C2_STATUS_MODE" in
        default) c2_status_print_text false ;;
        long) c2_status_print_text true ;;
        short) c2_status_print_short ;;
        json) c2_status_print_json ;;
        *) c2_die "$E_GENERAL" "Internal error: unknown status mode '$_C2_STATUS_MODE'." ;;
    esac
    return 0
}
