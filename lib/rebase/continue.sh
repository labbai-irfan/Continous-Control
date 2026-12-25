#!/usr/bin/env bash
# ==============================================================================
# C2 — rebase group | c2 rebase continue [--no-edit]
# Router: c2_rebase_continue
# Resumes a rebase once conflicts are resolved and staged. Refuses while a
# conflict remains. Opens the editor only for the reword, edit and squash steps of
# an interactive rebase. If more commits still conflict, it
# stops again with the same guidance.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_rebase_continue_help() {
    cat <<'HELP'
Usage:
  c2 rebase continue [--no-edit]

Continue a rebase after you resolved the conflicts and staged the files.

Options:
  --no-edit   Keep commit messages without opening an editor
  -h, --help  Show this help

Examples:
  c2 stage fixed.txt
  c2 rebase continue

Warnings:
  None. Refuses while files are conflicted or changed but not staged.
HELP
}

c2_load_module rebase common

c2_rebase_continue() {
    local no_edit=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --no-edit) no_edit=true; shift ;;
            -h | --help) c2_rebase_continue_help; return 0 ;;
            --) shift; [[ $# -gt 0 ]] && c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 rebase continue --help"; break ;;
            -*) c2_die_unknown_option "$1" "c2 rebase continue --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 rebase continue --help" ;;
        esac
    done

    c2_require_repo
    _c2_rebase_in_progress ||
        c2_die "$E_REPO_STATE" "No rebase is in progress." "" "Start one with:  c2 rebase <upstream>"

    if [[ -n "$(git diff --name-only --diff-filter=U 2>/dev/null)" ]]; then
        c2_die "$E_REPO_STATE" "There are still unresolved conflicts." \
            "" "See them:  c2 merge conflicts" \
            "Edit and stage each (c2 stage), then run this again."
    fi

    # Git itself continues with a dirty submodule.
    if ! git diff --quiet --ignore-submodules=all; then
        c2_die "$E_REPO_STATE" "Some changes are not staged, and Git will not continue without them." \
            "" "Stage them:  c2 stage <file>" "Or discard them:  c2 restore <file>"
    fi

    c2_section "Continue rebase"
    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: git rebase --continue"
        return 0
    fi

    local rc=0
    _c2_rebase_resume "$no_edit" rebase --continue || rc=$?
    if ((rc == 0)) && ! _c2_rebase_in_progress; then
        c2_success "Rebase completed."
        return 0
    fi
    if _c2_rebase_in_progress; then
        _c2_rebase_stopped "$rc" "Rebase stopped again on a later commit's conflicts."
        return 0
    fi
    c2_die "$E_GIT" "Rebase could not continue (git exit $rc)."
}
