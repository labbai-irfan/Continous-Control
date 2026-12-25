#!/usr/bin/env bash
# ==============================================================================
# C2 — files group | c2 move  (rename or move tracked files)
# Router: c2 files move / c2 move / c2 mv  ->  c2_files_move
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_files_move_help() {
    cat <<'HELP'
Usage:
  c2 move <file> <new name>
  c2 move <file>... <folder>

Rename or move files, and prepare that change for the next commit. (Git: git mv)

Options:
  -f, --force  Overwrite a file that already has the new name (asks first)
  -k           Skip files that cannot be moved instead of stopping
  -h, --help   Show this help

Examples:
  c2 move old.txt new.txt
  c2 mv a.js b.js src/

Warnings:
  With --force the old content of the overwritten file is gone.
HELP
}

c2_files_move() {
    local force=false
    local -a opts=() paths=()
    while (($# > 0)); do
        case "$1" in
            -f | --force) force=true; opts+=(-f); shift ;;
            -k) opts+=(-k); shift ;;
            -h | --help) c2_files_move_help; return 0 ;;
            --) shift; paths+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 move --help" ;;
            *) paths+=("$1"); shift ;;
        esac
    done
    ((${#paths[@]} >= 2)) || c2_die "$E_USAGE" "Name what to move and where to." "Use: c2 move <file> <new name>"

    c2_require_repo
    # Git checks everything first and changes nothing.
    local problem=""
    if ! problem="$(git mv -n "${opts[@]+"${opts[@]}"}" -- "${paths[@]}" 2>&1 >/dev/null)"; then
        c2_die "$E_VALIDATION" "This cannot be moved." "$(c2_sanitize_stream <<<"$problem")" \
            "" "Git must know the file already. For a new file:  c2 stage <file>" \
            "If the new name is taken, --force overwrites it."
    fi

    local target="${paths[${#paths[@]} - 1]}"
    if [[ "$force" == true ]]; then
        c2_confirm_destructive "A file that already has the new name is overwritten." \
            "$(c2_format_cmd git mv -f -- "${paths[@]}")"
    fi
    c2_git mv "${opts[@]+"${opts[@]}"}" -- "${paths[@]}"
    if c2_is_dry_run; then return 0; fi
    c2_success "Moved to $target. It is ready for the next commit."
}
