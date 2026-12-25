#!/usr/bin/env bash
# ==============================================================================
# C2 — workflows | c2 workflow cleanup [--base B]
# Router: c2_workflows_cleanup
#
# Tidies stale Git state by composing existing operations (no git reimplemented):
#   1. prune remote-tracking refs for deleted branches — c2_sync_fetch --prune
#      (authorizes the network itself; skipped if there is no remote);
#   2. delete local branches already merged into the base — c2_branches_cleanup
#      (confirms once; never touches the base, current or protected branches);
#   3. prune stale worktree entries (git worktree prune);
#   4. run Git maintenance if available (git maintenance run).
# Every deletion still asks first. --dry-run shows the plan and changes nothing.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_workflows_cleanup_help() {
    cat <<'HELP'
Usage:
  c2 workflow cleanup [--base B]

Clean up stale Git state: prune deleted remote branches, delete merged
branches, prune stale worktrees and run maintenance.

Options:
  --base B    Base branch for "merged" (default: DEFAULT_BASE_BRANCH)
  -h, --help  Show this help

Examples:
  c2 workflow cleanup
  c2 --dry-run workflow cleanup  # only show what would happen

Warnings:
  Every deletion asks first. Protected branches are never deleted.
HELP
}

c2_workflows_cleanup() {
    local base=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --base)
                base="${2:-}"
                [[ -n "$base" ]] || c2_die "$E_USAGE" "--base needs a branch name." "Run: c2 workflow cleanup --help"
                shift 2
                ;;
            --base=*) base="${1#*=}"; shift ;;
            -h | --help) c2_workflows_cleanup_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 workflow cleanup --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 workflow cleanup --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 workflow cleanup --help" ;;
        esac
    done

    c2_require_repo
    c2_require_no_operation
    [[ -n "$base" ]] || base="${DEFAULT_BASE_BRANCH:-main}"
    c2_branch_exists "$base" ||
        c2_die "$E_VALIDATION" "Base branch not found: $base" "" "Pass one with:  c2 workflow cleanup --base <branch>"

    c2_section "Cleanup"
    c2_kv "Base" "$base"

    local rc=0

    # Step 1: prune remote-tracking refs (contacts the network; fetch authorizes
    # itself). A declined or unauthorized prune does not stop the local steps.
    if [[ -n "$(git remote)" ]]; then
        c2_load_module sync fetch
        rc=0
        (c2_sync_fetch --prune) || rc=$?
        ((rc == 0)) || c2_warn "Skipped remote prune (fetch returned $rc); continuing with local cleanup."
    else
        c2_info "No remote configured; skipping remote prune."
    fi

    # Step 2: delete merged local branches (reuse; it confirms once).
    c2_load_module branches cleanup
    rc=0
    (c2_branches_cleanup --base "$base") || rc=$?
    if ((rc != 0 && rc != E_CANCELLED)); then
        c2_warn "Branch cleanup returned $rc; continuing."
    fi

    # Step 3: prune stale worktree records (reuse; it lists them and asks). A folder
    # that was only moved, or is on an unplugged disk, loses its record too.
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git worktree prune"
    else
        c2_load_module worktree prune
        rc=0
        (c2_worktree_prune) || rc=$?
        ((rc == 0)) || c2_warn "Stale worktree records were kept."
    fi

    # Step 4: Git maintenance, when this Git has it.
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git maintenance run"
    elif c2_git_try maintenance run >/dev/null 2>&1; then
        c2_info "Ran Git maintenance."
    else
        c2_info "Skipped maintenance (git maintenance is unavailable in this Git)."
    fi

    c2_success "Cleanup complete (base: $base)."
}
