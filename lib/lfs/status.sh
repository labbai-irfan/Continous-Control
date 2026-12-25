#!/usr/bin/env bash
# ==============================================================================
# C2 — lfs group | c2 lfs status  (read-only)
# Router: c2_lfs_status
#
# Exit codes: 0; 2 usage; 3 git-lfs missing; 5 git failed; 8 not a repository.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module lfs common

c2_lfs_status_help() {
    cat <<'HELP'
Usage:
  c2 lfs status

Show LFS status, the files stored with LFS, and the LFS endpoint.

Options:
  -h, --help  Show this help

Examples:
  c2 lfs status

Warnings:
  None (read-only). Requires git-lfs.
HELP
}

c2_lfs_status() {
    if (($# > 0)); then
        case "$1" in
            -h | --help) c2_lfs_status_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 lfs status --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 lfs status --help" ;;
        esac
    fi
    c2_require_repo
    _c2_lfs_require

    local endpoint=""
    endpoint="$(git lfs env 2>/dev/null | sed -n 's/^Endpoint[^=]*=//p' | head -n 1)"
    c2_section "Git LFS"
    c2_kv "Set up" "$(_c2_lfs_is_set_up && echo yes || echo 'no (run: c2 lfs install)')"
    c2_kv "Endpoint" "$(c2_redact_url "${endpoint:-none}")"
    if _c2_lfs_hook_in_the_way; then _c2_lfs_warn_hook; fi
    if ! c2_has_commits; then
        c2_info "There are no commits yet, so nothing is stored with LFS."
        return 0
    fi
    c2_git_read lfs status || c2_die "$E_GIT" "Git LFS could not show the status (see above)."

    local files=""
    files="$(git lfs ls-files --size)" || c2_die "$E_GIT" "Git LFS could not list the files (see above)."
    c2_section "Files stored with LFS"
    if [[ -n "$files" ]]; then
        printf '%s\n' "$files"
        c2_info "* = the content is here;  - = only a pointer, get it with:  c2 lfs sync"
    else
        c2_info "None in the current commit."
    fi
}
