#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch compare  (read-only)
# Router: c2 branch compare <a> [b]  ->  c2_branches_compare
#
# Shows how two branches differ: how far each is ahead of the other, the commits
# unique to each side, and the files that differ. b defaults to the current
# branch. Read-only.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_branches_compare_help() {
    cat <<'HELP'
Usage:
  c2 branch compare <a> [b]

Compare two branches (b defaults to the current branch): the commits unique to
each side and the files that differ.

Options:
  -h, --help  Show this help

Examples:
  c2 branch compare main
  c2 branch compare main feature/login

Warnings:
  None (read-only).
HELP
}

c2_branches_compare() {
    local a="" b=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_branches_compare_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$a" ]]; then a="$1"; elif [[ -z "$b" ]]; then b="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch compare --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch compare --help" ;;
            *)
                if [[ -z "$a" ]]; then a="$1"; elif [[ -z "$b" ]]; then b="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch compare --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$a" ]] || c2_die "$E_USAGE" "A branch to compare is required." "Use: c2 branch compare <a> [b]"
    c2_require_repo

    [[ -n "$b" ]] || b="$(c2_current_branch)"
    [[ -n "$b" ]] || c2_die "$E_REPO_STATE" "HEAD is detached; give both branches: c2 branch compare <a> <b>"

    local r=""
    for r in "$a" "$b"; do
        git rev-parse --verify --quiet "refs/heads/$r" >/dev/null ||
            c2_die "$E_VALIDATION" "No such local branch: $r"
    done

    local counts="" ahead="0" behind="0"
    counts="$(git rev-list --left-right --count "$b...$a" 2>/dev/null || true)"
    ahead="${counts##*[[:space:]]}"   # commits only on a (right side)
    behind="${counts%%[[:space:]]*}"  # commits only on b (left side)

    c2_section "Compare"
    c2_kv "Base (b)" "$b"
    c2_kv "Other (a)" "$a"
    c2_kv "Relative" "$a is ahead ${ahead:-0}, behind ${behind:-0} vs $b"

    c2_section "Commits on $a but not $b"
    c2_git_read_safe colour log --oneline --no-decorate "$b..$a"
    c2_section "Commits on $b but not $a"
    c2_git_read_safe colour log --oneline --no-decorate "$a..$b"
    c2_section "Files that differ"
    c2_git_read_safe colour diff --stat "$a...$b"
}
