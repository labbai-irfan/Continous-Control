#!/usr/bin/env bash
# ==============================================================================
# C2 — submodules group | c2 submodule sync
# Router: c2 submodule sync  ->  c2_submodules_sync
# Updates submodule URLs in .git/config after they changed in .gitmodules.
# Purely local — does not contact the network. Follow with c2 submodule update.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_submodules_sync_help() {
    cat <<'HELP'
Usage:
  c2 submodule sync

Update submodule URLs after they changed in .gitmodules.

Options:
  -h, --help  Show this help

Examples:
  c2 submodule sync

Warnings:
  None. Run c2 submodule update afterwards.
HELP
}

c2_submodules_sync() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_submodules_sync_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 submodule sync --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 submodule sync --help" ;;
        esac
    done

    c2_require_repo
    local root=""
    root="$(c2_repo_root)"
    [[ -f "$root/.gitmodules" ]] || c2_die "$E_REPO_STATE" "No .gitmodules file; nothing to sync."

    c2_section "Sync submodule URLs"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git submodule sync --recursive"
        return 0
    fi

    c2_run_redacted c2_git submodule sync --recursive || exit $?
    c2_success "Synced.  Download with:  c2 submodule update"
}
