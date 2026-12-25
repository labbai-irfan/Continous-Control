#!/usr/bin/env bash
# ==============================================================================
# C2 — worktree group | c2 worktree list  (read-only)
# Router: c2 worktree list  ->  c2_worktree_list
# Lists the working folders linked to this repository. No pager.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_worktree_list_help() {
    cat <<'HELP'
Usage:
  c2 worktree list

List the working folders linked to this repository.

Options:
  -h, --help  Show this help

Examples:
  c2 worktree list

Warnings:
  None (read-only).
HELP
}

c2_worktree_list() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_worktree_list_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 worktree list --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 worktree list --help" ;;
        esac
    done

    c2_require_repo
    c2_section "Worktrees"
    c2_git_read --no-pager worktree list
}
