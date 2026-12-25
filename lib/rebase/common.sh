#!/usr/bin/env bash
# ==============================================================================
# C2 — rebase group | shared helpers (a library, not a command)
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

_c2_rebase_in_progress() {
    [[ -d "$(git rev-parse --git-path rebase-merge 2>/dev/null)" ]] ||
        [[ -d "$(git rev-parse --git-path rebase-apply 2>/dev/null)" ]]
}

# Does the running rebase have steps such as reword, edit or squash? Those come
# from c2 rebase interactive, and need the editor; a plain rebase only has picks.
_c2_rebase_has_edit_steps() {
    local dir=""
    dir="$(git rev-parse --git-path rebase-merge 2>/dev/null)"
    grep -qsE '^(reword|r|edit|e|squash|s|fixup|f) ' "$dir/done" "$dir/git-rebase-todo"
}

# _c2_rebase_resume NO_EDIT ARGS...: git rebase ARGS, with the editor only when a
# step needs it, there is a terminal, and NO_EDIT is false.
_c2_rebase_resume() {
    local no_edit="$1"
    shift
    if [[ "$no_edit" == false ]] && c2_is_interactive && _c2_rebase_has_edit_steps; then
        # shellcheck disable=SC2034 # read by c2_run; a spinner would draw over the editor
        local SHOW_SPINNER=false
        c2_git_try "$@"
    else
        GIT_EDITOR=true c2_run_sanitized c2_git_try "$@"
    fi
}

# _c2_rebase_stopped RC CONFLICT_MESSAGE: explain why the rebase is still running.
# RC 0 means that git paused at an "edit" step; that is not an error.
_c2_rebase_stopped() {
    if (($1 == 0)); then
        c2_info "Paused so that you can change this commit: $(git log -1 --format='%h %s' | c2_sanitize_stream)"
        c2_info "Edit the files and stage them (c2 stage), then:  c2 rebase continue"
        c2_info "Cancel everything:  c2 rebase abort"
        return 0
    fi
    if [[ -n "$(git diff --name-only --diff-filter=U 2>/dev/null)" ]]; then
        c2_die "$E_REPO_STATE" "$2" \
            "" "See the conflicted files:  c2 merge conflicts" \
            "Edit each, stage with c2 stage, then:  c2 rebase continue" \
            "Or drop this commit:  c2 rebase skip    |    cancel all:  c2 rebase abort"
    fi
    c2_die "$E_REPO_STATE" "The rebase stopped; Git's message above says why." \
        "" "When that is solved:  c2 rebase continue" \
        "Or drop this commit:  c2 rebase skip    |    cancel all:  c2 rebase abort"
}
