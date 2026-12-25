#!/usr/bin/env bash
# ==============================================================================
# C2 — files group | c2 remove  (delete tracked files)
# Router: c2 files remove / c2 remove / c2 rm  ->  c2_files_remove
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_files_remove_help() {
    cat <<'HELP'
Usage:
  c2 remove <path>... [--keep] [-r] [-f]

Delete files, and prepare that change for the next commit. (Git: git rm)

Options:
  --keep, --cached  Keep the files on this computer; only stop tracking them
  -r, --recursive   Needed for a folder
  -f, --force       Also delete files with changes that are not committed
  -h, --help        Show this help

Examples:
  c2 remove old.txt
  c2 remove -r old-folder
  c2 remove --keep .env           # stop tracking it, keep the file

Warnings:
  Asks first. Committed versions stay in the history. With --force, changes that
  were never committed are gone.
HELP
}

c2_files_remove() {
    local keep=false force=false
    local -a opts=() paths=()
    while (($# > 0)); do
        case "$1" in
            --keep | --cached) keep=true; shift ;;
            -r | --recursive) opts+=(-r); shift ;;
            -f | --force) force=true; opts+=(-f); shift ;;
            -[rf][rf]*) set -- "${1:0:2}" "-${1:2}" "${@:2}" ;;
            -h | --help) c2_files_remove_help; return 0 ;;
            --) shift; paths+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 remove --help" ;;
            *) paths+=("$1"); shift ;;
        esac
    done
    ((${#paths[@]} > 0)) || c2_die "$E_USAGE" "Name the files to delete." "Use: c2 remove <path>"
    if [[ "$keep" == true ]]; then opts+=(--cached); fi

    c2_require_repo
    local out="" count=0
    if ! out="$(git rm -n "${opts[@]+"${opts[@]}"}" -- "${paths[@]}" 2>&1)"; then
        c2_die "$E_VALIDATION" "Nothing was deleted." "$(c2_sanitize_stream <<<"$out")" \
            "" "A folder needs -r. Files with changes that are not committed need --force." \
            "New files that Git does not track:  c2 clean"
    fi
    count="$(grep -c . <<<"$out")"

    c2_section "$([[ "$keep" == true ]] && echo "Stop tracking" || echo "Delete files")"
    head -n 20 <<<"$out" | sed "s/^rm '\(.*\)'\$/  \1/" | c2_sanitize_stream
    if ((count > 20)); then echo "  ... and $((count - 20)) more"; fi

    if [[ "$keep" == true ]]; then
        c2_confirm_or_cancel "Stop tracking this? The files stay on this computer." "Y"
    else
        local warn="These files are deleted from this computer. Their committed versions stay in the history."
        if [[ "$force" == true ]]; then warn+=" Changes that are not committed are lost."; fi
        c2_confirm_destructive "$warn" "$(c2_format_cmd git rm "${opts[@]+"${opts[@]}"}" -- "${paths[@]}")"
    fi
    c2_git rm --quiet "${opts[@]+"${opts[@]}"}" -- "${paths[@]}"
    if c2_is_dry_run; then return 0; fi
    if [[ "$keep" == true ]]; then
        c2_success "No longer tracked: $count $( ((count == 1)) && echo file || echo files). Ready for the next commit."
        c2_info "Add the name to .gitignore, or it shows up as a new file."
    else
        c2_success "Deleted $count $( ((count == 1)) && echo file || echo files). Ready for the next commit."
    fi
}
