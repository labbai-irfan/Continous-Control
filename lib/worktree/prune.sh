#!/usr/bin/env bash
# ==============================================================================
# C2 — worktree group | c2 worktree prune
# Router: c2 worktree prune  ->  c2_worktree_prune
#
# Cleans up the records of worktrees whose folders were deleted manually. Shows
# what would be removed and asks first. Removes only bookkeeping — no commits or
# files are lost.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_worktree_prune_help() {
    cat <<'HELP'
Usage:
  c2 worktree prune

Clean up records of worktrees whose folders were deleted manually.

Options:
  -h, --help  Show this help

Examples:
  c2 worktree prune

Warnings:
  Shows what will be removed and asks first.
HELP
}

c2_worktree_prune() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_worktree_prune_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 worktree prune --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 worktree prune --help" ;;
        esac
    done

    c2_require_repo

    local preview=""
    # Git reports these lines on stderr; LC_ALL=C keeps the wording stable.
    preview="$(LC_ALL=C git worktree prune --dry-run --verbose 2>&1 | grep '^Removing ' || true)"

    c2_section "Prune worktrees"
    if [[ -z "$preview" ]]; then
        c2_info "Nothing to prune — all worktree records point at existing folders."
        return 0
    fi
    printf '%s\n' "$preview"

    c2_confirm_or_cancel "Remove the stale worktree record(s) above?" "Y"
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git worktree prune"
        return 0
    fi

    c2_git worktree prune
    c2_success "Pruned stale worktree records."
}
