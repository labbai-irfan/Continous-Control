#!/usr/bin/env bash
# ==============================================================================
# C2 — worktree group | c2 worktree remove <path> [--force]  (DESTRUCTIVE)
# Router: c2 worktree remove  ->  c2_worktree_remove
#
# Removes a linked worktree folder. Refuses when it has uncommitted changes
# unless --force (which then requires typing "yes"). The main worktree cannot be
# removed this way. Confirms first.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_worktree_remove_help() {
    cat <<'HELP'
Usage:
  c2 worktree remove <path> [--force]

Remove a linked worktree folder.

Options:
  -f, --force  Remove even with uncommitted changes in it
  -h, --help   Show this help

Examples:
  c2 worktree remove ../hotfix

Warnings:
  DESTRUCTIVE: asks first. Refuses when the worktree has uncommitted
  changes, unless --force (then you must type "yes").
HELP
}

c2_worktree_remove() {
    local path="" force=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --force | -f) force=true; shift ;;
            -h | --help) c2_worktree_remove_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && { path="$1"; shift; }
                [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Remove one worktree at a time: unexpected '$1'." "Run: c2 worktree remove --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 worktree remove --help" ;;
            *)
                if [[ -z "$path" ]]; then path="$1"
                else c2_die "$E_USAGE" "Remove one worktree at a time: unexpected '$1'." "Run: c2 worktree remove --help"; fi
                shift
                ;;
        esac
    done

    [[ -n "$path" ]] || c2_die "$E_USAGE" "Give the worktree path to remove." "Use: c2 worktree remove <path>"
    c2_require_repo

    if ! git -C "$path" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        c2_die "$E_VALIDATION" "Not a worktree: $path" "" "List worktrees with:  c2 worktree list"
    fi

    c2_section "Remove worktree"
    c2_kv "Path" "$path"

    if [[ "$force" == true ]]; then
        c2_confirm_force "Removing '$path' with --force discards any uncommitted changes in it." \
            "$(c2_format_cmd git worktree remove --force "$path")" "yes"
        if c2_is_dry_run; then c2_info "[dry-run] Would run: git worktree remove --force $path"; return 0; fi
        c2_git worktree remove --force "$path"
        c2_success "Removed the worktree at $path."
        return 0
    fi

    c2_confirm_destructive "Remove the worktree at '$path'." \
        "$(c2_format_cmd git worktree remove "$path")"
    if c2_is_dry_run; then c2_info "[dry-run] Would run: git worktree remove $path"; return 0; fi

    local rc=0
    c2_git_try worktree remove "$path" || rc=$?
    if ((rc != 0)); then
        c2_die "$E_REPO_STATE" "Could not remove '$path'; it may have uncommitted changes." \
            "" "Remove it anyway (discards those changes):  c2 worktree remove $path --force"
    fi
    c2_success "Removed the worktree at $path."
}
