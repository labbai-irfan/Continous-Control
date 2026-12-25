#!/usr/bin/env bash
# ==============================================================================
# C2 — branches group | c2 branch delete  (DESTRUCTIVE, local)
# Router: c2 branch delete <name> [--force]  ->  c2_branches_delete
#
# Deletes a LOCAL branch. A safe delete (git branch -d) refuses an unmerged
# branch; --force (git branch -D) discards unmerged commits and goes through
# c2_confirm_force (type the branch name). The current branch cannot be deleted.
# A recovery hint (the tip SHA) is printed after a delete.
# (Deleting the branch on a remote is not in this version.)
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_load_module branches common

c2_branches_delete_help() {
    cat <<'HELP'
Usage:
  c2 branch delete <name> [--force]

Delete a local branch. By default this refuses a branch whose commits are not
merged anywhere; --force deletes it anyway.

Options:
  -f, --force  Delete even if it has unmerged commits (asks you to type the name)
  -h, --help   Show this help

Examples:
  c2 branch delete feature/done
  c2 branch delete experiment --force

Warnings:
  DESTRUCTIVE: always asks first. The current branch cannot be deleted. Deleting
  the branch on a remote is not done here (use: git push <remote> --delete <name>).
HELP
}

c2_branches_delete() {
    local force=false name=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --force | -f) force=true; shift ;;
            -h | --help) c2_branches_delete_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && name="$1"; break ;;
            -*) c2_die_unknown_option "$1" "c2 branch delete --help" ;;
            *)
                if [[ -z "$name" ]]; then name="$1"
                else c2_die "$E_USAGE" "Delete one branch at a time: unexpected '$1'." \
                    "Run: c2 branch delete --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$name" ]] || c2_die "$E_USAGE" "A branch name is required." "Use: c2 branch delete <name>"
    c2_require_repo

    if [[ "$name" == "$(c2_current_branch)" ]]; then
        c2_die "$E_REPO_STATE" "You cannot delete the branch you are on ('$name')." \
            "" "Switch away first:  c2 switch <other-branch>"
    fi
    c2_branch_exists "$name" || c2_die "$E_VALIDATION" "No such local branch: $name"

    local tree=""
    if tree="$(_c2_branches_worktree_of "$name")"; then
        c2_die "$E_REPO_STATE" "'$name' is checked out in the worktree at $tree; nothing was deleted." \
            "" "Switch that worktree to another branch:  $(c2_format_cmd git -C "$tree" switch) <other-branch>" \
            "If its folder is already gone:  c2 worktree prune"
    fi

    local protected=false w=""
    for w in ${PROTECTED_BRANCHES:-}; do [[ "$w" == "$name" ]] && protected=true; done

    local sha=""
    sha="$(git rev-parse --short "$name" 2>/dev/null || true)"

    c2_section "Delete branch"
    c2_kv "Branch" "$name"
    [[ -n "$sha" ]] && c2_kv "Tip" "$sha"

    if [[ "$force" == true ]]; then
        local warn="Force-deleting '$name' discards any commits on it that are not merged elsewhere."
        [[ "$protected" == true ]] && warn="$warn  '$name' is a PROTECTED branch."
        c2_confirm_force "$warn" "$(c2_format_cmd git branch -D "$name")" "$name"
        if c2_is_dry_run; then c2_info "[dry-run] Would run: git branch -D $name"; return 0; fi
        c2_git branch -D -- "$name"
        c2_success "Deleted '$name'.${sha:+  Recover it with:  git branch $name $sha}"
        return 0
    fi

    local msg="Delete branch '$name'."
    [[ "$protected" == true ]] && msg="$msg  It is a PROTECTED branch."
    c2_confirm_destructive "$msg" "$(c2_format_cmd git branch -d "$name")"
    if c2_is_dry_run; then c2_info "[dry-run] Would run: git branch -d $name"; return 0; fi

    local rc=0
    c2_git_try branch -d -- "$name" || rc=$?
    if ((rc != 0)); then
        # "branch -d" compares with the upstream, or with HEAD without one.
        local target=""
        target="$(git rev-parse -q --verify "$name@{upstream}" 2>/dev/null)" || target=HEAD
        if git merge-base --is-ancestor "refs/heads/$name" "$target" 2>/dev/null; then
            c2_die "$E_GIT" "Git refused to delete '$name' (see above); nothing was deleted."
        fi
        c2_die "$E_REPO_STATE" "'$name' has commits that are not merged anywhere; nothing was deleted." \
            "" "Delete it anyway (loses those commits):  c2 branch delete $name --force"
    fi
    c2_success "Deleted '$name'.${sha:+  Recover it with:  git branch $name $sha}"
}
