#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 reflog  (read-only)
# Router: c2 history reflog / c2 reflog  ->  c2_history_reflog
# Shows where HEAD (or a branch) has been — the safety net for undoing mistakes
# (see c2 recover). No pager. Never changes anything.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_history_reflog_help() {
    cat <<'HELP'
Usage:
  c2 reflog [-n N] [ref]

Every position HEAD (or a branch) has been at, including commits that
seem lost. Use it to undo mistakes (see c2 recover).

Options:
  -N, -n N        Number of entries, e.g. -10
  --number N      The same as -n N
  -h, --help      Show this help

Examples:
  c2 reflog
  c2 reflog -n 50
  c2 reflog feature/x

Warnings:
  None (read-only).
HELP
}

c2_history_reflog() {
    local n="" ref=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -n | --number) shift; [[ $# -gt 0 ]] || c2_die "$E_USAGE" "-n needs a number." "Run: c2 reflog --help"
                n="$1"; shift ;;
            -n*) n="${1#-n}"; shift ;;
            -[0-9]*) n="${1#-}"; shift ;;
            --number=*) n="${1#--number=}"; shift ;;
            -h | --help) c2_history_reflog_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { ref="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "One ref at a time: unexpected '$1'." "Run: c2 reflog --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 reflog --help" ;;
            *)
                if [[ -z "$ref" ]]; then ref="$1"
                else c2_die "$E_USAGE" "One ref at a time: unexpected '$1'." "Run: c2 reflog --help"; fi
                shift
                ;;
        esac
    done

    [[ -z "$n" || "$n" =~ ^[1-9][0-9]*$ ]] || c2_die "$E_USAGE" "Not a positive number: $n" "Run: c2 reflog --help"

    c2_require_repo
    if ! c2_has_commits; then
        c2_info "No history yet (no commits)."
        return 0
    fi
    if [[ -n "$ref" ]] && ! git rev-parse -q --verify "$ref" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "No such ref: $ref" "" "List branches with:  c2 branch list"
    fi

    local -a gargs=(--no-pager reflog)
    [[ -n "$n" ]] && gargs+=("--max-count=$n")
    [[ -n "$ref" ]] && gargs+=("$ref")

    c2_git_read_safe colour "${gargs[@]}"
}
