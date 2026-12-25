#!/usr/bin/env bash
# ==============================================================================
# C2 — files group | c2 clean  (delete files Git does not track)
# Router: c2 files clean / c2 clean  ->  c2_files_clean
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_files_clean_help() {
    cat <<'HELP'
Usage:
  c2 clean [-d] [-x | -X] [-e PATTERN] [paths]

Delete new files that Git does not track. The list is always shown first, and C2
asks before anything is deleted. (Git: git clean)

Options:
  -d             Also delete untracked folders
  -x             Also delete ignored files, such as build output and .env
  -X             Delete only ignored files
  -e PATTERN     Keep files that match PATTERN
  -n, --preview  Only show the list
  -f, --force    Accepted because Git needs it; C2 still asks
  -h, --help     Show this help

Examples:
  c2 clean                 # new files in this folder
  c2 clean -d              # folders too
  c2 clean -dX             # build output and other ignored files
  c2 clean -x -e .env      # everything untracked, but keep .env

Warnings:
  DESTRUCTIVE: these files were never committed, so they cannot be brought back.
  -x and -X can delete .env files with your passwords and settings.
HELP
}

c2_files_clean() {
    local preview=false folders=false
    local -a opts=() paths=()
    while (($# > 0)); do
        case "$1" in
            -d) folders=true; opts+=(-d); shift ;;
            -x | -X) opts+=("$1"); shift ;;
            -e | --exclude)
                (($# >= 2)) || c2_die "$E_USAGE" "$1 needs a pattern." "Run: c2 clean --help"
                opts+=(-e "$2")
                shift 2
                ;;
            --exclude=*) opts+=(-e "${1#--exclude=}"); shift ;;
            -n | --preview | --dry-run) preview=true; shift ;;
            -f | --force | -ff) shift ;;
            -[dxXnf][dxXnfe]*) set -- "${1:0:2}" "-${1:2}" "${@:2}" ;;
            -h | --help) c2_files_clean_help; return 0 ;;
            --) shift; paths+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 clean --help" ;;
            *) paths+=("$1"); shift ;;
        esac
    done
    if [[ " ${opts[*]-} " == *" -x "* && " ${opts[*]-} " == *" -X "* ]]; then
        c2_die "$E_USAGE" "Use either -x or -X, not both." "Run: c2 clean --help"
    fi

    c2_require_repo
    local list="" count=0
    list="$(LC_ALL=C git clean -n "${opts[@]+"${opts[@]}"}" -- "${paths[@]+"${paths[@]}"}")" ||
        c2_die "$E_GIT" "Git could not list the files (see above)."
    list="$(sed -n 's/^Would remove //p' <<<"$list")"
    if [[ -z "$list" ]]; then
        c2_info "Nothing to delete here."
        if [[ "$folders" == false ]]; then c2_info "Untracked folders are only deleted with -d."; fi
        return 0
    fi
    count="$(grep -c . <<<"$list")"
    c2_section "Untracked files"
    head -n 40 <<<"$list" | sed 's/^/  /' | c2_sanitize_stream
    if ((count > 40)); then echo "  ... and $((count - 40)) more"; fi
    if [[ "$preview" == true ]]; then
        c2_info "Only a preview; nothing was deleted."
        return 0
    fi

    c2_confirm_destructive "Everything in this list is deleted and cannot be brought back." \
        "$(c2_format_cmd git clean -f "${opts[@]+"${opts[@]}"}" -- "${paths[@]+"${paths[@]}"}")"
    c2_git clean -f --quiet "${opts[@]+"${opts[@]}"}" -- "${paths[@]+"${paths[@]}"}"
    if c2_is_dry_run; then return 0; fi
    c2_success "Deleted $count $( ((count == 1)) && echo item || echo items)."
}
