#!/usr/bin/env bash
# ==============================================================================
# C2 — rebase group | c2 rebase skip  (DESTRUCTIVE)
# Router: c2_rebase_skip
# Drops the commit currently being replayed and continues the rebase. That
# commit's changes are removed from the branch, so it confirms first.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_rebase_skip_help() {
    cat <<'HELP'
Usage:
  c2 rebase skip

Drop the commit currently being replayed and continue the rebase.

Options:
  -h, --help  Show this help

Examples:
  c2 rebase skip

Warnings:
  DESTRUCTIVE: that commit's changes are removed from the branch. Asks first.
HELP
}

_c2_rebase_in_progress() {
    [[ -d "$(git rev-parse --git-path rebase-merge 2>/dev/null)" ]] ||
        [[ -d "$(git rev-parse --git-path rebase-apply 2>/dev/null)" ]]
}

c2_rebase_skip() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_rebase_skip_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 rebase skip --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 rebase skip --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 rebase skip --help" ;;
        esac
    done

    c2_require_repo
    _c2_rebase_in_progress ||
        c2_die "$E_REPO_STATE" "No rebase is in progress." "" "Nothing to skip."

    c2_section "Skip commit"
    c2_confirm_destructive "Drop the commit currently being replayed and continue the rebase." \
        "$(c2_format_cmd git rebase --skip)"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git rebase --skip"
        return 0
    fi

    local rc=0
    GIT_EDITOR=true c2_git_try rebase --skip || rc=$?
    if ((rc == 0)) && ! _c2_rebase_in_progress; then
        c2_success "Skipped the commit; rebase completed."
        return 0
    fi
    if _c2_rebase_in_progress; then
        c2_die "$E_REPO_STATE" "Skipped it, but a later commit also conflicts." \
            "" "Resolve and stage them, then:  c2 rebase continue" \
            "Or drop this one too:  c2 rebase skip    |    cancel all:  c2 rebase abort"
    fi
    c2_die "$E_GIT" "Rebase could not skip (git exit $rc)."
}
