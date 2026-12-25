#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash drop  (delete one entry)
# Router: c2 stash drop  ->  c2_stash_drop
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module stash cleanup

c2_stash_drop_help() {
    cat <<'HELP'
Usage:
  c2 stash drop [stash@{n} | n]

Delete one stash entry (default: the newest). Same as c2 stash cleanup --drop.

Options:
  -h, --help  Show this help

Examples:
  c2 stash drop
  c2 stash drop 2

Warnings:
  DESTRUCTIVE: asks first. The ID needed to bring it back is printed.
HELP
}

c2_stash_drop() {
    case "${1:-}" in
        -h | --help) c2_stash_drop_help; return 0 ;;
        -*) c2_die_unknown_option "$1" "c2 stash drop --help" ;;
    esac
    (($# <= 1)) || c2_die "$E_USAGE" "Drop one entry at a time: unexpected '$2'." "Run: c2 stash drop --help"
    c2_stash_cleanup --drop "${1:-0}"
}
