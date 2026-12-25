#!/usr/bin/env bash
# ==============================================================================
# C2 — recovery group | c2 undo
# Router: c2 undo  ->  c2_recovery_undo
#
# Takes back the last step that Git recorded for HEAD (its reflog): a commit, an
# amend, a merge, a pull, a rebase, a reset, a cherry-pick, a revert or a branch
# switch. It only uses reset --soft, --mixed and --keep and git switch, which
# never discard uncommitted work, and it is itself a step: a second "c2 undo"
# brings the first one back.
#
# Exit codes: 0; 2 usage, or no terminal and no --yes; 5 Git refused; 7 declined;
# 8 nothing that can be undone.
# ==============================================================================
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: ${BASH_SOURCE[0]} is a library and must be sourced, not executed." >&2
    exit 2
fi

c2_recovery_undo_help() {
    cat <<'HELP'
Usage:
  c2 undo

Take back the last step: a save, commit, amend, merge, pull, rebase, reset,
cherry-pick, revert or branch switch. Shows what it will do and asks first.
Your files are never discarded. Run it again to bring the step back.

Options:
  -h, --help  Show this help

Examples:
  c2 undo
  c2 --dry-run undo    # only show what would happen
  c2 --yes undo        # do not ask

Notes:
  Only the last step. To go back further:  c2 log, then c2 reset <commit>
  A commit that is already on a remote is not undone; use c2 revert for that.
  Staging, stashes, tags and deleted branches are not covered.
HELP
}

# _c2_undo_files_match OLD NEW: the working tree already holds OLD's version of
# every file that differs between the two commits (a reset that kept the files).
_c2_undo_files_match() {
    local index="" root=""
    git diff --quiet "$1" "$2" && return 0
    root="$(c2_repo_root)"
    c2_mktemp index
    rm -f -- "$index" # Git refuses an empty index file, but creates a missing one
    GIT_INDEX_FILE="$index" git read-tree "$1" || return 1
    git -C "$root" diff --name-only --no-renames -z "$1" "$2" |
        (cd "$root" && GIT_LITERAL_PATHSPECS=1 GIT_INDEX_FILE="$index" xargs -0 git diff --quiet --) 2>/dev/null
}

_c2_undo_cannot() {
    c2_die "$E_REPO_STATE" "$1" "" "${@:2}" \
        "See your recent steps:  c2 reflog" "Go back to one of them:  c2 reset <commit>"
}

