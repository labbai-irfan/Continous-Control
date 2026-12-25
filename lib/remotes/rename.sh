#!/usr/bin/env bash
# ==============================================================================
# C2 — remotes group | c2 remote rename
# Router: c2 remote rename  ->  c2_remotes_rename
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_remotes_rename_help() {
    cat <<'HELP'
Usage:
  c2 remote rename <old> <new>

Give a remote another name. Its branches and settings move with it.

Options:
  -h, --help  Show this help

Examples:
  c2 remote rename origin upstream

Warnings:
  None. Only this repository changes, nothing on the server.
HELP
}

c2_remotes_rename() {
    local -a words=()
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_remotes_rename_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 remote rename --help" ;;
            *) words+=("$1"); shift ;;
        esac
    done
    ((${#words[@]} == 2)) || c2_die "$E_USAGE" "Give the old and the new name." "Use: c2 remote rename <old> <new>"
    c2_require_repo
    git remote get-url "${words[0]}" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such remote: ${words[0]}" "" "List them with:  c2 remote list"
    if git remote get-url "${words[1]}" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "A remote named '${words[1]}' already exists."
    fi
    c2_git remote rename "${words[0]}" "${words[1]}"
    c2_is_dry_run || c2_success "Renamed remote '${words[0]}' to '${words[1]}'."
}
