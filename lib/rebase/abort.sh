#!/usr/bin/env bash
# ==============================================================================
# C2 — rebase group | c2 rebase abort  (DESTRUCTIVE)
# Router: c2_rebase_abort
# Cancels an in-progress rebase; the branch returns to exactly how it was before
# the rebase started. Work done during the rebase is discarded, so it confirms.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_rebase_abort_help() {
    cat <<'HELP'
Usage:
  c2 rebase abort

Cancel the rebase; the branch returns to exactly how it was before.

Options:
  -h, --help  Show this help

Examples:
  c2 rebase abort

Warnings:
  Work done during the rebase is discarded. Asks first.
HELP
}

_c2_rebase_in_progress() {
    [[ -d "$(git rev-parse --git-path rebase-merge 2>/dev/null)" ]] ||
        [[ -d "$(git rev-parse --git-path rebase-apply 2>/dev/null)" ]]
}

c2_rebase_abort() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_rebase_abort_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 rebase abort --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 rebase abort --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 rebase abort --help" ;;
        esac
    done

    c2_require_repo
    _c2_rebase_in_progress ||
        c2_die "$E_REPO_STATE" "No rebase is in progress." "" "Nothing to abort."

    c2_section "Abort rebase"
    c2_confirm_destructive "Cancel the rebase and discard any work done during it; the branch returns to how it was before." \
        "$(c2_format_cmd git rebase --abort)"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git rebase --abort"
        return 0
    fi

    c2_git rebase --abort
    c2_success "Rebase aborted; back to the state before it started."
}
