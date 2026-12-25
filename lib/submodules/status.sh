#!/usr/bin/env bash
# ==============================================================================
# C2 — submodules group | c2 submodule status  (read-only)
# Router: c2 submodule status  ->  c2_submodules_status
# Shows each submodule's state: not initialized, in sync, different from the
# expected commit, or conflicted. Reads git submodule status; no network.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_submodules_status_help() {
    cat <<'HELP'
Usage:
  c2 submodule status

Show each submodule's state: not initialized, in sync, different from
the expected commit, or conflicted.

Options:
  -h, --help  Show this help

Examples:
  c2 submodule status

Warnings:
  None (read-only).
HELP
}

c2_submodules_status() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_submodules_status_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 submodule status --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 submodule status --help" ;;
        esac
    done

    c2_require_repo
    local root=""
    root="$(c2_repo_root)"

    c2_section "Submodules"
    if [[ ! -f "$root/.gitmodules" ]]; then
        c2_info "No submodules configured (no .gitmodules file)."
        return 0
    fi

    local raw="" prefix="" rest="" sha="" path="" state="" found=0
    while IFS= read -r raw; do
        [[ -n "$raw" ]] || continue
        found=1
        prefix="${raw:0:1}"
        rest="${raw:1}"
        read -r sha path _ <<<"$rest"
        case "$prefix" in
            ' ') state="in sync" ;;
            '+') state="different commit than expected" ;;
            '-') state="not initialized" ;;
            'U') state="merge conflict" ;;
            *) state="unknown ($prefix)" ;;
        esac
        c2_kv "$path" "$state  (${sha:0:7})"
    done < <(git submodule status --recursive 2>/dev/null)

    if ((found == 0)); then
        c2_info "No submodules registered yet."
        return 0
    fi
    c2_info "Register:  c2 submodule init     Download:  c2 submodule update"
}
