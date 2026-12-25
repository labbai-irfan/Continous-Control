#!/usr/bin/env bash
# ==============================================================================
# C2 — commits group | c2 show [REF] [--stat]  (read-only)
# Router: c2 show  ->  c2_commits_show
# Shows a commit's details and changes (default HEAD). No pager, never changes
# anything.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_commits_show_help() {
    cat <<'HELP'
Usage:
  c2 show [REF] [--stat | --name-only | --name-status]

Show a commit's details and changes (default: the latest commit).

Options:
  --stat         List changed files only
  --name-only    Only the names of the changed files
  --name-status  The names, with A (added), M (modified) or D (deleted)
  -h, --help     Show this help

Examples:
  c2 show
  c2 show HEAD~2
  c2 show v1.0.0 --stat
  c2 show main:README.md          # a file as it is on main

Warnings:
  None (read-only).
HELP
}

c2_commits_show() {
    local ref="" view=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --stat | --name-only | --name-status) view="$1"; shift ;;
            -h | --help) c2_commits_show_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { ref="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Show one ref at a time: unexpected '$1'." "Run: c2 show --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 show --help" ;;
            *)
                if [[ -z "$ref" ]]; then ref="$1"
                else c2_die "$E_USAGE" "Show one ref at a time: unexpected '$1'." "Run: c2 show --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    if ! c2_has_commits; then
        c2_info "No commits yet."
        return 0
    fi
    [[ -n "$ref" ]] || ref="HEAD"
    git rev-parse -q --verify "$ref" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such commit or ref: $ref" "" "Find one with:  c2 log"

    local -a gargs=(--no-pager show --date=short)
    [[ -n "$view" ]] && gargs+=("$view")
    gargs+=("$ref")

    c2_git_read_safe colour "${gargs[@]}"
}
