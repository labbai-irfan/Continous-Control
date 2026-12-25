#!/usr/bin/env bash
# ==============================================================================
# C2 — merge group | c2 merge abort  (DESTRUCTIVE)
# Router: c2_merge_abort
# Cancels an in-progress merge and restores the pre-merge state. Any conflict
# resolutions made so far are lost, so it confirms first.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_merge_abort_help() {
    cat <<'HELP'
Usage:
  c2 merge abort

Cancel the merge and return to the state before it started.

Options:
  -h, --help  Show this help

Examples:
  c2 merge abort

Warnings:
  DESTRUCTIVE: conflict resolutions made so far are lost. Asks first.
HELP
}

c2_merge_abort() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_merge_abort_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge abort --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 merge abort --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge abort --help" ;;
        esac
    done

    c2_require_repo
    git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1 ||
        c2_die "$E_REPO_STATE" "No merge is in progress." "" "Nothing to abort."

    c2_section "Abort merge"
    c2_confirm_destructive "Cancel the merge and discard any conflict resolutions made so far." \
        "$(c2_format_cmd git merge --abort)"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git merge --abort"
        return 0
    fi

    c2_git merge --abort
    c2_success "Merge aborted; back to the state before it started."
}