c2_recovery_undo() {
    while (($# > 0)); do
        case "$1" in
            -h | --help) c2_recovery_undo_help; return 0 ;;
            -*) c2_die_unknown_option "$1" "c2 undo --help" ;;
            *) c2_die "$E_USAGE" "Unexpected argument: $1" "Run: c2 undo --help" ;;
        esac
    done

    c2_require_repo
    c2_require_no_operation
    c2_has_commits || c2_die "$E_REPO_STATE" "There are no commits yet, so there is nothing to undo."

    local step="" head="" prev="" branch="" title="" when=""
    step="$(git reflog show -n 1 --format=%gs HEAD 2>/dev/null || true)"
    head="$(git rev-parse HEAD)"
    prev="$(git rev-parse -q --verify 'HEAD@{1}^{commit}' 2>/dev/null || true)"
    branch="$(c2_current_branch)"
    title="$(git log -1 --format=%s | c2_sanitize_stream)"

    # how: soft | keep | reset | switch.  local_only: refuse once it is published.
    local how="" what="" plan="" local_only=true from=""
    case "$step" in
        "commit (initial)"*)
            c2_die "$E_REPO_STATE" "The last step is the first commit of this repository, which cannot be undone." \
                "" "Change it instead:  c2 amend"
            ;;
        "commit (merge)"*)
            how=keep what="Merge: $title" plan="Go back to before the merge"
            ;;
        "commit (amend)"*)
            how=soft what="Changed the last commit: $title"
            plan="Put the commit back as it was; what you added stays staged"
            ;;
        "commit: "* | "commit (cherry-pick)"*)
            how=soft what="Commit: $title"
            plan="Remove the commit; its changes stay in your files, staged"
            ;;
        *"(finish): returning to "* | "rebase finished: returning to "*)
            # HEAD's own log lists every replayed commit; the branch has one entry.
            how=keep what="Rebase of $branch" plan="Put the branch back as it was before"
            prev="$(git rev-parse -q --verify "refs/heads/$branch@{1}^{commit}" 2>/dev/null || true)"
            ;;
        "cherry-pick"*) how=keep what="Copied a commit: $title" plan="Remove the copied commit" ;;
        "revert"*) how=keep what="$title" plan="Remove the commit that reverted it" ;;
        "merge "* | "pull"*)
            how=keep what="${step%%:*}" plan="Go back to before it"
            what="$(printf '%s' "$what" | c2_sanitize_stream)"
            # A fast-forward only moved the branch to commits from elsewhere.
            [[ "$step" == *"Fast-forward" ]] && local_only=false
            ;;
        "reset: moving to "*)
            how=reset what="Moved the branch to $(git rev-parse --short HEAD) (a reset or an undo)"
            local_only=false
            plan="Go back to $(git log -1 --format='%h: %s' "${prev:-HEAD}" | c2_sanitize_stream)"
            ;;
        "checkout: moving from "*)
            from="${step#checkout: moving from }"
            from="${from%% to *}"
            how=switch what="Switched to ${branch:-another commit}" plan="Switch back to $from" local_only=false
            [[ "$from" != "$branch" ]] || how=""
            ;;
    esac
    if [[ -z "$how" || -z "$prev" ]]; then
        _c2_undo_cannot "C2 cannot undo the last step${step:+: $(printf '%s' "$step" | c2_sanitize_stream)}"
    fi

    if [[ "$local_only" == true ]]; then
        local published=""
        published="$(git for-each-ref --contains "$head" --format='%(refname:short)' refs/remotes | head -n 1 || true)"
        if [[ -n "$published" ]]; then
            c2_die "$E_REPO_STATE" "The last step is already on $published, so undoing it here would not undo it there." \
                "$what" "" "Undo it with a new commit instead:  c2 revert $(git rev-parse --short HEAD)"
        fi
    fi

    local -a gargs=()
    case "$how" in
        switch)
            if c2_branch_exists "$from"; then
                c2_require_ref_arg branch "$from"
                gargs=(switch "$from")
            elif [[ "$from" =~ ^[0-9a-f]{40,64}$ ]]; then
                gargs=(switch --detach "$from")
            else
                _c2_undo_cannot "The branch you came from no longer exists: $from"
            fi
            ;;
        soft) gargs=(reset --soft "$prev") ;;
        reset)
            # Choose the reset that puts HEAD back without touching any edit.
            if [[ "$(git write-tree 2>/dev/null)" == "$(git rev-parse "$prev^{tree}")" ]]; then
                gargs=(reset --soft "$prev")
            elif git diff --cached --quiet && _c2_undo_files_match "$prev" "$head"; then
                gargs=(reset --quiet --mixed "$prev")
            else
                gargs=(reset --keep "$prev")
            fi
            ;;
        *) gargs=(reset --keep "$prev") ;;
    esac
    if [[ "${gargs[1]}" == --keep ]] && ! git diff --cached --quiet; then
        c2_die "$E_REPO_STATE" "You have staged changes, and undoing this step could lose them. Nothing was changed." \
            "Last step: $what" "" "Save them first:   c2 commit" "Or set them aside: c2 stash create"
    fi

    when="$(git reflog show -n 1 --date=relative --format=%gd HEAD 2>/dev/null || true)"
    when="${when#*\{}"
    c2_section "Undo"
    c2_kv "Last step" "$what"
    c2_kv "When" "${when%\}}"
    c2_kv "Undo will" "$plan"

    if c2_is_dry_run; then
        c2_info "[dry-run] Would run: $(c2_format_cmd git "${gargs[@]}")"
        return 0
    fi
    if c2_interaction_may_prompt; then
        c2_confirm_or_cancel "Undo it?" "Y"
    elif ! c2_is_true "${ASSUME_YES:-false}"; then
        c2_die "$E_USAGE" "This needs a confirmation, and there is no terminal to ask." \
            "" "Re-run allowing it (the flag goes before the command):  c2 --yes undo"
    fi

    c2_run_sanitized c2_git_try "${gargs[@]}" ||
        c2_die "$E_GIT" "Git would not undo this step (see above). Nothing was changed." \
            "" "If your unsaved edits are in the way, save them or set them aside:  c2 stash create"
    c2_success "Undone. You are on ${branch:+$(c2_current_branch) at }$(git rev-parse --short HEAD): $(git log -1 --format=%s | c2_sanitize_stream)"
    c2_info "Changed your mind?  c2 undo  brings it back."
}
