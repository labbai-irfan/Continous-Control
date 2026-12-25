#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 log  (read-only)
# Router: c2 history log / c2 log  ->  c2_history_log
# A readable commit history with date and author, with a few filters. Paths go
# after `--`. No pager (prints straight to stdout). Never changes anything.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_history_log_help() {
    cat <<'HELP'
Usage:
  c2 log [-n N] [--graph] [--author A] [--since DATE] [-- path]

Detailed history with date and author, with optional filters.

Options:
  -n, --number N  Number of commits (default: HISTORY_LIMIT)
  --graph         Draw branch and merge lines
  --author A      Only commits by A
  --since DATE    Only commits after DATE, e.g. "2 weeks ago" or 2026-01-31
  -h, --help      Show this help

Examples:
  c2 log
  c2 log --author "Sam" --since "1 month ago"
  c2 log -- src/app.js                         # history of one file

Warnings:
  None (read-only).
HELP
}

c2_history_log() {
    local n="" graph=false author="" since=""
    local -a paths=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -n | --number) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "-n needs a number." "Run: c2 log --help"
                n="$1"; shift ;;
            -n*) n="${1#-n}"; shift ;;
            --number=*) n="${1#--number=}"; shift ;;
            --graph) graph=true; shift ;;
            --author) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--author needs a value." "Run: c2 log --help"
                author="$1"; shift ;;
            --author=*) author="${1#--author=}"; shift ;;
            --since) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "--since needs a value." "Run: c2 log --help"
                since="$1"; shift ;;
            --since=*) since="${1#--since=}"; shift ;;
            -h | --help) c2_history_log_help; return 0 ;;
            --) shift; paths+=("$@"); break ;;
            -*) c2_die_unknown_option "$1" "c2 log --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "" "Put paths after --:  c2 log -- <path>" ;;
        esac
    done

    [[ -n "$n" ]] || n="${HISTORY_LIMIT:-20}"
    [[ "$n" =~ ^[1-9][0-9]*$ ]] || c2_die "$E_USAGE" "Not a positive number: $n" "Run: c2 log --help"

    c2_require_repo
    if ! c2_has_commits; then
        c2_info "No commits yet."
        return 0
    fi

    local -a gargs=(--no-pager log "--max-count=$n" --date=short --format='%h  %ad  %an  %s')
    [[ "$graph" == true ]] && gargs+=(--graph)
    [[ -n "$author" ]] && gargs+=("--author=$author")
    [[ -n "$since" ]] && gargs+=("--since=$since")
    ((${#paths[@]})) && gargs+=(-- "${paths[@]}")

    # Only the graph is coloured: the format itself has no colours.
    local mode=plain
    [[ "$graph" == true ]] && mode=colour
    c2_git_read_safe "$mode" "${gargs[@]}"
}
