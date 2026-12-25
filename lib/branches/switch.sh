#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 switch  (move to another branch)
# Router: c2 branch switch [name]  /  c2 switch [name]  ->  c2_branches_switch
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_branches_switch_help() {
    cat <<'HELP'
Usage:
  c2 switch [name]
  c2 branch switch [name]

Switch to another branch. With no name, pick one from a menu (needs a terminal).
If the branch only exists on a remote, Git creates a local tracking branch.

Options:
  -h, --help  Show this help

Examples:
  c2 switch main
  c2 branch switch feature/login
  c2 switch                       # choose from a menu

Warnings:
  Uncommitted changes move with you; Git refuses the switch if they would be
  overwritten. Nothing is discarded.
HELP
}

c2_branches_switch() {
    local name=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h | --help) c2_branches_switch_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && name="$1"; break ;;
            -*) c2_die_unknown_option "$1" "c2 switch --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                else c2_die "$E_USAGE" "Switch to one branch at a time: unexpected '$1'." \
                    "Run: c2 switch --help"; fi
                shift
                ;;
        esac
    done

    c2_require_repo

    if [[ -z "$name" ]]; then
        if c2_interaction_may_prompt; then
            local -a brs=()
            mapfile -t brs < <(git for-each-ref --sort=-committerdate --format='%(refname:short)' refs/heads)
            ((${#brs[@]} > 0)) || c2_die "$E_REPO_STATE" "This repository has no local branches yet."
            local idx=0
            c2_menu idx "Switch to which branch?" "${brs[@]}"
            ((idx > 0)) || c2_cancelled "No branch chosen; you stayed on '$(c2_current_branch)'."
            name="${brs[$((idx - 1))]}"
        else
            c2_die "$E_USAGE" "A branch name is required." "Use: c2 switch <name>"
        fi
    fi

    if [[ "$name" == -* ]]; then c2_require_ref_arg branch "$name"; fi
    c2_git_switch "$name"
    c2_is_dry_run || c2_success "Switched to '$name'."
}
