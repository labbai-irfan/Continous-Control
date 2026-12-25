#!/usr/bin/env bash
# ==============================================================================
# C2 — stash group | c2 stash branch  (continue a stash on a new branch)
# Router: c2 stash branch  ->  c2_stash_branch
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_stash_branch_help() {
    cat <<'HELP'
Usage:
  c2 stash branch <new branch> [stash@{n} | n]

Create a branch where the stash was made, switch to it and bring the stash back
there. Useful when c2 stash pop gives conflicts.

Options:
  -h, --help  Show this help

Examples:
  c2 stash branch login-work
  c2 stash branch login-work 1

Warnings:
  The entry leaves the stash list when it was brought back without problems.
HELP
}

c2_stash_branch() {
    local name="" ref=""
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_stash_branch_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 stash branch --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                elif [[ -z "$ref" ]]; then ref="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 stash branch --help"; fi
                shift
                ;;
        esac
    done
    [[ -n "$name" ]] || c2_die "$E_USAGE" "Name the new branch." "Use: c2 stash branch <name>"
    c2_require_repo
    c2_require_no_operation
    c2_validate_branch_name "$name"
    if c2_branch_exists "$name"; then c2_die "$E_VALIDATION" "A branch named '$name' already exists."; fi
    [[ -n "$ref" ]] || ref=0
    if [[ "$ref" =~ ^[0-9]+$ ]]; then ref="stash@{$ref}"; fi
    if [[ ! "$ref" =~ ^stash@\{[0-9]+\}$ ]] || ! git rev-parse -q --verify "$ref" >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "No such stash: $ref" "" "List entries with:  c2 stash list"
    fi
    c2_require_clean_worktree --allow-untracked
    c2_git stash branch "$name" "$ref"
    c2_is_dry_run || c2_success "You are now on '$name' with the changes of $ref."
}
