#!/usr/bin/env bash
# ==============================================================================
# C2 — commits group | c2 commits history [-n N] [--graph] [REF]  (read-only)
# Router: c2 commits history  ->  c2_commits_history
# A short one-line-per-commit history (sha + subject). For the detailed, dated
# view use `c2 log`. No pager, never changes anything.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_commits_history_help() {
    cat <<'HELP'
Usage:
  c2 commits history [-n N] [--graph] [REF]

Short one-line history of the current branch or of REF.

Options:
  -N, -n N        Number of commits, e.g. -10 (default: HISTORY_LIMIT)
  --number N      The same as -n N
  --graph         Draw branch and merge lines
  -h, --help      Show this help

Examples:
  c2 commits history
  c2 commits history -n 50 --graph
  c2 commits history main

Warnings:
  None (read-only).
HELP
}

c2_commits_history() {
    local n="" graph=false ref=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -n | --number) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "-n needs a number." "Run: c2 commits history --help"
                n="$1"; shift ;;
            -n*) n="${1#-n}"; shift ;;
            -[0-9]*) n="${1#-}"; shift ;;
            --oneline) shift ;; # always so here
            --number=*) n="${1#--number=}"; shift ;;
            --graph) graph=true; shift ;;
            -h | --help) c2_commits_history_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { ref="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "One ref at a time: unexpected '$1'." "Run: c2 commits history --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 commits history --help" ;;
            *)
                if [[ -z "$ref" ]]; then ref="$1"
                else c2_die "$E_USAGE" "One ref at a time: unexpected '$1'." "Run: c2 commits history --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$n" ]] || n="${HISTORY_LIMIT:-20}"
    [[ "$n" =~ ^[1-9][0-9]*$ ]] || c2_die "$E_USAGE" "Not a positive number: $n" "Run: c2 commits history --help"

    c2_require_repo
    if ! c2_has_commits; then
        c2_info "No commits yet."
        return 0
    fi
    if [[ -n "$ref" ]] && ! git rev-parse -q --verify "$ref" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "No such commit or ref: $ref" "" "List branches with:  c2 branch list"
    fi

    local -a gargs=(--no-pager log --oneline "--max-count=$n")
    [[ "$graph" == true ]] && gargs+=(--graph)
    [[ -n "$ref" ]] && gargs+=("$ref")

    c2_git_read_safe colour "${gargs[@]}"
}
