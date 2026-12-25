#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch list  (read-only)
# Router: c2 branch list [--all | --remote]  ->  c2_branches_list
#
# Lists branches, most-recently-updated first, marking the current one and
# showing each branch's upstream and ahead/behind state. Read-only.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_branches_list_help() {
    cat <<'HELP'
Usage:
  c2 branch list [--all | --remote]

List branches, most recently updated first. The current branch is marked with
"*", and each branch shows its upstream and ahead/behind state when it has one.

Options:
  --all        Local and remote-tracking branches
  --remote     Remote-tracking branches only
  -h, --help   Show this help

Examples:
  c2 branch list
  c2 branch list --all

Warnings:
  None (read-only).
HELP
}

c2_branches_list() {
    local scope="local"
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all) scope="all"; shift ;;
            --remote) scope="remote"; shift ;;
            -h | --help) c2_branches_list_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch list --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch list --help" ;;
        esac
    done

    c2_require_repo

    local -a refs=()
    case "$scope" in
        local) refs=(refs/heads) ;;
        remote) refs=(refs/remotes) ;;
        all) refs=(refs/heads refs/remotes) ;;
    esac

    c2_section "Branches"
    # One for-each-ref call: "* name -> upstream [ahead N, behind M]".
    c2_git_read for-each-ref --sort=-committerdate \
        --format='%(HEAD) %(refname:short)%(if)%(upstream:short)%(then) -> %(upstream:short) %(upstream:track)%(end)' \
        "${refs[@]}"
}
