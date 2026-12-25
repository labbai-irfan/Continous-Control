#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch create  (create a branch, switch to it)
# Router: c2 branch create <name> [start-point] [--no-switch]  ->  c2_branches_create
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_branches_create_help() {
    cat <<'HELP'
Usage:
  c2 branch create <name> [start-point] [--no-switch]

Create a new branch and switch to it. Give a start-point (a branch, tag or
commit) to branch from somewhere other than the current HEAD.

Options:
  --no-switch  Create the branch but stay on the current one
  -h, --help   Show this help

Examples:
  c2 branch create feature/login
  c2 branch create hotfix/crash v1.2.0     # start from a tag
  c2 branch create experiment --no-switch

Warnings:
  None. Creating a branch does not change your files.
HELP
}

c2_branches_create() {
    local name="" start="" no_switch=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-switch) no_switch=true; shift ;;
            -h | --help) c2_branches_create_help; return 0 ;;
            --) shift; while [[ $# -gt 0 ]]; do
                    if [[ -z "$name" ]]; then name="$1"
                    elif [[ -z "$start" ]]; then start="$1"
                    else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch create --help"; fi
                    shift
                done; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch create --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                elif [[ -z "$start" ]]; then start="$1"
                else c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch create --help"; fi
                shift
                ;;
        esac
    done

    if [[ -z "$name" ]] && c2_interaction_may_prompt; then
        c2_prompt name "Name of the new branch" "" || true
        [[ -n "$name" ]] || c2_cancelled "No name given; no branch was created."
    fi
    [[ -n "$name" ]] || c2_die "$E_USAGE" "A branch name is required." \
        "Use: c2 branch create <name> [start-point]"

    c2_require_repo
    c2_validate_branch_name "$name"
    if c2_branch_exists "$name"; then
        c2_die "$E_VALIDATION" "A branch named '$name' already exists." \
            "" "Switch to it with:  c2 switch $name"
    fi

    if [[ "$no_switch" == true ]]; then
        local -a bargs=(branch "$name")
        [[ -n "$start" ]] && bargs+=("$start")
        c2_git "${bargs[@]}"
        c2_is_dry_run || c2_success "Created branch '$name' (still on '$(c2_current_branch)')."
    else
        local -a sargs=(-c "$name")
        [[ -n "$start" ]] && sargs+=("$start")
        c2_git_switch "${sargs[@]}"
        c2_is_dry_run || c2_success "Created and switched to '$name'."
    fi
}
