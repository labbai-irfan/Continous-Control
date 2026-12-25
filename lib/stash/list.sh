#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash list  (read-only)
# Router: c2 stash list  ->  c2_stash_list
# Lists stash entries with their ref and description.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_stash_list_help() {
    cat <<'HELP'
Usage:
  c2 stash list

List stash entries with their age and description.

"c2 stash -u" and "c2 stash -m TEXT" set work aside, like c2 stash create.

Options:
  -h, --help  Show this help

Examples:
  c2 stash list

Warnings:
  None (read-only).
HELP
}

c2_stash_list() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_stash_list_help; return 0 ;;
            -u | --include-untracked | -m* | --message=* | -k | --keep-index)
                c2_load_module stash create
                c2_stash_create "$@"
                return 0
                ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 stash list --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 stash list --help" ;;
        esac
    done

    c2_require_repo

    local out=""
    out="$(git stash list 2>/dev/null | c2_sanitize_stream || true)"

    c2_section "Stashes"
    if [[ -z "$out" ]]; then
        c2_info "No stashes."
        c2_info "Set one aside with:  c2 stash create -m \"...\""
        return 0
    fi

    local line="" ref="" desc=""
    while IFS= read -r line; do
        [[ -n "$line" ]] || continue
        ref="${line%%:*}"
        desc="${line#*: }"
        c2_kv "$ref" "$desc"
    done <<< "$out"
}
