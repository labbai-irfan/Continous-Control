#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash clear  (delete every entry)
# Router: c2 stash clear  ->  c2_stash_clear
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module stash cleanup

c2_stash_clear_help() {
    cat <<'HELP'
Usage:
  c2 stash clear

Delete every stash entry. Same as c2 stash cleanup --clear.

Options:
  -h, --help  Show this help

Examples:
  c2 stash clear

Warnings:
  DESTRUCTIVE: asks first. This cannot be easily undone.
HELP
}

c2_stash_clear() {
    case "${1:-}" in
        "") ;;
        -h | --help) c2_stash_clear_help; return 0 ;;
        -*) c2_die_unknown_option "$1" "c2 stash clear --help" ;;
        *) c2_die "$E_USAGE" "Unexpected argument: $1" "To delete one entry:  c2 stash drop $1" ;;
    esac
    c2_stash_cleanup --clear
}
