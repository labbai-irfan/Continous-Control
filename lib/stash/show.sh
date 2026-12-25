#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash show  (read-only)
# Router: c2 stash show  ->  c2_stash_show
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_stash_show_help() {
    cat <<'HELP'
Usage:
  c2 stash show [stash@{n} | n] [--stat]

Show the changes inside a stash entry (default: the newest).

Options:
  --stat       Only the file names and the number of changed lines
  -p, --patch  Line by line (the default)
  -h, --help   Show this help

Examples:
  c2 stash show
  c2 stash show 1 --stat

Warnings:
  None (read-only).
HELP
}

c2_stash_show() {
    local ref="" mode=--patch
    while (($# > 0)); do
        case "$1" in
            --stat) mode=--stat; shift ;;
            -p | --patch) mode=--patch; shift ;;
            -h | --help) c2_stash_show_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 stash show --help" ;;
            *)
                [[ -z "$ref" ]] || c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 stash show --help"
                ref="$1"
                shift
                ;;
        esac
    done
    c2_require_repo
    if [[ -z "$(git stash list 2>/dev/null)" ]]; then c2_info "No stashes."; return 0; fi
    [[ -n "$ref" ]] || ref=0
    if [[ "$ref" =~ ^[0-9]+$ ]]; then ref="stash@{$ref}"; fi
    [[ "$ref" =~ ^stash@\{[0-9]+\}$ ]] ||
        c2_die "$E_VALIDATION" "Not a stash reference: $ref" "" "Use stash@{n} or n.  List entries with:  c2 stash list"
    git rev-parse -q --verify "$ref" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such stash: $ref" "" "List entries with:  c2 stash list"
    c2_git_read_safe page stash show "$mode" "$ref"
}
