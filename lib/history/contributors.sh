#!/usr/bin/env bash
# ==============================================================================
# C2 — history group | c2 contributors  (read-only)
# Router: c2 history contributors / c2 contributors  ->  c2_history_contributors
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_history_contributors_help() {
    cat <<'HELP'
Usage:
  c2 contributors [REF] [--since DATE] [--email] [--all]

Who made how many commits, the most active first. (Git: git shortlog -sn)

Options:
  --since DATE  Only commits after DATE, e.g. "1 month ago" or 2026-01-31
  -e, --email   Show email addresses too
  --all         Count every branch, not only this one
  --no-merges   Do not count merge commits
  -h, --help    Show this help

Examples:
  c2 contributors
  c2 contributors --since "3 months ago"
  c2 contributors v1.0.0..HEAD    # since a version

Warnings:
  None (read-only).
HELP
}

c2_history_contributors() {
    local ref=""
    # -s and -n are what C2 always does.
    local -a gargs=(shortlog -s -n)
    while (($# > 0)); do
        case "$1" in
            -s | -n | -sn | -ns) shift ;;
            -e | --email | -sne) gargs+=(-e); shift ;;
            --all | --no-merges) gargs+=("$1"); shift ;;
            --since)
                (($# >= 2)) || c2_die "$E_USAGE" "--since needs a date." "Run: c2 contributors --help"
                gargs+=("--since=$2")
                shift 2
                ;;
            --since=*) gargs+=("$1"); shift ;;
            -h | --help) c2_history_contributors_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 contributors --help" ;;
            *)
                [[ -z "$ref" ]] || c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 contributors --help"
                ref="$1"
                shift
                ;;
        esac
    done
    c2_require_repo
    c2_require_commits
    git rev-parse -q "${ref:-HEAD}" -- >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such commit or range: $ref" "" "Example: c2 contributors v1.0.0..HEAD"

    c2_section "Contributors"
    # Without a commit Git would wait for input when there is no terminal.
    local out=""
    out="$(c2_git_read_safe plain "${gargs[@]}" "${ref:-HEAD}" --)" || c2_die "$E_GIT" "Git could not count the commits."
    if [[ -z "$out" ]]; then c2_info "No commits found."; else printf '%s\n' "$out"; fi
}
