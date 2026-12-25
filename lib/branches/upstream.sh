#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch upstream  (which remote branch belongs to this one)
# Router: c2 branch upstream  ->  c2_branches_upstream
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_branches_upstream_help() {
    cat <<'HELP'
Usage:
  c2 branch upstream [REMOTE/BRANCH] [--branch NAME]
  c2 branch upstream --unset [--branch NAME]

Show, set or remove the remote branch that c2 pull, push and sync use for this
branch. (Git: git branch --set-upstream-to)

Options:
  --unset        Remove the connection
  --branch NAME  Do it for this branch instead of the current one
  -h, --help     Show this help

Examples:
  c2 branch upstream                # show it
  c2 branch upstream origin/main
  c2 branch upstream --unset

Warnings:
  None. No commit is changed.
HELP
}

c2_branches_upstream() {
    local target="" name="" unset=false
    while (($# > 0)); do
        case "$1" in
            --unset) unset=true; shift ;;
            --branch)
                (($# >= 2)) || c2_die "$E_USAGE" "--branch needs a name." "Run: c2 branch upstream --help"
                name="$2"
                shift 2
                ;;
            --branch=*) name="${1#--branch=}"; shift ;;
            -h | --help) c2_branches_upstream_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 branch upstream --help" ;;
            *)
                [[ -z "$target" ]] || c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch upstream --help"
                target="$1"
                shift
                ;;
        esac
    done
    if [[ "$unset" == true && -n "$target" ]]; then
        c2_die "$E_USAGE" "Use either a remote branch or --unset, not both." "Run: c2 branch upstream --help"
    fi

    c2_require_repo
    if [[ -z "$name" ]]; then
        c2_require_branch
        name="$(c2_current_branch)"
    fi
    c2_branch_exists "$name" || c2_die "$E_VALIDATION" "No such local branch: $name"
    local now=""
    now="$(git for-each-ref --format='%(upstream:short)' "refs/heads/$name")"

    if [[ "$unset" == true ]]; then
        if [[ -z "$now" ]]; then c2_info "'$name' has no remote branch set."; return 0; fi
        c2_git branch --unset-upstream "$name"
        c2_is_dry_run || c2_success "'$name' is no longer connected to $now."
        return 0
    fi
    if [[ -z "$target" ]]; then
        c2_kv "$name" "${now:-no remote branch set}"
        return 0
    fi
    c2_require_ref_arg branch "$target"
    git rev-parse -q --verify "refs/remotes/$target" >/dev/null 2>&1 ||
        git rev-parse -q --verify "refs/heads/$target" >/dev/null 2>&1 ||
        c2_die "$E_VALIDATION" "No such remote branch: $target" \
            "" "See what there is:       c2 branch list --remote" \
            "Not there yet? Make it:  c2 push -u"
    c2_git branch --quiet "--set-upstream-to=$target" "$name"
    c2_is_dry_run || c2_success "'$name' now belongs to $target."
}
