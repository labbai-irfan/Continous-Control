#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch rename
# Router: c2 branch rename [old] <new>  ->  c2_branches_rename
#
# Renames a local branch (the current one when only <new> is given). The remote
# branch is NOT renamed. Low-risk; no confirmation.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_branches_rename_help() {
    cat <<'HELP'
Usage:
  c2 branch rename [old] <new>

Rename a branch. With one name, renames the current branch; with two, renames
<old> to <new>.

Options:
  -h, --help  Show this help

Examples:
  c2 branch rename better-name            # rename the current branch
  c2 branch rename old-name new-name

Warnings:
  The branch on the remote is NOT renamed. Afterwards: c2 push -u origin <new>,
  then delete the old remote branch (git push origin --delete <old>).
HELP
}

c2_branches_rename() {
    local a="" b=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_branches_rename_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$a" ]]; then a="$1"; elif [[ -z "$b" ]]; then b="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch rename --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch rename --help" ;;
            *)
                if [[ -z "$a" ]]; then a="$1"; elif [[ -z "$b" ]]; then b="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch rename --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo
    c2_require_branch

    local old="" new=""
    if [[ -z "$a" ]]; then
        c2_die "$E_USAGE" "A new branch name is required." "Use: c2 branch rename [old] <new>"
    elif [[ -z "$b" ]]; then
        old="$(c2_current_branch)"; new="$a"
    else
        old="$a"; new="$b"
    fi

    c2_validate_branch_name "$new"
    c2_branch_exists "$old" || c2_die "$E_VALIDATION" "No such local branch: $old"
    if [[ "$new" != "$old" ]] && c2_branch_exists "$new"; then
        c2_die "$E_VALIDATION" "A branch named '$new' already exists."
    fi

    c2_git branch -m "$old" "$new"
    c2_is_dry_run || c2_success "Renamed '$old' to '$new'. (The remote branch, if any, keeps its old name.)"
}
