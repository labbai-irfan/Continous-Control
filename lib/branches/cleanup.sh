#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch cleanup  (DESTRUCTIVE, bulk)
# Router: c2 branch cleanup [--base B]  ->  c2_branches_cleanup
#
# Deletes LOCAL branches already merged into the base branch, after showing the
# list and confirming once. The base branch, the current branch, and
# PROTECTED_BRANCHES are never deleted. Because every candidate is merged, each
# deletion is a safe `git branch -d` (no unmerged commits are ever discarded).
# (Deleting branches whose upstream is gone is a later addition.)
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module branches common

c2_branches_cleanup_help() {
    cat <<'HELP'
Usage:
  c2 branch cleanup [--base B]

Find local branches already merged into the base branch and delete them after
one confirmation.

Options:
  --base B    Branch to compare against (default: DEFAULT_BASE_BRANCH)
  -h, --help  Show this help

Examples:
  c2 branch cleanup
  c2 branch cleanup --base develop
  c2 --dry-run branch cleanup       # only show what would be deleted

Warnings:
  DESTRUCTIVE: asks before deleting anything. The current branch, the base
  branch and PROTECTED_BRANCHES are never deleted. Only MERGED branches are
  removed, so no unmerged commits are lost.
HELP
}

c2_branches_cleanup() {
    local base=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --base)
                base="${2:-}"
                [[ -n "$base" ]] || c2_die "$E_USAGE" "--base needs a branch name." "Run: c2 branch cleanup --help"
                shift 2
                ;;
            --base=*) base="${1#*=}"; shift ;;
            -h | --help) c2_branches_cleanup_help; return 0 ;;
            --) shift; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch cleanup --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 branch cleanup --help" ;;
        esac
    done

    c2_require_repo
    c2_require_branch
    local current=""
    current="$(c2_current_branch)"
    [[ -n "$base" ]] || base="${DEFAULT_BASE_BRANCH:-main}"
    c2_branch_exists "$base" ||
        c2_die "$E_VALIDATION" "Base branch not found: $base" "" "Pass one with:  c2 branch cleanup --base <branch>"

    local -a cand=() busy=()
    local b="" p="" prot=false tree=""
    while IFS= read -r b; do
        [[ -z "$b" ]] && continue
        [[ "$b" == "$base" || "$b" == "$current" ]] && continue
        prot=false
        for p in ${PROTECTED_BRANCHES:-}; do [[ "$p" == "$b" ]] && prot=true; done
        [[ "$prot" == true ]] && continue
        if tree="$(_c2_branches_worktree_of "$b")"; then
            busy+=("Skipping '$b': checked out in the worktree at $tree")
            continue
        fi
        cand+=("$b")
    done < <(git for-each-ref --format='%(refname:short)' --merged "$base" refs/heads)

    for b in ${busy[@]+"${busy[@]}"}; do c2_info "$b"; done

    if ((${#cand[@]} == 0)); then
        c2_info "No merged branches to clean up (base: $base)."
        return 0
    fi

    c2_section "Branches merged into $base"
    printf '  %s\n' "${cand[@]}"

    c2_confirm_destructive "Delete the ${#cand[@]} merged branch(es) listed above." \
        "$(c2_format_cmd git branch -D "${cand[@]}")"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would delete: ${cand[*]}"
        return 0
    fi

    local n=0 failed=0
    for b in "${cand[@]}"; do
        # "branch -d" compares with HEAD or the upstream, not with the base, so it
        # rejects branches merged only into the base. Check the base, then use -D.
        git merge-base --is-ancestor "refs/heads/$b" "refs/heads/$base" ||
            c2_die "$E_REPO_STATE" "'$b' is no longer merged into $base; stopped before deleting it."
        # A rebase or bisect in another worktree also holds a branch.
        if c2_git_try branch -D -- "$b"; then
            n=$((n + 1))
        else
            c2_warn "Git would not delete '$b' (see above); continuing with the others."
            failed=$((failed + 1))
        fi
    done
    ((failed == 0)) ||
        c2_die "$E_GIT" "Deleted $n merged branch(es); $failed could not be deleted."
    c2_success "Deleted $n merged branch(es) (base: $base)."
}
