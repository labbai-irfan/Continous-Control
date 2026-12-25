#!/usr/bin/env bash
# ==============================================================================
# C2 — merge group | c2 merge continue [--no-edit]
# Router: c2_merge_continue
# Finishes a merge once conflicts are resolved and staged. Refuses while any
# conflict remains. Never opens an editor (uses the default merge message).
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_merge_continue_help() {
    cat <<'HELP'
Usage:
  c2 merge continue [--no-edit]

Finish a merge after you resolved the conflicts and staged the files.

Options:
  --no-edit   Keep the default merge message without opening an editor
  -h, --help  Show this help

Examples:
  c2 stage resolved.txt
  c2 merge continue

Warnings:
  None. Refuses while conflicted files remain.
HELP
}

c2_merge_continue() {
    # --no-edit is the default behaviour here (C2 never opens an editor); the
    # flag is accepted for familiarity.
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-edit) shift ;;
            -h | --help) c2_merge_continue_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge continue --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 merge continue --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 merge continue --help" ;;
        esac
    done

    c2_require_repo
    git rev-parse -q --verify MERGE_HEAD >/dev/null 2>&1 ||
        c2_die "$E_REPO_STATE" "No merge is in progress." "" "Start one with:  c2 merge <branch>"

    if [[ -n "$(git diff --name-only --diff-filter=U 2>/dev/null)" ]]; then
        c2_die "$E_REPO_STATE" "There are still unresolved conflicts." \
            "" "See them:  c2 merge conflicts" \
            "Edit and stage each (c2 stage), then run this again."
    fi

    c2_section "Finish merge"
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git merge --continue (complete the merge)"
        return 0
    fi

    # Finish via `git merge --continue` (not `git commit`, which belongs to the
    # one commit implementation in lib/commits/commit.sh). GIT_EDITOR=true keeps
    # the prepared merge message without opening an editor.
    GIT_EDITOR=true c2_git merge --continue
    c2_success "Merge completed."
}
