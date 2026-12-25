#!/usr/bin/env bash
# ==============================================================================
# C2 — remotes group | c2 remote list  (read-only)
# Router: c2 remote list  ->  c2_remotes_list
# Lists remotes with their fetch (and differing push) URLs, credentials hidden.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_remotes_list_help() {
    cat <<'HELP'
Usage:
  c2 remote list

List remotes and their URLs. Credentials in URLs are hidden.

Options:
  -v, --verbose  Accepted because Git has it; URLs are always shown
  -h, --help     Show this help

Examples:
  c2 remote list

Warnings:
  None (read-only).
HELP
}

c2_remotes_list() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_remotes_list_help; return 0 ;;
            -v | --verbose) shift ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 remote list --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 remote list --help" ;;
        esac
    done

    c2_require_repo

    local -a names=()
    mapfile -t names < <(git remote)
    c2_section "Remotes"
    if ((${#names[@]} == 0)); then
        c2_info "No remotes configured."
        c2_info "Add one with:  c2 remote add origin <url>"
        return 0
    fi

    local r="" fetch="" push=""
    for r in "${names[@]}"; do
        fetch="$(git remote get-url "$r" 2>/dev/null || true)"
        push="$(git remote get-url --push "$r" 2>/dev/null || true)"
        c2_kv "$r" "$(c2_redact_url "$fetch")"
        if [[ -n "$push" && "$push" != "$fetch" ]]; then
            c2_kv "  (push)" "$(c2_redact_url "$push")"
        fi
    done
}
